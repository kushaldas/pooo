#!/usr/bin/env bash
# Run as barnbarn. The administrator streams this file to its shell.
set -euo pipefail
[[ $(id -un) == barnbarn ]]
work=$(mktemp -d)
trap 'rm -f "$work/caddy"; rmdir "$work"' EXIT
cd "$work"
printf '%s' '{"copy":"/usr/bin/caddy"}' |
  podman unshare /usr/bin/python3 /usr/local/libexec/sunet-podman2/image.py _read localhost/course-caddy:a > caddy
# A trailing marker changes the fixture bytes while preserving the ELF program.
printf '\ncourse release B\n' >> caddy
podman build --pull=never -t localhost/course-caddy:b -f - . <<'CONTAINERFILE'
FROM localhost/course-caddy:a
COPY --chmod=0755 caddy /usr/bin/caddy
CONTAINERFILE
