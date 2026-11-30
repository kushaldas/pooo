#!/usr/bin/env bash
# Run as barnbarn, using a new isolated bridge and two disposable endpoints.
set -euo pipefail
net="training-net-$$"
server="training-peer-$$"
client="training-client-$$"
options=(--ipv6)
case ${LAB_NETWORK_MODE:-internal} in
  internal) options+=(--internal) ;;
  bridge) ;; # Netavark owns the rootless bridge and forwarding rules.
  *) echo 'Choose internal or bridge' >&2; exit 2 ;;
esac
if [[ -n ${LAB_IPV4_CIDR:-} && -n ${LAB_IPV6_CIDR:-} ]]; then
  options+=(--subnet "$LAB_IPV4_CIDR" --subnet "$LAB_IPV6_CIDR")
elif [[ -n ${LAB_IPV4_CIDR:-}${LAB_IPV6_CIDR:-} ]]; then
  echo 'Supply both reviewed subnets' >&2; exit 2
fi
if [[ -n ${LAB_DNS:-} ]]; then options+=(--dns "$LAB_DNS"); fi
podman network create "${options[@]}" "$net"
cleanup() {
  podman rm -f --ignore "$client" "$server" >/dev/null
  podman network rm "$net" >/dev/null
}
trap cleanup EXIT
flags=(--network "$net" --read-only --cap-drop all --user 10001:10001 --security-opt no-new-privileges --pids-limit 64 --memory 128m)
podman run -d --name "$server" --network-alias peer "${flags[@]}" localhost/training-go:lab
podman run --rm --name "$client" "${flags[@]}" --env "LAB_NETWORK_MODE=${LAB_NETWORK_MODE:-internal}" localhost/training-web:lab python3 -c '
import http.client, os, socket
for family in (socket.AF_INET, socket.AF_INET6):
    addr = socket.getaddrinfo("peer", 8080, family, socket.SOCK_STREAM)[0][4][0]
    conn = http.client.HTTPConnection(addr, 8080, timeout=3)
    conn.request("GET", "/healthz")
    reply = conn.getresponse()
    assert reply.status == 200 and reply.read() == b"ok\n"
    print(f"{family.name} DNS and HTTP OK at {addr}")
    conn.close()
print(open("/proc/net/route").read().strip())
has_default = any(line.split()[1] == "00000000" for line in open("/proc/net/route").readlines()[1:])
assert has_default == (os.environ["LAB_NETWORK_MODE"] == "bridge")
'
