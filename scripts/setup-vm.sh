#!/usr/bin/env bash
# Run as the almalinux administrative login.
set -euo pipefail
cd ~/code
. /etc/os-release
[[ $(id -un) == almalinux && $(uname -m) == x86_64 && $ID == almalinux && ${VERSION_ID%%.*} == 10 && $(getenforce) == Enforcing ]]
sudo dnf -y install podman container-selinux policycoreutils-python-utils setools-console audit firewalld python3 curl skopeo openssl
sudo bash scripts/setup-barnbarn.sh
bash scripts/host-integrations.sh
bash scripts/install-go.sh
CGO_ENABLED=0 ~/.local/bin/go build -trimpath -o examples/go/web examples/go/main.go
sudo /usr/local/sbin/barnbarn-run mkdir -p code
tar --exclude='._*' --exclude='.venv' --exclude='__pycache__' --exclude='.pytest_cache' -cf - README.md book.toml src validation theme scripts/{network-lab,setup-workload,lab-ops,wait-http,collect-host-info}.sh \
  examples/{web/Dockerfile,go/Dockerfile,go/main.go,go/web} examples/quadlet examples/operations examples/exec-allowlist examples/policy-counter examples/verybad examples/tunnelbana |
  sudo /usr/local/sbin/barnbarn-run tar xf - -C code
unit_dir="/etc/containers/systemd/users/$(id -u barnbarn)"
sudo install -d -m 0755 "$unit_dir"
sudo install -m 0644 examples/quadlet/training-{web,go}.container "$unit_dir/"
sudo /usr/local/sbin/barnbarn-run bash /home/barnbarn/code/scripts/setup-workload.sh
