#!/usr/bin/env bash
set -euo pipefail
cd ~/code
state="$HOME/.local/state/training"
mkdir -p "$state" ~/.config/systemd/user
exec 9>"$state/deploy.lock"
flock 9
podman pull docker.io/library/debian:13
base=docker.io/library/debian@$(podman image inspect docker.io/library/debian:13 --format '{{.Digest}}')
for app in web go; do
  ref="localhost/training-$app"
  podman build -f "examples/$app/Dockerfile" --build-arg BASE_IMAGE="$base" -t "$ref:candidate" "examples/$app"
done
if [[ -f $state/base ]] && podman image exists localhost/training-web:lab && podman image exists localhost/training-go:lab; then
  for app in web go; do
    podman image inspect "localhost/training-$app:lab" --format '{{.Id}}'
  done > "$state/previous.tmp"
  cat "$state/base" >> "$state/previous.tmp"
  changed=false
  for app in web go; do
    live=$(podman image inspect "localhost/training-$app:lab" --format '{{.Id}}')
    staged=$(podman image inspect "localhost/training-$app:candidate" --format '{{.Id}}')
    if [[ $live != "$staged" ]]; then changed=true; fi
  done
  if [[ $changed == true || ! -f $state/previous ]]; then
    for app in web go; do podman tag "localhost/training-$app:lab" "localhost/training-$app:previous"; done
    mv "$state/previous.tmp" "$state/previous"
  else
    rm -f "$state/previous.tmp"
  fi
fi
for app in web go; do
  ref="localhost/training-$app"
  if podman image exists "$ref:lab"; then
    old=$(podman image inspect "$ref:lab" --format '{{.Id}}')
    new=$(podman image inspect "$ref:candidate" --format '{{.Id}}')
    if [[ $old != "$new" ]]; then
      podman tag "$old" "$ref:rollback" "$ref:retired-${old#sha256:}"
    fi
  fi
  podman tag "$ref:candidate" "$ref:lab"
done
printf '%s\n' "$base" > "$state/base"
mkdir -p ~/container-lab/{site,go-site}
[[ -e ~/container-lab/site/index.html ]] || printf 'Hello from a contained training service\n' > ~/container-lab/site/index.html
[[ -e ~/container-lab/site/healthz ]] || printf 'ok\n' > ~/container-lab/site/healthz
[[ -e ~/container-lab/go-site/index.html ]] || printf 'Hello from Go\n' > ~/container-lab/go-site/index.html
chmod 755 ~/container-lab/{site,go-site}
chmod 644 ~/container-lab/{site/index.html,site/healthz,go-site/index.html}
install -m 644 examples/operations/training-cleanup.{timer,service} ~/.config/systemd/user/
systemctl --user daemon-reload
for app in web go; do
  expected="/etc/containers/systemd/users/$(id -u)/training-$app.container"
  [[ $(systemctl --user show "training-$app.service" -p SourcePath --value) == "$expected" ]] || {
    echo "Expected the administrator's Quadlet at $expected" >&2
    exit 1
  }
done
systemctl --user restart training-web training-go
bash scripts/wait-http.sh http://127.0.0.1:8080/
bash scripts/wait-http.sh http://127.0.0.1:8081/
flock -u 9
systemctl --user enable --now training-cleanup.timer
systemctl --user start training-cleanup.service
bash scripts/lab-ops.sh verify
