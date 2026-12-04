# 9. Networks, ingress, and egress

**Goal:** understand that safe port publishing and safe outbound access are separate requirements.

Our baseline publishes **127.0.0.1:8080 only**. It is reachable through the SSH tunnel, but has not yet been configured with a complete egress policy. A compromised application may still reach the host, LAN, or Internet through its rootless network. MCS does not filter IP traffic.

**barnbarn on VM:**

**VM · barnbarn**

```bash
podman port training-web
```

Example output · exit 0

```text
8080/tcp -> 127.0.0.1:8080
```

8080/tcp is the Python listener inside the container. The address on the right binds it to port 8080 on the VM’s IPv4 loopback interface.

**VM · barnbarn**

```bash
podman info --debug
```

Example output (excerpt) · exit 0

```text
  networkBackend: netavark
  rootlessNetworkCmd: pasta
    rootless: true
    selinuxEnabled: true
```

Look for rootless, selinuxEnabled, networkBackend and rootlessNetworkCmd. They describe this account’s engine configuration on this VM.

**VM · barnbarn**

```bash
podman network ls
```

Example output · exit 0

```text
NETWORK ID    NAME        DRIVER
2f259bab93aa  podman      bridge
```

These are networks in barnbarn’s Podman store. Inspect the specific app’s mode to find its actual connection.

**VM · barnbarn**

```bash
podman inspect training-web
```

Example output (excerpt) · exit 0

```text
          "ImageName": "localhost/training-web:lab",
          "ProcessLabel": "system_u:system_r:container_t:s0:c393,c764",
               "User": "10001:10001",
               "ReadonlyRootfs": true,
```

These fields come from the created container. Compare its image, user and runtime settings with the flags or unit source used to launch it.

**VM · barnbarn**

```bash
ss -lnt
```

Example output (excerpt) · exit 0

```text
State  Recv-Q Send-Q Local Address:Port Peer Address:Port
LISTEN 0      128        127.0.0.1:8080      0.0.0.0:*
```

The local-address column identifies the listener. Look for the Python port on 127.0.0.1.

Record the actual rootless network helper and backend; do not assume Docker bridge behavior. The presence or absence of `host.containers.internal` is not an access-control boundary. Test the host's real addresses as well as any synthetic gateway.

## Build a reachability matrix before opening ports

| Source | Destination | Baseline expectation |
| --- | --- | --- |
| VM host | 127.0.0.1:8080 | Allowed |
| Workstation through SSH tunnel | Service | Allowed |
| A second VM/LAN client | VM address:8080 | Denied; no public bind |
| Container | Its own loopback:8080 | Allowed |
| Container | A host service/LAN address | Unrestricted unless separately controlled; measure |
| Container | Approved external endpoint | Policy decision pending |
| Container with `--network none` | External destinations | No network path |

Use only hosts and endpoints you control for tests. Test IPv4 and IPv6 independently, with a known listening endpoint as a positive control. A failed DNS lookup does not prove that direct-IP egress is blocked.

A simple bounded connection probe uses the Python already in the image:

**VM · barnbarn → container**

```bash
podman exec training-web python3 -c \
  'import socket; s=socket.create_connection(("127.0.0.1", 8080), timeout=3); s.close()'
```

Example · no terminal output · exit 0

A successful connect and close confirms the container can reach its own HTTP listener. This particular probe stays on container loopback.

This first connection stays inside the container. To extend the experiment, substitute a controlled listening test service. Capture the source address observed by that service; rootless forwarding can alter what remote peers see.

## An optional backend-only network

This file describes a separate experiment, not a change to the baseline:

```ini
{{#include ../examples/quadlet/backend.network}}
```

Install it in the same user Quadlet directory and reload. To use it, a separate backend container sets `Network=backend.network` and publishes no host ports. Test peer communication and failed external routing on the installed backend. “Internal” is not a universal guarantee of no host access, and attaching a second routable network can reintroduce egress.

For the strongest simple no-network probe, run a one-shot container with `--network none`; this also prevents a normal network-published web service, so it is not a drop-in replacement for our server.

**Checkpoint:** write the exact permitted destinations and the enforcement point before declaring egress contained.

<details>
<summary>Worked solution: state what the network tests establish</summary>

1. With the web service running, inspect the host publish address in the **VM · barnbarn** shell.

```bash
podman port training-web
curl -fsS --max-time 5 http://127.0.0.1:8080/healthz
```

2. Expect VM loopback port 8080 to forward to container TCP port 8080 and the response `ok`. This demonstrates an inbound path. For the optional isolated peer exercise with both lab images installed, run `just network` on the **workstation** and record the IPv4 and IPv6 results independently.
3. Sample baseline answer: “Required external destinations: none for this static site. An outbound deny rule has not been demonstrated on the baseline network.” Peer DNS/HTTP on the temporary network demonstrates that peer path only. To claim outbound filtering, identify the enforcing firewall or network boundary and verify allowed and denied paths to controlled listening endpoints on each IP family.

</details>

<details>
<summary>Designing production ingress and host protection</summary>

A production variant can terminate TLS in a separately managed reverse proxy, exposing only required front-end ports while keeping the application backend private. Use a separate account or VM for distinct trust domains, keep certificates out of the application container, and test that the backend is inaccessible from external interfaces. A proxy does not prevent the application sending malicious responses or attacking destinations it can still reach.

Host firewall rules must match the actual packet path. Rootful bridges, rootless userspace networking, IPv4 NAT, and IPv6 can traverse different hooks and appear under different identities. Docker's `DOCKER-USER` chain is not a portable Podman policy API. On Debian, inspect the existing nftables rules and identify their owner before adding rules. Do not flush tables maintained by the host firewall or container networking.

Once topology is known, enforce default-deny egress at a demonstrable boundary: a dedicated VM firewall or upstream network boundary is easier to reason about than guessing the helper's packet ownership. Add explicit DNS, database, update-proxy, and service destinations as needed. Restrict management-plane addresses, cloud metadata endpoints if present, and other tenants. Verify after reboot and firewall reload.

An HTTP proxy setting alone is advisory; compromised code can ignore it. Force traffic through the approved proxy using network controls if that is the requirement. In this course `--http-proxy=false` also avoids automatically passing the host's proxy environment into the app.

</details>

Reference: [Podman network creation](https://docs.podman.io/en/latest/markdown/podman-network-create.1.html). The final firewall rules remain dependent on your VM's network details.

<details>
<summary>Use both loopback addresses correctly</summary>

When Go listens on :8080 inside its own container, a probe inside Go uses port 8080. The VM client uses 127.0.0.1:8081 because the Go unit maps that host port. A successful VM request says nothing about reachability from a second LAN machine.

</details>

## Run a dual-stack DNS and HTTP test

On the **workstation**, run `just network` after deploying. The script asks Netavark to allocate an internal dual-stack network, starts a Go peer, then resolves the name `peer` separately for IPv4 and IPv6 from a Python client. Both clients request /healthz; the script also checks the IPv4 routing table and removes the two probe containers and their network. The application units keep their original loopback ports throughout.

As **barnbarn**, `LAB_NETWORK_MODE=bridge bash ~/code/scripts/network-lab.sh` runs the same checks with a rootless bridge and an expected IPv4 default route. Set both `LAB_IPV4_CIDR` and `LAB_IPV6_CIDR` to reviewed unused prefixes to select fixed subnets, and `LAB_DNS` to an approved resolver to configure upstream DNS. The internal peer test measures service discovery. An upstream DNS test additionally needs a name known to that resolver. Neither profile changes host forwarding or the VM’s host firewall rules.
