#!/usr/bin/env bash
# Run as debian, after reviewing the Debian policy and loading the course image as barnbarn.
set -euo pipefail
cd "$(dirname "$0")"
root=/var/tmp/vb20-lab
p() (cd / && sudo /usr/local/sbin/bb "$@")
# The Debian baseline maps payload 10001 through the existing rootless maps.
uid=$(p unshare cat /proc/self/uid_map | awk '$1 <= 10001 && 10001 < $1+$3 {print $2+10001-$1}')
gid=$(p unshare cat /proc/self/gid_map | awk '$1 <= 10001 && 10001 < $1+$3 {print $2+10001-$1}')
[[ $uid =~ ^[0-9]+$ && $gid =~ ^[0-9]+$ ]]
[[ $(/usr/sbin/getenforce) == Enforcing && ! -e $root && ! -L $root ]]
. /etc/os-release
[[ $ID == debian && $VERSION_ID == 13 && $(id -un) == debian ]]
policy=debian-13/vb20.cil
if sudo semodule -lfull | awk '$2 == "vb20" {found=1} END {exit !found}'; then
    echo 'vb20 is already installed. Inspect the previous run first.' >&2
    exit 1
fi
# Export this trusted course image as barnbarn. Extract as debian, never as root.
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
# Debian semodule mmaps its input; use a root-owned policy-store-labelled copy.
sudo install -d -m 0700 /etc/selinux/sunet-pooo
sudo install -m 0600 "$policy" /etc/selinux/sunet-pooo/vb20.cil
sudo chcon -t semanage_store_t /etc/selinux/sunet-pooo/vb20.cil
sudo semodule -X 400 -i /etc/selinux/sunet-pooo/vb20.cil
sudo mkdir -m 0755 "$root"
# The engine must traverse this lab-owned parent; user_tmp_t is not searchable
# by Debian's podman_user_t. Label only this disposable directory.
sudo chcon -t container_file_t -l s0 "$root"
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
