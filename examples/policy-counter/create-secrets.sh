#!/usr/bin/env bash
# Run as barnbarn. Only rootless Podman receives the secret material.
set -euo pipefail
for name in ch20-password ch20-redis-conf; do
    if podman secret exists "$name"; then echo "$name already exists" >&2; exit 1; fi
done
password=$(python3 -c 'import secrets; print(secrets.token_hex(32))')
digest=$(printf %s "$password" | sha256sum)
printf %s "$password" | podman secret create ch20-password -
if ! podman secret create ch20-redis-conf - <<CONFIG
bind 0.0.0.0
protected-mode yes
save ""
appendonly no
dir /tmp
maxmemory 32mb
maxmemory-policy noeviction
user default off
user counter on #${digest%% *} ~ch20:clicks +get +incr
CONFIG
then
    podman secret rm ch20-password
    exit 1
fi
