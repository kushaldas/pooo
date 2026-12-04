#!/usr/bin/env bash
# Administrator on the disposable VM.
set -euo pipefail
cd ~/code
# Constrain both journal storage modes. Keep existing logs and let journald
# perform its ordinary rotation. These budgets apply to the whole lab VM.
sudo install -d -m 0755 /etc/systemd/journald.conf.d
cfg=/etc/systemd/journald.conf.d/80-training-budget.conf
if ! sudo cmp -s examples/operations/journal-budget.conf "$cfg"; then
  sudo install -m 0644 examples/operations/journal-budget.conf "$cfg"
  sudo systemctl restart systemd-journald
fi
# User journal access requires persistent, per-UID files on a fresh Debian guest.
sudo journalctl --flush
# NRPE gets one fixed check as the workload user, with no root command grant.
if id nagios >/dev/null 2>&1 && [[ -d /etc/nagios/nrpe.d ]]; then
  sudo install -m 0755 examples/operations/check-training /usr/local/bin/check-training
  sudo visudo -cf examples/operations/nrpe.sudoers
  sudo install -m 0440 examples/operations/nrpe.sudoers /etc/sudoers.d/training-nrpe
  sudo install -m 0644 examples/operations/nrpe.cfg /etc/nagios/nrpe.d/training.cfg
  sudo systemctl try-restart nagios-nrpe-server
fi
