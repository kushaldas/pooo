#!/usr/bin/env bash
# Streamed over SSH and run as the dedicated workload account.
set -euo pipefail
[[ $(id -un) == barnbarn ]] || { echo 'Run as barnbarn.' >&2; exit 1; }
state="$HOME/.local/state/training"
mkdir -p "$state"
exec 9>"$state/deploy.lock"
flock 9

unit_dir="$HOME/.config/systemd/user"
quadlets="$HOME/.config/containers/systemd"
# Stop the timer before its job, then stop the apps before removing their inputs.
for unit in training-cleanup.timer training-cleanup.service training-web.service training-go.service; do
  if ! systemctl --user stop "$unit"; then
    # A fresh or partly reset lab may already be missing this unit.
    [[ $(systemctl --user show "$unit" -p LoadState --value) == not-found ]] || exit 1
  fi
done
rm -f -- "$unit_dir/timers.target.wants/training-cleanup.timer" \
  "$unit_dir/training-cleanup.timer" "$unit_dir/training-cleanup.service" \
  "$quadlets/training-web.container" "$quadlets/training-go.container"
systemctl --user daemon-reload

# Also handle containers left by a manual walkthrough without Quadlets.
podman rm --force --ignore training-web training-go mcs-owner mcs-other
