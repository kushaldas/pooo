# 7. Capabilities, seccomp, and immutable filesystems

**Goal:** reduce what compromised application code can change or ask the kernel to do.

Start the hardened CLI version as **barnbarn**. Ensure earlier `training-web` containers have been stopped and removed first.

**VM · barnbarn**

```bash
podman run -d --name training-web --user 10001:10001 \
  --publish 127.0.0.1:8080:8080 \
  --volume "$HOME/container-lab/site:/srv/site:ro,Z" \
  --read-only --read-only-tmpfs=false \
  --tmpfs /tmp:rw,noexec,nosuid,nodev,size=16m,mode=1777 \
  --cap-drop all --security-opt no-new-privileges \
  --pids-limit 64 --memory 256m --cpus 0.5 \
  --http-proxy=false --log-driver journald \
  localhost/training-web:lab
```

Example output · exit 0

```text
3a0ac113fc2184be4309a7586066d140eed3cf008fc04bca7013b6a67ef3ebec
```

The long value is the new container ID. Detached startup returns before the application or probe has necessarily completed its work.

**VM · barnbarn**

```bash
bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:8080/healthz
```

Example output · exit 0

```text
curl: (56) Recv failure: Connection reset by peer
ok
```

The returned body came through the published loopback port. The helper retries during startup, so a transient connection error may precede the successful response.

The default seccomp profile remains enabled; we do not replace it with `unconfined`. Automatic writable rootfs tmpfs mounts are disabled so that the only explicitly added scratch location is `/tmp` (runtime-provided mounts such as `/dev` still exist).

## Inspect the real process

**VM · barnbarn → container**

```bash
podman exec training-web sh -c 'id; grep -E "^(CapEff|NoNewPrivs|Seccomp):" /proc/1/status'
```

Example output · exit 0

```text
uid=10001(10001) gid=10001(10001) groups=10001(10001)
CapEff:	0000000000000000
NoNewPrivs:	1
Seccomp:	2
```

UID and GID are both 10001. The all-zero CapEff mask means there are no effective capabilities, NoNewPrivs 1 prevents privilege gain across exec, and Seccomp 2 means filter mode.

**VM · barnbarn → container**

```bash
podman exec training-web sh -c 'touch /app/should-fail'
```

Example output · exit 1

```text
touch: cannot touch '/app/should-fail': Read-only file system
```

The write was refused. The error text identifies a read-only filesystem; compare it with the permission-denied read in the MCS exercise.

**VM · barnbarn → container**

```bash
podman exec training-web sh -c 'touch /srv/site/should-fail'
```

Example output · exit 1

```text
touch: cannot touch '/srv/site/should-fail': Read-only file system
```

The write was refused. The error text identifies a read-only filesystem; compare it with the permission-denied read in the MCS exercise.

**VM · barnbarn → container**

```bash
podman exec training-web sh -c 'touch /tmp/should-work && rm /tmp/should-work'
```

Example · no terminal output · exit 0

The payload created and removed the scratch file. This positive control demonstrates that the process can still write to the designated temporary mount.

Expected: UID 10001, `CapEff` all zeroes, `NoNewPrivs: 1`, `Seccomp: 2`. Writes to `/app` and content fail; `/tmp` works. A denial to `/app` as UID 10001 may involve DAC as well as read-only mounting. Inspect `podman inspect training-web` and `/proc/1/mountinfo` to verify the mount restrictions separately.

**VM · barnbarn → container**

```bash
podman exec training-web cat /proc/1/mountinfo
```

Example output (excerpt) · exit 0

```text
599 682 254:1 /home/barnbarn/container-lab/site /srv/site ro,relatime - ext4 /dev/vda1 rw,seclabel,discard,errors=remount-ro
614 682 0:95 / /tmp rw,nosuid,nodev,noexec,relatime - tmpfs tmpfs rw,context="system_u:object_r:container_file_t:s0:c244,c512",size=16384k,uid=1001,gid=1001,inode64
```

These rows were read from the Debian validation guest. Mount IDs, filesystem devices and category numbers vary. Find /srv/site and /tmp in their respective mount rows. The mount options show which path is read-only and which accepts writes.

**VM · barnbarn**

```bash
podman inspect training-web
```

Example output (excerpt) · exit 0

```text
          "ImageName": "localhost/training-web:lab",
          "ProcessLabel": "system_u:system_r:container_t:s0:c469,c609",
               "User": "10001:10001",
               "ReadonlyRootfs": true,
```

These fields come from the created container. Compare its image, user and runtime settings with the flags or unit source used to launch it.

**Checkpoint:** all positive service tests must still succeed. Hardening that breaks the service has not met the goal.

<details>
<summary>Worked solution: check the service still does its job</summary>

1. Run these checks **before stopping the container**, in the VM’s **barnbarn** shell with the hardened CLI container running.

```bash
set -o pipefail
curl -fsS --max-time 5 http://127.0.0.1:8080/ | cmp - "$HOME/container-lab/site/index.html"
printf 'Page comparison exit: %s\n' "$?"
curl -fsS --max-time 5 http://127.0.0.1:8080/healthz
```

2. Expect comparison status 0 and the health response `ok`. A running process with an unreadable page still fails this test.
3. Pair those successes with the earlier failed write to the read-only site and the successful temporary write. If HTTP fails, check `podman ps -a`, `podman port training-web` and `podman logs --tail 20 training-web` as barnbarn before changing restrictions.

</details>

**VM · barnbarn**

```bash
podman stop training-web
```

Example output · exit 0

```text
training-web
```

Podman finished stopping this named container. Its image and bind-mounted content remain available for the next exercise.

**VM · barnbarn**

```bash
podman rm training-web
```

Example output · exit 0

```text
training-web
```

The stopped container was removed, freeing its name for the next run.



<details>
<summary>Capabilities, no-new-privileges, and seccomp solve different problems</summary>

Capabilities split privileged operations into narrower permissions. This static service needs none: it listens on an unprivileged port, does not configure networking, mount filesystems, or change ownership. Start with all dropped and justify each addition for a real application. Avoid restoring a large default set to solve one unexplained error.

No-new-privileges constrains gaining privilege through exec transitions such as setuid programs and file capabilities. It does not revoke existing authority, prevent all process creation, or neutralize vulnerabilities in the kernel. Read-only filesystems reduce persistence but do not stop an attacker executing code in memory or using the installed Python interpreter.

Seccomp filters system calls. `Seccomp: 2` confirms filter mode, not which exact filter is installed. The effective restrictions also depend on runtime and architecture. A custom profile must preserve required startup and steady-state calls, be version-controlled, and have positive workload tests. Do not copy an arbitrary syscall allowlist from another architecture.

For a custom-profile extension, begin with the installed distribution profile, record its package and checksum, and narrow only operations the application demonstrably does not need. Add `SeccompProfile=/absolute/path/to/reviewed.json` to a separate Quadlet drop-in after validating the profile locally. Trace representative startup, normal requests, failures, and shutdown, but remember that observed traces alone are an incomplete specification. Re-run after runtime, libc, or application updates.

</details>

For a lab on which image files the payload UID may start directly, see [chapter 19’s Python, Go and pager examples](19-executable-allowlist.md).

<details>
<summary>Why not add every systemd sandbox directive?</summary>

A Quadlet service launches Podman, which must create namespaces, access its storage, and invoke runtime helpers. Applying `PrivateUsers`, `ProtectHome`, `RestrictNamespaces`, or a broad `SystemCallFilter` to that launcher can break these operations rather than simply harden the application. A `[Service] NoNewPrivileges=yes` may also interfere with subordinate-ID helpers in rootless setups.

Use container-native restrictions first and inspect the payload's effective state. Add systemd restrictions individually with a clear understanding of whether they act on the launcher, conmon, or payload cgroup. A high `systemd-analyze security` score is not proof of container containment.

</details>

<details>
<summary>Follow a temporary write</summary>

An HTTP server may need scratch space while processing a request. The tmpfs gives /tmp its own mount and size limit. A successful scratch write alongside a failed content write demonstrates two distinct mount contracts within one process. After the container is recreated, that scratch file should be gone.

</details>
