#!/usr/bin/env bash
# Run in the VM administrator shell, after reviewing and loading ch19_exec.cil.
set -euo pipefail
dest=${1:?Pass the new empty fixture directory created with mktemp}
[[ -d $dest && -O $dest && ! -L $dest && $(stat -c %a "$dest") == 700 ]]
[[ -z $(ls -A "$dest") ]]
# Keep the caller's fixture path relative to its original directory.
p() (cd / && sudo /usr/local/sbin/bb "$@")
copy_program() {
    local name=$1 image=$2 path=$3
    p run --rm --pull=never --network none --read-only --cap-drop all \
        --security-opt no-new-privileges "$image" /bin/cat "$path" > "$dest/$name"
    chmod 0755 "$dest/$name"
    sudo chcon -t "ch19_${name}_exec_t" -l s0 "$dest/$name"
}
copy_program python localhost/training-web:lab /usr/bin/python3
copy_program go localhost/training-go:lab /usr/local/bin/training-go
copy_program less localhost/ch19-te-pager:lab /usr/bin/less
chmod 0755 "$dest"
sudo chcon -t container_file_t -l s0 "$dest"
ls -lZ "$dest"
