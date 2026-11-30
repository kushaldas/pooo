#!/usr/bin/env bash
# Run from the VM administrator shell after activating course-caddy.
set -euo pipefail
cd /
exe=/var/lib/sunet-podman2/releases/sunet_podman2_caddy/sunet_podman2_caddy_caddy_exec_t/usr/bin/caddy
sudo /usr/local/sbin/bb inspect course-caddy --format 'container={{.Id}} image={{.Image}} process={{.ProcessLabel}}'
sudo stat -c 'inode=%i mode=%a owner=%U label=%C' "$exe"
sudo python3 -c 'import os, sys; print("extracted from", os.getxattr(sys.argv[1], "user.sunet_podman2.image").decode())' "$exe"
sudo /usr/local/sbin/barnbarn-run /usr/local/libexec/sunet-podman2/guard.py live course-caddy
curl --noproxy '*' -fsS http://127.0.0.1:18082/healthz
echo
