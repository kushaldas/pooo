#!/usr/bin/env bash
# Workstation entry point. Only loopback listeners are forwarded.
set -euo pipefail
cd "$(dirname "$0")/.."
machine="debian@${DEBIANHOST:?Set DEBIANHOST to your VM hostname or IP address}"
args=(-o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=8)
if [[ -n ${LAB_KNOWN_HOSTS:-} ]]; then args+=(-o "UserKnownHostsFile=$LAB_KNOWN_HOSTS"); fi
if [[ -n ${LAB_KEY:-} ]]; then args+=(-i "$LAB_KEY" -o IdentitiesOnly=yes); fi
remote() { ssh "${args[@]}" "$machine" "$@"; }
workload='sudo /usr/local/sbin/barnbarn-run'
forwards=(-o ExitOnForwardFailure=yes)
for port in 18443 18444 18445; do forwards+=(-L "127.0.0.1:$port:127.0.0.1:$port"); done
case ${1:-install} in
  install)
    remote 'sudo -n true && id barnbarn >/dev/null'
    tar --exclude='.venv' --exclude='._*' --exclude='__pycache__' --exclude='.pytest_cache' -czf - examples/tunnelbana scripts/allow-course-images.py scripts/install-course-policy.sh |
      remote 'mkdir -p ~/code && tar xzf - -C ~/code'
    remote 'cd ~/code && tar cf - examples/tunnelbana | sudo /usr/local/sbin/barnbarn-run tar xf - -C code'
    remote 'sudo python3 ~/code/scripts/allow-course-images.py && bash ~/code/examples/tunnelbana/install-policy.sh'
    remote "$workload bash /home/barnbarn/code/examples/tunnelbana/install-services.sh"
    ;;
  forward) exec ssh "${args[@]}" "${forwards[@]}" -N "$machine" ;;
  test|browse)
    umask 077
    tmp=$(mktemp -d)
    trap 'if [[ -S $tmp/ssh ]]; then ssh -S "$tmp/ssh" -O exit "$machine" >/dev/null; fi; rm -rf -- "$tmp"' EXIT
    ssh "${args[@]}" "${forwards[@]}" -M -S "$tmp/ssh" -fN "$machine"
    remote "$workload cat /home/barnbarn/ch21-login/keys/ca.crt" > "$tmp/ca.crt"
    # Trust this lab CA only in a temporary Chromium profile.
    mkdir -p "$tmp/.pki/nssdb"
    certutil -N -d "sql:$tmp/.pki/nssdb" --empty-password
    certutil -A -d "sql:$tmp/.pki/nssdb" -n pooo-lab -t 'C,,' -i "$tmp/ca.crt"
    if [[ $1 == browse ]]; then
      env HOME="$tmp" "${CH21_CHROME:-google-chrome}" --user-data-dir="$tmp/browser" \
        --host-resolver-rules='MAP *.pooo.test 127.0.0.1' --no-proxy-server https://rp.pooo.test:18445/
    else
      remote "$workload python3 /home/barnbarn/code/examples/tunnelbana/tests/check_execution.py"
      remote "$workload cat /home/barnbarn/ch21-login/keys/learner.password" > "$tmp/password"
      CH21_TEST_HOME="$tmp" uv run --project examples/tunnelbana/tests --frozen \
        pytest -q examples/tunnelbana/tests
    fi
    ;;
  *) exit 2 ;;
esac
