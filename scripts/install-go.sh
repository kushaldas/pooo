#!/usr/bin/env bash
# Run as the VM build user. Select the current stable Linux archive.
set -euo pipefail
case "$(uname -m)" in
  aarch64) arch=arm64 ;;
  x86_64) arch=amd64 ;;
  *) echo "Unsupported architecture" >&2; exit 1 ;;
esac
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
curl -fsSL 'https://go.dev/dl/?mode=json' -o "$work/releases"
read -r archive checksum < <(python3 - "$work/releases" "$arch" <<'PY'
import json, sys
with open(sys.argv[1]) as stream:
    release = next(r for r in json.load(stream) if r['stable'])
f = next(f for f in release['files'] if (f['os'], f['arch'], f['kind']) == ('linux', sys.argv[2], 'archive'))
print(f['filename'], f['sha256'])
PY
)
cd "$work"
dest="$HOME/.local/toolchains/${archive%.tar.gz}"
mkdir -p "$HOME/.local/toolchains" "$HOME/.local/bin"
if [[ ! -d "$dest" ]]; then
  curl -fsSL --retry 2 "https://go.dev/dl/$archive" -o "$archive"
  printf '%s  %s\n' "$checksum" "$archive" | sha256sum -c -
  tar -xzf "$archive"
  mv -T go "$dest"
fi
for tool in go gofmt; do ln -sfn "$dest/bin/$tool" "$HOME/.local/bin/$tool"; done
line='export PATH="$HOME/.local/bin:$PATH"'
grep -Fxq "$line" ~/.bash_profile || printf '\n%s\n' "$line" >> ~/.bash_profile
"$dest/bin/go" version
