#!/usr/bin/env bash
set -euo pipefail
state="$HOME/.local/state/training"
case ${1:-verify} in
  plan|cleanup)
    exec 9>"$state/deploy.lock"
    flock 9
    # Only the deployment's explicit retired tags are eligible. Retain any
    # image with a second tag, a container reference, or age below 24 hours.
    rows=$(podman images --no-trunc --format '{{.Repository}}:{{.Tag}} {{.ID}}')
    used=$(podman ps -a --no-trunc --format '{{.ImageID}}')
    now=$(date +%s)
    while read -r tag image; do
      case "$tag" in localhost/training-web:retired-*|localhost/training-go:retired-*) ;; *) continue ;; esac
      tags=$(podman image inspect "$tag" --format '{{len .RepoTags}}')
      [[ $tags == 1 ]] || continue
      if grep -Fxq "${image#sha256:}" <<<"${used//sha256:/}"; then continue; fi
      created=$(podman image inspect "$tag" --format '{{.Created}}')
      born=$(date -d "${created% UTC}" +%s)
      (( now - born >= 86400 )) || continue
      echo "Eligible $tag"
      if [[ $1 == cleanup ]]; then podman rmi --no-prune "$tag"; fi
    done <<<"$rows"
    if [[ $1 == cleanup ]]; then date +%s > "$state/success.tmp"; mv "$state/success.tmp" "$state/success"; fi ;;
  network) exec bash "$HOME/code/scripts/network-lab.sh" ;;
  facts) podman info --format 'backend={{.Host.NetworkBackend}} rootless={{.Host.Security.Rootless}} runtime={{.Host.OCIRuntime.Name}}'; dpkg-query -W sunet-podman sunet-crun selinux-policy-default ;;
  remediate)
    for app in web go; do
      streak=$(podman inspect "training-$app" --format '{{.State.Health.FailingStreak}}')
      if (( streak > 5 )); then systemctl --user restart "training-$app"; fi
    done ;;
  rollback)
    # Restore both recorded pre-deployment IDs as one pair.
    exec 9>"$state/deploy.lock"; flock 9
    mapfile -t previous < "$state/previous"
    [[ ${#previous[@]} == 3 ]]
    for image in "${previous[@]:0:2}"; do podman image exists "$image"; done
    podman tag "${previous[0]}" localhost/training-web:lab
    podman tag "${previous[1]}" localhost/training-go:lab
    printf '%s\n' "${previous[2]}" > "$state/base"
    systemctl --user restart training-web training-go
    for port in 8080 8081; do bash "$HOME/code/scripts/wait-http.sh" "http://127.0.0.1:$port/"; done ;;
  freshness)
    recorded=$(cat "$state/base")
    # Older receipts may identify the index; Podman also records the image
    # manifest selected for this x86_64 guest. Check both from one snapshot.
    skopeo inspect --raw docker://docker.io/library/debian:13 | python3 -c '
import hashlib, json, sys

raw = sys.stdin.buffer.read()
manifest = json.loads(raw)
tag_digest = "sha256:" + hashlib.sha256(raw).hexdigest()
recorded = sys.argv[1]
print(f"Deployed {recorded}; registry {tag_digest}")
current = {tag_digest}
for entry in manifest.get("manifests", []):
    platform = entry.get("platform", {})
    if platform.get("os") == "linux" and platform.get("architecture") == "amd64":
        current.add(entry["digest"])
        print("Registry linux/amd64 manifest:", entry["digest"])
if recorded.rsplit("@", 1)[-1] not in current:
    sys.exit("The deployed Debian base is stale for this guest")
' "$recorded"
    for app in web go; do
      running=$(podman inspect "training-$app" --format '{{.Image}}')
      tagged=$(podman image inspect "localhost/training-$app:lab" --format '{{.Id}}')
      [[ ${running#sha256:} == ${tagged#sha256:} ]] || { echo "Running $app differs from its deployment tag"; exit 1; }
    done ;;
  verify|monitor)
    uptime_status=0
    for app in web go; do
      systemctl --user is-active --quiet "training-$app" || { echo "CRITICAL training-$app inactive"; exit 2; }
      health=$(podman inspect "training-$app" --format '{{.State.Health.Status}}') || exit 3
      if [[ $health == starting ]]; then podman healthcheck run "training-$app" </dev/null || exit 2; health=$(podman inspect "training-$app" --format '{{.State.Health.Status}}'); fi
      [[ $health == healthy ]] || { echo "CRITICAL training-$app $health"; exit 2; }
      if [[ ${1:-verify} == monitor ]]; then
        started=$(podman inspect "training-$app" --format '{{.State.StartedAt.Unix}}') || exit 3
        seconds=$(( $(date +%s) - $started ))
        echo "training-$app uptime ${seconds}s"
        if (( seconds < 60 )); then uptime_status=2
        elif (( seconds < 120 && uptime_status < 1 )); then uptime_status=1; fi
      fi
      if [[ $app == web ]]; then port=8080; site=site; else port=8081; site=go-site; fi
      curl -fsS --max-time 3 "http://127.0.0.1:$port/" | cmp - "$HOME/container-lab/$site/index.html" || { echo "CRITICAL $app content"; exit 2; }
    done
    result=$(systemctl --user show training-cleanup.service -p Result --value) || exit 3
    [[ $result == success ]] || { echo "CRITICAL cleanup $result"; exit 2; }
    stamp=$(cat "$state/success") || exit 3
    [[ $stamp =~ ^[0-9]+$ ]] || exit 3
    age=$(( $(date +%s) - stamp ))
    (( age >= 0 )) || exit 3
    if (( age > 49*3600 )); then echo "CRITICAL cleanup age ${age}s"; exit 2; fi
    if (( age > 25*3600 )); then echo "WARNING cleanup age ${age}s"; exit 1; fi
    if (( uptime_status == 2 )); then echo 'CRITICAL startup age below 60s'; exit 2; fi
    if (( uptime_status == 1 )); then echo 'WARNING startup age below 120s'; exit 1; fi
    echo "OK both pages and health checks passed; cleanup age ${age}s" ;;
  *) exit 3 ;;
esac
