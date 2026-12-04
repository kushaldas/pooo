#!/usr/bin/env bash
# Explicit setup stages for a dedicated Debian course VM. Reboots are manual.
set -euo pipefail
. /etc/os-release
[[ $EUID == 0 && $ID == debian && $VERSION_ID == 13 ]]
[[ $(dpkg --print-architecture) == amd64 ]]
case ${1:-} in
  prepare)
    apt-get update
    apt-get install -y --no-install-recommends selinux-basics selinux-policy-default selinux-utils \
      policycoreutils policycoreutils-python-utils auditd setools python3-setools python3-yaml secilc \
      curl openssl man-db
    selinux-activate
    systemctl enable auditd
    echo 'Reboot with console access. Check labeling, SSH, sudo, networking and the user manager before enforce.'
    ;;
  enforce)
    [[ $(/usr/sbin/getenforce) != Disabled && ! -e /.autorelabel ]]
    [[ -s /etc/selinux/default/contexts/files/file_contexts ]]
    [[ $(/usr/bin/sestatus) == *'Loaded policy name:'*default* ]]
    setenforce 1
    sed -i 's/^SELINUX=.*/SELINUX=enforcing/' /etc/selinux/config
    grep -qx 'SELINUX=enforcing' /etc/selinux/config
    [[ $(/usr/sbin/getenforce) == Enforcing ]]
    echo 'Reboot, then verify enforcement and administration again before starting workloads.'
    ;;
  *) echo "Usage: $0 prepare|enforce" >&2; exit 2 ;;
esac
