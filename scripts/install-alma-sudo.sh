#!/usr/bin/env bash
# Run as almalinux on the lab VM. The supplied password file stays on the VM.
set -euo pipefail
[[ $(id -un) == almalinux && $(uname -m) == x86_64 && $(getenforce) == Enforcing ]]
. /etc/os-release
[[ $ID == almalinux && ${VERSION_ID%%.*} == 10 ]]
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
dst=/etc/sudoers.d/90-pooo-almalinux
tmp=$(mktemp /etc/sudoers.d/.pooo-almalinux.XXXXXXXX)
trap '\''rm -f -- "$tmp"'\'' EXIT
printf "%s\n" "almalinux ALL=(ALL:ALL) NOPASSWD: ALL" > "$tmp"
chmod 0440 "$tmp"
visudo -cf "$tmp"
if test -e "$dst"; then cmp "$tmp" "$dst"; else mv -T "$tmp" "$dst"; fi
visudo -c >/dev/null
'
sudo -k -S -p '' bash -c "$install_rule" < "$HOME/.password"
sudo -k -n true
