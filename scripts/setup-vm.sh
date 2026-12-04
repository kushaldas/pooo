#!/usr/bin/env bash
# Run as the debian administrative login.
set -euo pipefail
cd ~/code
. /etc/os-release
[[ $(id -un) == debian && $(uname -m) == x86_64 && $ID == debian && $VERSION_ID == 13 && $(/usr/sbin/getenforce) == Enforcing ]]
sudo apt-get install -y policycoreutils-python-utils setools auditd python3 curl openssl python3-yaml acl
sudo bash scripts/setup-barnbarn.sh
bash scripts/host-integrations.sh
sudo /usr/local/sbin/barnbarn-run mkdir -p code
tar --exclude='._*' --exclude='.venv' --exclude='__pycache__' --exclude='.pytest_cache' -cf - README.md book.toml src validation theme scripts/{install-course-policy,network-lab,setup-workload,lab-ops,wait-http,collect-host-info}.sh \
  examples/{web/Dockerfile,go/Dockerfile,go/main.go} examples/quadlet examples/operations examples/exec-allowlist examples/policy-counter examples/verybad examples/tunnelbana |
  sudo /usr/local/sbin/barnbarn-run tar xf - -C code
unit_dir="/etc/containers/systemd/users/$(id -u barnbarn)"
sudo install -d -m 0755 "$unit_dir"
sudo install -m 0644 examples/quadlet/training-{web,go}.container "$unit_dir/"
sudo /usr/local/sbin/barnbarn-run bash /home/barnbarn/code/scripts/setup-workload.sh
