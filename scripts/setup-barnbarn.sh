#!/usr/bin/env bash
# Run as root from the VM administrator's trusted checkout.
set -euo pipefail
cd "$(dirname "$0")/.."
. /etc/os-release
[[ $EUID == 0 ]]
case "$ID:${VERSION_ID%%.*}" in
  debian:13)
    [[ $(/usr/sbin/getenforce) == Enforcing ]]
    # Chapter 2 installs the signed SUNET APT packages first.
    # Never silently substitute Debian's older runtime during a parity exercise.
    for package in sunet-podman sunet-buildah sunet-skopeo sunet-passt sunet-conmon sunet-crun sunet-netavark sunet-aardvark-dns sunet-containers-common; do
      [[ $(dpkg-query -W -f='${db:Status-Status}' "$package") == installed ]]
    done
    dpkg --compare-versions "$(dpkg-query -W -f='${Version}' sunet-containers-common)" ge 0.70.0-6~sunet13.1 || {
      echo 'The Debian course requires sunet-containers-common >= 0.70.0-6~sunet13.1; install the complete SUNET APT runtime from chapter 2.' >&2; exit 1;
    }
    apt-get install -y passwd login util-linux uidmap dbus-user-session fuse-overlayfs
    ;;
  *) echo "Unsupported workload host: $ID $VERSION_ID" >&2; exit 1 ;;
esac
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
# Supplied by the pinned sunet-containers-common package. This explicitly
# enrolls this account in the measured Debian runtime policy and boot labels.
/usr/libexec/sunet-podman/configure-runtime
