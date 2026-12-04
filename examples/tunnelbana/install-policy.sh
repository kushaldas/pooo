#!/usr/bin/env bash
# Run as debian. Read the approved executable from debian's own rootless image.
set -euo pipefail
cd ~/code/examples/tunnelbana
[[ $(id -un) == debian && $(/usr/sbin/getenforce) == Enforcing && $(uname -m) == x86_64 ]]
mkdir -p ~/.local/state/training
exec 9>~/.local/state/training/ch21-policy.lock
flock 9
stage=$(mktemp -d)
container=
cleanup() {
  if [[ -n $container ]]; then podman rm "$container" >/dev/null; fi
  rm -rf -- "$stage"
}
trap cleanup EXIT

stage_program() {
  local image=$1 source=$2 name=$3
  podman pull "$image"
  container=$(podman create --network none "$image")
  podman cp "$container:$source" "$stage/$name"
  podman rm "$container" >/dev/null
  container=
  sha256sum "$stage/$name"
}

# Read the RP interpreter from the exact runtime base used by the uv build.
rp_base=$(awk '$1 == "FROM" && $2 ~ /^docker.io\/library\/python:.*@sha256:/ {print $2}' rp/Containerfile)
stage_program docker.sunet.se/tunnelbana:0.5.1 /usr/local/bin/tunnelbana tunnelbana
stage_program docker.io/kushaldas/django-idp:0.2.0 /usr/bin/python3.13 idp-python
stage_program "$rp_base" /usr/local/bin/python3.13 rp-python

for module in ch21_tunnelbana ch21_python; do
  if sudo semodule -lfull | awk -v name="$module" '$1 == 400 && $2 == name {found=1} END {exit !found}'; then
    (cd "$stage" && sudo semodule -X 400 --cil -E "$module" >/dev/null)
    sudo cmp "debian-13/$module.cil" "$stage/$module.cil"
  else
    sudo bash ../../scripts/install-course-policy.sh "debian-13/$module.cil"
  fi
done
dest=/var/lib/ch21-tunnelbana
sudo install -d -m 0755 "$dest"
sudo chcon -t container_file_t -l s0 "$dest"
install_program() {
  local name=$1 file_type=$2
  sudo install -m 0555 "$stage/$name" "$dest/$name.new"
  sudo chcon -t "$file_type" -l s0 "$dest/$name.new"
  sudo mv -T "$dest/$name.new" "$dest/$name"
}
install_program tunnelbana ch21_tunnelbana_exec_t
install_program idp-python ch21_idp_exec_t
install_program rp-python ch21_rp_exec_t

# The root-owned source tells the user manager which service to generate.
unit_dir="/etc/containers/systemd/users/$(id -u barnbarn)"
sudo install -d -m 0755 "$unit_dir"
sudo install -m 0644 quadlet/ch21-{idp,proxy,rp}.container quadlet/ch21-login.network "$unit_dir/"
