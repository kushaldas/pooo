#!/usr/bin/env bash
# Run as barnbarn. The administrator labels the private runtime directory before start.
set -euo pipefail
[[ $(id -un) == barnbarn && $(getenforce) == Enforcing ]]
root=/var/tmp/vb20-lab
mountpoint -q "$root/work"
podman create --name ch20-verybad --network none \
    --userns=keep-id:uid=10001,gid=10001 --user 10001:10001 \
    --security-opt label=type:vb20_t --security-opt no-new-privileges \
    --read-only --read-only-tmpfs=false --cap-drop ALL --pids-limit 64 \
    --memory 192m --cpus 0.5 --http-proxy=false --ipc=private \
    --workdir /work --env PATH=/usr/bin --env TZ=UTC0 --env LC_ALL=C \
    --env ROCKET_ADDRESS=127.0.0.1 --env ROCKET_PORT=8000 --env ROCKET_WORKERS=2 \
    -v "$root/work:/work:rw,noexec,nosuid,nodev" \
    --rootfs "$root/rootfs" /usr/bin/verybad
podman inspect --format '{{.ProcessLabel}}' ch20-verybad
