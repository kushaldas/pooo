#!/usr/bin/env bash
# Run as the VM administrator from reviewed sources.
set -euo pipefail
dest=/var/tmp/ch20-programs
sudo mkdir -m 0755 "$dest"   # Fail if the path already exists.
sudo chcon -t container_file_t -l s0 "$dest"
cd /  # The workload UID must be able to traverse the Podman working directory.
copy_program() {
    local name=$1 image=$2 executable=$3
    sudo /usr/local/sbin/bb run --rm --pull=never \
        --network none --user 10001:10001 --read-only --cap-drop all \
        --security-opt no-new-privileges --entrypoint /bin/cat "$image" "$executable" |
        sudo tee "$dest/$name" >/dev/null
    sudo chmod 0755 "$dest/$name"
    sudo chcon -t "ch20_${name}_exec_t" -l s0 "$dest/$name"
}
copy_program python localhost/ch20-web:lab /usr/bin/python3
copy_program go localhost/training-go:lab /usr/local/bin/training-go
copy_program redis localhost/ch20-redis:lab /usr/local/bin/redis-server
ls -lZ "$dest"
