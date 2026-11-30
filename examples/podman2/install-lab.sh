#!/usr/bin/env bash
# Initial setup on a dedicated AlmaLinux 10 course VM, from almalinux's trusted copy.
set -euo pipefail
cd "$(dirname "$0")"
. /etc/os-release
[[ $EUID == 0 && $ID == almalinux && ${VERSION_ID%%.*} == 10 && $(uname -m) == x86_64 ]]
[[ $(getenforce) == Enforcing ]]
umask 022
etc=/etc/sunet-podman2
state=/var/lib/sunet-podman2
bin=/usr/local/libexec/sunet-podman2
boot=/etc/systemd/system/sunet-podman2-boot.service
for target in "$etc" "$state" "$bin" "$boot"; do
  if [[ -e $target || -L $target ]]; then
    echo "Initial setup needs an unused path: $target" >&2
    exit 1
  fi
done
dnf -y install policycoreutils-python-utils python3-setools python3-pyyaml skopeo
install -d -m 0755 "$etc" "$state" "$bin"
install -m 0755 converge.py guard.py image.py "$bin/"
install -m 0644 boot.service "$boot"
install -m 0644 caddy/Caddyfile "$etc/Caddyfile"
# The complete catalog is private to root. Finish rendering before publishing.
tmp=$(mktemp "$etc/.catalog.XXXXXXXX")
trap 'rm -f -- "$tmp"' EXIT
/usr/bin/python3 catalog.py > "$tmp"
mv -T "$tmp" "$etc/catalog"
systemctl daemon-reload
systemctl enable sunet-podman2-boot.service
