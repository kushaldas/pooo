#!/usr/bin/env bash
# Run as barnbarn. Install a coherent set of keys atomically on the same filesystem.
set -euo pipefail
umask 077
state=$HOME/ch21-login
mkdir -p "$state"
if [[ -d $state/keys ]]; then
  openssl verify -x509_strict -purpose sslserver -CAfile "$state/keys/ca.crt" "$state"/keys/{idp,proxy,rp}/tls.crt
  exit
fi
stage=$(mktemp -d "$state/.new.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
cd "$stage"
mkdir idp proxy rp
openssl req -x509 -newkey rsa:3072 -nodes -days 365 -subj '/CN=pooo disposable lab CA' \
  -addext 'basicConstraints=critical,CA:TRUE' -addext 'keyUsage=critical,keyCertSign,cRLSign' -keyout ca.key -out ca.crt 2>/dev/null
for role in idp proxy rp; do
  openssl req -new -newkey rsa:2048 -nodes -subj "/CN=$role.pooo.test" \
    -keyout "$role/tls.key" -out request 2>/dev/null
  printf 'subjectAltName=DNS:%s.pooo.test\nextendedKeyUsage=serverAuth\nkeyUsage=critical,digitalSignature,keyEncipherment\nbasicConstraints=CA:FALSE\n' "$role" > extensions
  openssl x509 -req -in request -CA ca.crt -CAkey ca.key -CAcreateserial -days 180 \
    -extfile extensions -out "$role/tls.crt"
done
rm -- request extensions ca.srl ca.key
for role in idp proxy; do
  openssl req -x509 -newkey rsa:3072 -nodes -days 365 -subj "/CN=ch21-$role-SAML" \
    -keyout "$role/sp.key" -out "$role/sp.crt" 2>/dev/null
done
cp idp/sp.crt proxy/idp.crt
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out proxy/oidc.key
openssl rand -hex 32 > rp/client.secret
openssl rand -hex 32 > rp/session.key
cp ca.crt rp/
openssl rand -hex 24 > learner.password
# Podman reads each environment file when creating that service.
printf 'CH21_CLIENT_SECRET=%s\nTUNNELBANA_STATE_KEY=%s\n' \
  "$(cat rp/client.secret)" "$(openssl rand -hex 32)" > proxy.env
printf 'DJANGO_SECRET_KEY=%s\nSAML_IDP_NAMEID_SECRET=%s\n' \
  "$(openssl rand -hex 32)" "$(openssl rand -hex 32)" > idp.env
mv -T "$stage" "$state/keys"
