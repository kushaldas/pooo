#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
vm="almalinux@${ALMAHOST:?Set ALMAHOST to your VM hostname or IP address}"
ssh_args=(-o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=yes)
if [[ -n ${LAB_KEY:-} ]]; then ssh_args+=(-o IdentitiesOnly=yes -i "$LAB_KEY"); fi
case ${1:-deploy} in
  ssh)
    exec ssh "${ssh_args[@]}" "$vm" ;;
  reset-lab)
    exec ssh "${ssh_args[@]}" "$vm" 'sudo /usr/local/sbin/barnbarn-run bash -s && sudo rm -f -- "/etc/containers/systemd/users/$(id -u barnbarn)"/training-{web,go}.container && sudo /usr/local/sbin/mgr daemon-reload' < scripts/reset-lab.sh ;;
  update-runtime)
    ssh "${ssh_args[@]}" "$vm" 'sudo dnf -y upgrade --refresh podman crun conmon container-selinux skopeo && rpm -q podman crun conmon container-selinux skopeo'
    exit ;;
  verify|freshness|monitor|remediate|plan|network|facts|rollback)
    ssh "${ssh_args[@]}" "$vm" "sudo /usr/local/sbin/barnbarn-run bash /home/barnbarn/code/scripts/lab-ops.sh $1"
    exit ;;
  deploy) ;;
  *) exit 2 ;;
esac
ssh "${ssh_args[@]}" "$vm" 'id; cat /etc/os-release; uname -m; getenforce'
ssh "${ssh_args[@]}" "$vm" 'mkdir -p ~/code/scripts && cat > ~/code/scripts/install-alma-sudo.sh' < scripts/install-alma-sudo.sh
ssh "${ssh_args[@]}" "$vm" 'bash ~/code/scripts/install-alma-sudo.sh' </dev/null
# Explicit inputs only. Exclude host keys, build products and local inventory.
export COPYFILE_DISABLE=1
tar --exclude='._*' --exclude='__pycache__' --exclude='.venv' --exclude='.pytest_cache' -czf - justfile README.md book.toml src validation theme scripts/{deploy-lab,reset-lab,host-integrations,network-lab,install-go,setup-barnbarn,setup-vm,setup-workload,lab-ops,wait-http,collect-host-info}.sh \
  examples/{web/Dockerfile,go/Dockerfile,go/main.go} examples/podman2 examples/quadlet examples/operations examples/exec-allowlist examples/policy-counter examples/verybad examples/tunnelbana |
  ssh "${ssh_args[@]}" "$vm" 'mkdir -p ~/code && cd ~/code && tar xzf - && bash scripts/setup-vm.sh'
