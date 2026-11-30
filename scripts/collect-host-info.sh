#!/usr/bin/env bash
# Read-only inventory. No sudo, package installation, or configuration changes.
set -u
report() {
  printf '\n###'
  printf ' %q' "$@"
  printf '\n'
  "$@" || printf 'Unavailable or failed (record this; do not assume success).\n'
}
report date -u
report cat /etc/os-release
report uname -a
report id
report getenforce
report sestatus
report rpm -q podman container-selinux selinux-policy-targeted systemd crun conmon
report findmnt -no FSTYPE /sys/fs/cgroup
report df -hT
report free -h
report getconf _NPROCESSORS_ONLN
report grep "^$(id -un):" /etc/subuid /etc/subgid
report podman version
report podman info --debug
report systemctl --user is-system-running
report loginctl show-user "$(id -un)" -p Linger
report ss -lnt
