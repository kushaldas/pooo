#!/usr/bin/env bash
set -euo pipefail
[[ $(id -un) == barnbarn && $(/usr/sbin/getenforce) == Enforcing ]]
cd ~/code/examples/tunnelbana
state=$HOME/ch21-login
umask 077
mkdir -p "$state"/{metadata,idp-data}
exec 9>"$state/install.lock"
flock 9
bash prepare-keys.sh
# Default mapping preserves the baseline resource-limited launch. Grant mapped
# payload 10001 read/traverse rights only on its own role's private key tree.
payload_uid=$(podman unshare cat /proc/self/uid_map | awk '$1 <= 10001 && 10001 < $1+$3 {print $2+10001-$1}')
[[ $payload_uid =~ ^[0-9]+$ ]]
for role in idp proxy rp; do
  find "$state/keys/$role" -type d -exec setfacl -m "u:$payload_uid:rx" {} +
  find "$state/keys/$role" -type f -exec setfacl -m "u:$payload_uid:r" {} +
done
podman unshare chown 10001:10001 "$state/idp-data"
chmod 0755 "$state/metadata"
podman pull docker.io/kushaldas/django-idp:0.2.0
podman pull docker.sunet.se/tunnelbana:0.5.1
podman build -t localhost/ch21-rp:lab -f rp/Containerfile rp
check_program() {
  local image=$1 image_path=$2 installed=$3
  local image_hash host_hash
  image_hash=$(podman run --rm --network none --read-only --cap-drop=all \
    --security-opt no-new-privileges --no-healthcheck --entrypoint /usr/bin/sha256sum "$image" "$image_path")
  host_hash=$(sha256sum "/var/lib/ch21-tunnelbana/$installed")
  if [[ ${image_hash%% *} != ${host_hash%% *} ]]; then
    echo "$image_path in $image differs from the approved $installed" >&2
    return 1
  fi
}
check_program docker.sunet.se/tunnelbana:0.5.1 /usr/local/bin/tunnelbana tunnelbana
check_program docker.io/kushaldas/django-idp:0.2.0 /usr/bin/python3.13 idp-python
check_program localhost/ch21-rp:lab /usr/local/bin/python3.13 rp-python
systemctl --user daemon-reload
for service in ch21-idp ch21-proxy ch21-rp; do
  [[ $(systemctl --user show "$service" -p SourcePath --value) == "/etc/containers/systemd/users/$(id -u)/$service.container" ]]
done
systemctl --user restart ch21-proxy
probe() {
  local name=$1 port=$2 path=$3
  curl --noproxy '*' --fail --silent --show-error --connect-timeout 2 --max-time 4 \
    --retry 20 --retry-all-errors --retry-delay 1 --cacert "$state/keys/ca.crt" \
    --resolve "$name.pooo.test:$port:127.0.0.1" "https://$name.pooo.test:$port/$path"
}
probe proxy 18443 Saml2/metadata > "$state/metadata/proxy.new"
python3 - "$state/metadata/proxy.new" <<'PY'
import sys
from xml.etree import ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
assert root.attrib['entityID'] == 'https://proxy.pooo.test:18443/Saml2'
assert any(e.get('Location') == 'https://proxy.pooo.test:18443/Saml2/acs'
           for e in root.findall('.//{*}AssertionConsumerService'))
PY
mv -T "$state/metadata/proxy.new" "$state/metadata/proxy.xml"
chmod 0644 "$state/metadata/proxy.xml"
systemctl --user restart ch21-idp ch21-rp
probe idp 18444 idp/metadata > /dev/null
probe rp 18445 '' > /dev/null
# If interrupted after account creation, retry using the same stored credential.
if podman exec ch21-idp python manage.py shell -c \
  'from django.contrib.auth import get_user_model; import sys; sys.exit(0 if get_user_model().objects.filter(username="learner").exists() else 3)'; then
  echo 'Existing learner account retained.'
else
  status=$?
  [[ $status == 3 ]] || exit "$status"
  podman exec -i ch21-idp python manage.py idp_user create learner \
    --email learner@pooo.test --password-stdin < "$state/keys/learner.password"
fi
podman ps --filter name=ch21- --format '{{.Names}} {{.Status}} {{.Ports}}'
