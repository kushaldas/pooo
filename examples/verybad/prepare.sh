#!/usr/bin/env bash
# Run as almalinux, after reviewing vb20.cil and building the image as barnbarn.
set -euo pipefail
cd "$(dirname "$0")"
root=/var/tmp/vb20-lab
uid=$(id -u barnbarn)
gid=$(id -g barnbarn)
p() (cd / && sudo /usr/local/sbin/bb "$@")
[[ $(getenforce) == Enforcing && ! -e $root && ! -L $root ]]
if sudo semodule -lfull | awk '$2 == "vb20" {found=1} END {exit !found}'; then
    echo 'vb20 is already installed. Inspect the previous run first.' >&2
    exit 1
fi
# Export this trusted course image as barnbarn. Extract as almalinux, never as root.
source_id=$(p create --network none --pull=never localhost/ch20-verybad:lab)
stage=$(mktemp -d /var/tmp/vb20-rootfs.XXXXXXXX)
cleanup_export() {
    p rm "$source_id" >/dev/null
    if [[ -d $stage ]]; then rm -rf -- "$stage"; fi
}
trap cleanup_export EXIT
p export "$source_id" | tar --no-same-owner -xf - -C "$stage"
# This scratch image has only regular files and directories.
[[ -z $(find "$stage" ! -type f ! -type d -print -quit) ]]
for file in usr/bin/{date,date-control,verybad} etc/os-release; do
    [[ -f $stage/$file ]]
done
sudo semodule -X 400 -i vb20.cil
sudo mkdir -m 0755 "$root"
fs=$root/rootfs
sudo mv -T "$stage" "$fs"
stage=
sudo chown -R root:root "$fs"
sudo chmod 0755 "$fs"
# Prepare the runtime mount points before making the rootfs read-only.
sudo install -d -m 0755 "$fs"/{dev,proc,sys,run/secrets,tmp,work} "$root/work"
sudo touch "$fs"/etc/{hosts,hostname,resolv.conf,passwd,group} "$fs/run/.containerenv"
sudo ln -s /proc/mounts "$fs/etc/mtab"
sudo chcon -hR -t container_file_t -l s0 "$fs"
sudo chcon -t vb20_server_t "$fs/usr/bin/verybad"
sudo chcon -t vb20_date_t "$fs/usr/bin/date"
sudo chcon -t vb20_release_t "$fs/etc/os-release"
# The Dockerfile populated these directories with exactly the required ELF files.
for libdir in "$fs"/lib "$fs"/lib64 "$fs"/usr/lib "$fs"/usr/lib64; do
    if [[ -d $libdir ]]; then
        sudo find "$libdir" -type f -exec chcon -t vb20_lib_t {} +
    fi
done
sudo mount -t tmpfs -o "size=8m,noexec,nosuid,nodev,mode=0700,uid=$uid,gid=$gid" tmpfs "$root/work"
ls -lZ "$fs/usr/bin" "$fs/etc/os-release"
