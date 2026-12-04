#!/usr/bin/env bash
# Run as debian after podman create and before podman start.
set -euo pipefail
cd /  # The workload UID must be able to traverse the Podman working directory.
label=$(sudo /usr/local/sbin/bb inspect \
    --format '{{.ProcessLabel}}' ch20-verybad)
[[ $label =~ ^[^:]+:[^:]+:vb20_t:(s0:c[0-9]+(,c[0-9]+|\.c[0-9]+)?)$ ]]
level=${BASH_REMATCH[1]}
root=/var/tmp/vb20-lab
work=$root/work
mountpoint -q "$work"
# Set only the MCS level on the offline private rootfs, preserving every file type.
sudo chcon -hR -l "$level" "$root/rootfs"
sudo chcon -t vb20_work_t -l "$level" "$work"
# Same owner, mode and category as a writable file, different SELinux type.
sudo bash -c 'set -C; printf "reference\n" > "$1/readonly-control"' _ "$work"
sudo chown --reference="$work" "$work/readonly-control"
sudo chmod 0600 "$work/readonly-control"
sudo chcon -t vb20_release_t -l "$level" "$work/readonly-control"
sudo ls -Zd "$work" "$work/readonly-control"
