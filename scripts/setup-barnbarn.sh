#!/usr/bin/env bash
# Run as root from the VM administrator's trusted checkout.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $EUID == 0 && $(getenforce) == Enforcing ]]
dnf -y install podman shadow-utils util-linux passt container-selinux fuse-overlayfs
if ! getent passwd barnbarn >/dev/null; then
  useradd --user-group --create-home --shell /usr/sbin/nologin barnbarn
fi
# Refuse to repurpose an unrelated identity or change an existing store's maps.
[[ $(getent passwd barnbarn | cut -d: -f6) == /home/barnbarn ]]
[[ $(id -Gn barnbarn) == barnbarn && $(id -u barnbarn) != 0 ]]
for map in /etc/subuid /etc/subgid; do
  awk -F: -v uid="$(id -u barnbarn)" '($1=="barnbarn" || $1==uid) && $3>0 {found=1} END {exit !found}' "$map"
done
if [[ $(getent passwd barnbarn | cut -d: -f7) != /usr/sbin/nologin ]]; then
  usermod --shell /usr/sbin/nologin barnbarn
fi
if ! getent shadow barnbarn | grep -Eq '^[^:]+:[!*]'; then usermod --lock barnbarn; fi
# Perform operations inside the workload home with the workload UID.
runuser -u barnbarn -- sh -ec '
  cd "$HOME"
  mkdir -p .config/containers/systemd
  chmod 0700 . .config .config/containers .config/containers/systemd
'
for helper in bb mgr barnbarn-run; do
  install -o root -g root -m 0755 "examples/operations/$helper" "/usr/local/sbin/$helper"
done
loginctl enable-linger barnbarn
systemctl start "user@$(id -u barnbarn).service"
