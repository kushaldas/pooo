#!/usr/bin/env bash
# Install one administrator-reviewed CIL input from a private policy-store copy.
set -euo pipefail
. /etc/os-release
[[ $EUID == 0 && $ID == debian && $VERSION_ID == 13 ]]
[[ $(/usr/sbin/getenforce) == Enforcing && $# == 1 && -f $1 && ! -L $1 ]]
name=$(basename -- "$1")
[[ $name =~ ^[a-zA-Z0-9_]+\.cil$ ]]
install -d -o root -g root -m 0700 /etc/selinux/sunet-pooo
install -o root -g root -m 0600 -- "$1" "/etc/selinux/sunet-pooo/$name"
chcon -t semanage_store_t "/etc/selinux/sunet-pooo/$name"
semodule -X 400 -i "/etc/selinux/sunet-pooo/$name"
echo 'Policy changed. If podman2 is installed, verify its catalog with converge.py boot before restarting managed workloads.'
