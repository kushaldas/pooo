# 15. Compromise simulation and acceptance tests

**Goal:** collect evidence that the configured restrictions survive arbitrary application commands.

Use `podman exec` as the normal application UID. Do not use `--privileged`, switch to container root, or install exploit tools for the baseline test. These probes represent application code execution within the deployed configuration, not every possible exploit path.

Run from **barnbarn** with the Quadlet service active:

**VM · barnbarn**

```bash
curl --fail http://127.0.0.1:8080/
```

Example output (excerpt) · exit 0

```text
Hello from a contained training service
```

The greeting is a real response from Python. In the two-service exercise this also checks that Python stays up while Go is stopped.

**VM · barnbarn → container**

```bash
podman exec training-web id
```

Example output · exit 0

```text
uid=10001(10001) gid=10001(10001) groups=10001(10001)
```

Read the numeric UID and GID inside the workload. Both identify the non-root application identity.

**VM · barnbarn → container**

```bash
podman exec training-web cat /proc/self/attr/current
```

Example output · exit 0

```text
system_u:system_r:container_t:s0:c25,c872
```

The kernel reports the context of the process reading this file inside the container. Find container_t and compare its categories with the host-side inspection.

**VM · barnbarn → container**

```bash
podman exec training-web sh -c 'grep -E "^(CapEff|NoNewPrivs|Seccomp):" /proc/1/status'
```

Example output · exit 0

```text
CapEff:	0000000000000000
NoNewPrivs:	1
Seccomp:	2
```

CapEff is a hexadecimal mask: zero means no effective capabilities. NoNewPrivs 1 prevents privilege gain across exec; Seccomp 2 means filter mode.

**VM · barnbarn → container**

```bash
podman exec training-web sh -c 'test ! -S /run/podman/podman.sock && test ! -S /var/run/docker.sock'
```

Example · no terminal output · exit 0

Both socket-path tests succeeded. These two common engine API sockets were absent at the checked paths.

**VM · barnbarn → container**

```bash
podman exec training-web sh -c 'touch /srv/site/unwanted-change'
```

Example output · exit 1

```text
touch: cannot touch '/srv/site/unwanted-change': Read-only file system
```

The write was refused. The error text identifies a read-only filesystem; compare it with the permission-denied read in the MCS exercise.

**VM · barnbarn → container**

```bash
podman exec training-web sh -c 'touch /tmp/allowed-scratch && rm /tmp/allowed-scratch'
```

Example · no terminal output · exit 0

The payload created and removed the scratch file. This positive control demonstrates that the process can still write to the designated temporary mount.

The content write must fail; the scratch write must succeed. The socket absence test checks common locations only: also review all mounts in `podman inspect`, because a socket could be mounted under another name. Do not infer absence of host access from a path name alone.

| Test | Required evidence | If it fails |
| --- | --- | --- |
| Host security | Enforcing, SELinux-enabled engine, no permissive workload domain | Stop before interpreting SELinux tests |
| Application positive control | Greeting and health response | Fix workload configuration first |
| Identity | Rootless engine and payload UID 10001 | Inspect manager/account and container user |
| Capabilities / NNP / seccomp | Zero effective capabilities, NNP 1, seccomp filter mode | Inspect generated run flags and actual process |
| Mount protection | Read-only root/content; intended scratch works | Review both DAC and mount flags |
| MCS isolation | Chapter 6 three-control experiment and matching AVC | Compare categories, types, mode bits, and policy |
| Host management boundary | No engine sockets, admin credentials, broad host mounts | Remove the grant; rotate exposed credentials |
| Resource ceilings | Effective cgroup values from chapter 11 | Fix delegation/flags; do not waive silently |
| Network | Chapter 9 IPv4/IPv6 reachability matrix | Fix policy at the actual packet path |
| Lifecycle | Logout and reboot restore service with same restrictions | Review linger, install target, startup dependencies |
| Recovery | Known-good config/image and restored data tested | Repair backup/rollback process |

## Recovery rehearsal

Stop the application with `systemctl --user stop training-web.service` and confirm the port is no longer served. Start it again and recheck. In a separate optional health-action lab, deliberately stop the server's ability to serve requests, confirm unhealthy status, and check whether the configured failure action actually restarts it. Preserve a console and a known-good Quadlet copy.

<details>
<summary>Worked solution: distinguish a stopped service from a failed HTTP probe</summary>

1. On the disposable **VM as barnbarn**, first verify the known-good endpoint. Continue only if the greeting is returned.

```bash
curl -fsS --max-time 5 http://127.0.0.1:8080/
```

2. Stop the owning unit and test the same URL. Expect the unit to be inactive and the connection to fail. If you receive an HTTP response, check which process owns the listener with `ss -ltnp`.

```bash
systemctl --user stop training-web.service
systemctl --user is-active training-web.service
curl -fsS --max-time 5 http://127.0.0.1:8080/
```

3. Restore the unit and allow time for readiness. Expect the greeting and a successful health check.

```bash
systemctl --user start training-web.service
bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:8080/
podman healthcheck run training-web
```

This tests an intentional stop/start. For the separate health-failure experiment, see the [recorded failure and remediation results](16-vm-handoff.md#runtime-evidence). A successful manual restart supplies no evidence that unhealthy status alone triggered a restart.

</details>

**Checkpoint:** every result has a command, actual output, date, version context, and conclusion in `validation/DEBIAN-RESULTS.md`. Unknown or blocked is a valid result; it is not a pass.

<details>
<summary>Worked solution: write a reproducible acceptance result</summary>

1. With the chapter’s service running, capture the setting and the two controls in the **VM · barnbarn** shell. These commands use a disposable scratch file and attempt a write to a new file on the expected read-only mount.

```bash
date -u
dpkg-query -W sunet-podman selinux-policy-default
podman exec training-web id
podman exec training-web python3 -c 'import tempfile; f=tempfile.TemporaryFile(dir="/tmp"); f.write(b"x"); f.close()'
printf 'Scratch exit: %s\n' "$?"
podman exec training-web python3 -c 'import tempfile; tempfile.TemporaryFile(dir="/srv/site").close()'
printf 'Site exit: %s\n' "$?"
```

2. Expected: UID 10001, scratch exit 0, and a nonzero site exit with “Read-only file system”. A generic permission error needs a mount/DAC/label check. If both writes fail, the positive control failed.
3. In your evidence record include the actual UTC time, versions, commands, output, exit statuses and conclusion. A suitable conclusion **if those values match** is “UID 10001 could create a temporary file in /tmp; the site mount refused file creation.” Record the chapter 6 audit-attribution result separately.

</details>

<details>
<summary>What a successful test suite does not establish</summary>

We did not prove that no kernel/runtime exploit exists, that every allowed syscall is safe, that secrets cannot be exfiltrated to an allowed destination, or that an application cannot corrupt its own authorized data. We also did not establish that rootless service-owner compromise is contained to one container.

Use the suite as a repeatable deployment gate and as a way to learn which control caused which outcome. Re-run it after policy, mapping, mount, runtime, network, or image changes. For hostile multi-tenant code, add VM separation and assess the management plane independently.

</details>

<details>
<summary>Record a denial precisely</summary>

For a failed write, record the target path, numeric UID, error text and exit status. Pair it with a successful /tmp write by the same process. If both fail, investigate container state and scratch permissions before drawing a conclusion about the content mount.

</details>
