# 13. Protect the host and management plane

**Goal:** keep ordinary container compromise from becoming access to an administrative interface.

The strongest mount rule is simple: do not mount an asset the application does not need. The baseline has no host root, device, engine socket, host PID namespace, host network namespace, or administration credentials.

| Boundary | Review action |
| --- | --- |
| Host administration | Separate admin login from `barnbarn`; no sudo for the workload account |
| Podman API | Do not expose or mount its socket to the application |
| Deployment configuration | Keep Quadlets and build inputs outside writable container mounts |
| SELinux | Enforcing; no permissive container domain; reviewed booleans and modules |
| Kernel/runtime | Maintain supported updates and planned reboot windows |
| Storage | Dedicated application directories; quotas/retention; off-host backups |
| Network | Protect SSH and management APIs; verify denied egress to sensitive targets |
| Monitoring | Export logs to an independent destination with limited credentials |

**Admin on VM:** inspect the workload's account and host exposure:

**VM · administrator**

```bash
id barnbarn
```

Example output · exit 0

```text
uid=1001(barnbarn) gid=1001(barnbarn) groups=1001(barnbarn)
```

The UID and GID identify barnbarn on the host. Check its supplementary groups for unexpected administrative membership.

**VM · administrator**

```bash
sudo -l -U barnbarn
```

Example output · exit 0

```text
User barnbarn is not allowed to run sudo on localhost.
```

The policy query completed successfully and reported that barnbarn is not allowed to run sudo. This verifies an account restriction even though the administrator’s lookup exited 0.

**VM · administrator**

```bash
sudo ss -lntup
```

Example output (excerpt) · exit 0

```text
Netid State  Recv-Q Send-Q Local Address:Port Peer Address:PortProcess
tcp   LISTEN 0      128        127.0.0.1:8080      0.0.0.0:*    users:(("pasta",pid=40324,fd=153))
tcp   LISTEN 0      128          0.0.0.0:22        0.0.0.0:*    users:(("sshd",pid=21935,fd=7))
tcp   LISTEN 0      128             [::]:22           [::]:*    users:(("sshd",pid=21935,fd=8))
```

Read the local address and port together. A loopback bind restricts local ingress; a wildcard address listens across interfaces of that address family.

**VM · administrator**

```bash
sudo semanage permissive -l
```

Example output (excerpt) · exit 0

```text
Builtin Permissive Types
dhcpc_hook_t
systemd_hibernate_resume_t
systemd_zram_generator_t
go_fdo_server_t
…
virtsecretd_t
bootupd_t
```

The headings distinguish local permissive overrides from policy-supplied permissive types. Check specifically for the workload domain when investigating an unexpected success.

**VM · administrator**

```bash
sudo nft list ruleset
```

Example output (excerpt) · exit 0

```text
table inet firewalld { # progname firewalld
	flags owner,persist
	chain mangle_PREROUTING {
		type filter hook prerouting priority mangle + 10; policy accept;
		jump mangle_PREROUTING_POLICIES
…
	}
}
```

The nftables inventory shows rules loaded on the guest. The active firewalld zone and the observed socket bind are additional evidence for the ingress path.

**barnbarn on VM:**

**VM · barnbarn**

```bash
systemctl --user is-enabled podman.socket
```

Example output · exit 1

```text
disabled
```

Disabled describes the socket unit’s startup configuration. systemctl returns a nonzero status for this expected answer.

**VM · barnbarn**

```bash
systemctl --user is-active podman.socket
```

Example output · exit 3

```text
inactive
```

Inactive describes the socket right now. Compare this with the previous command, which asked about startup configuration.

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

An absent or inactive socket is expected if no API client needs it. Podman CLI and Quadlet do not require a permanently running Docker-like daemon. If the socket is intentionally active for other tooling, document and restrict its consumers rather than assuming it is harmless because it is rootless.

**Checkpoint:** a host process must never execute application-writable files with administrator privileges.

<details>
<summary>Worked solution: trace a privileged service back to its inputs</summary>

1. On the **VM as administrator**, pick the actual privileged unit under review. This read-only example uses the SSH daemon.

```bash
systemctl cat sshd.service
systemctl show sshd.service -p User -p ExecStart -p FragmentPath -p DropInPaths
namei -l /usr/sbin/sshd
ls -lZ /usr/sbin/sshd
```

2. Read the unit and any drop-ins for executable, script and environment-file paths. For each real path repeat `namei -l` and `ls -lZ`. Inspect parent directories too: a writable parent can permit replacing a file even when the file itself is read-only.
3. A root-run script under a barnbarn-writable directory would fail this checkpoint. Keep executable inputs under administrator control and treat application-writable files as data. The SSH example checks one path; a host-wide conclusion requires the same review for every relevant service, timer and maintenance job, including ACLs where present.

</details>

<details>
<summary>Optional host controls and their limits</summary>

A production profile may add secure/measured boot, disk encryption, integrity monitoring, audit collection, a restricted SSH configuration, application allowlisting such as fapolicyd, and distribution-supported compliance profiles. Each has its own operational requirements. Disk encryption protects offline media; it does not stop a running application reading data it is authorized to read. Host application allowlisting is not a universal interpreter or container escape barrier.

Review supported kernel settings and unused services against the actual workload. Do not indiscriminately disable user namespaces: rootless Podman needs them. Do not weaken system-wide cryptographic policy to accommodate an old image. Isolate or update the incompatible application instead.

Security profiles should be evaluated in a snapshot with console recovery and service regression tests. Automated remediation can alter networking, authentication, mounts, or kernel configuration. A score alone is not an acceptance criterion.

SSH to the lab as `almalinux` with your own authorized workstation key. Keep that credential in the administrative account. The non-sudo `barnbarn` account owns the rootless services.

</details>

<details>
<summary>Work backwards from the service owner</summary>

1. On the **VM as barnbarn**, list only the actual bind mounts of the running workload:

```bash
podman inspect training-web --format '{{range .Mounts}}{{if eq .Type "bind"}}{{println .Source .Destination .RW}}{{end}}{{end}}'
ls -ldZ "$HOME/container-lab/site"
namei -l "$HOME/container-lab/site"
```

2. For each additional bind source printed, repeat the path and owner checks on that exact source. Look for privileged scripts, service inputs and credential directories among the paths reachable from the payload.


Inspect the mounts and identify the host owner of each source. The website needs its document root, but it has no use for the SSH key, the Go compiler, or the directory containing the Quadlets. Keeping these outside the mounted tree removes paths by which application writes could affect a later deployment.

</details>
