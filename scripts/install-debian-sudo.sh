#!/usr/bin/env bash
# Run as debian on the lab VM. The supplied password file stays on the VM.
set -euo pipefail
[[ $(id -un) == debian && $(uname -m) == x86_64 && $(/usr/sbin/getenforce) == Enforcing ]]
. /etc/os-release
[[ $ID == debian && $VERSION_ID == 13 ]]
# Cloud images normally authorize the administrator already.
if sudo -k -n bash -c 'exit 0' 2>/dev/null; then
  exit 0
fi
if [[ ! -r "$HOME/.password" ]]; then
  echo "The deployment needs passwordless sudo or the lab bootstrap file ~/.password on the VM." >&2
  exit 1
fi
install_rule='
set -eu
dst=/etc/sudoers.d/90-pooo-debian
tmp=$(mktemp /etc/sudoers.d/.pooo-debian.XXXXXXXX)
trap '\''rm -f -- "$tmp"'\'' EXIT
printf "%s\n" "debian ALL=(ALL:ALL) NOPASSWD: ALL" > "$tmp"
chmod 0440 "$tmp"
visudo -cf "$tmp"
if test -e "$dst"; then cmp "$tmp" "$dst"; else mv -T "$tmp" "$dst"; fi
visudo -c >/dev/null
'
sudo -k -S -p '' bash -c "$install_rule" < "$HOME/.password"
sudo -k -n true
