# 14. Updates, logs, backups, and recovery

**Goal:** keep containment effective after the first successful boot.

Treat host packages, application images, deployment configuration, and application data as four separate update streams. A new host Podman package does not patch Python inside an old image; rebuilding an image does not reboot a vulnerable host kernel.

## A controlled update workflow

1. Record the running image ID and source Quadlet, and preserve a known-good image reference.
2. Build or pull a reviewed candidate under a new tag or digest. Run it on a separate loopback port with a separate content directory; never apply two private `Z` relabels to the same live path.
3. Run the positive and negative tests, including MCS and network policy.
4. Stop the main service, update its image reference, reload, and restart in a maintenance window.
5. Check health and real requests; restore the previous reference if needed.

For our local image, build `localhost/training-web:candidate` and update `Image=` explicitly after validation. A production registry deployment should record the exact digest and the trust/provenance verification used.

<details>
<summary>Automatic updates are an alternative policy, not digest pinning</summary>

Quadlet can opt into `AutoUpdate=registry` for a suitable fully qualified moving registry reference. Podman's auto-update service and timer then drive checks and restarts. An immutable digest remains the same content and is not a moving release channel. The baseline uses `Pull=never` and a deliberately built local image, so it is not configured for registry auto-update.

If experimenting with automatic updates, use a separate service, inspect `podman auto-update --dry-run`, and enable the timer in the same user manager that owns the service. Test rollback, registry outage, authentication failure, unhealthy startup, and application-level failure. Process startup/readiness and HTTP correctness are different; rollback behavior is only as good as the startup failure signal actually delivered to systemd.

</details>

## Logs and health

**barnbarn on VM:**

**VM · barnbarn**

```bash
journalctl --user -u training-web.service --since today --no-pager
```

Expect timestamped entries from the named user unit. The deployed host stores per-user journals. If a manual installation reports insufficient permissions, use the administrator’s UID and unit filters to read the same events.

**VM · barnbarn**

```bash
podman logs --tail 50 training-web
```

Example · no terminal output · exit 0

This is the container log visible to the workload account. If it prints nothing, check the administrator’s unit journal and test HTTP directly.

**VM · barnbarn**

```bash
podman healthcheck run training-web
```

Example · no terminal output · exit 0

The probe ran inside this container. Exit 0 means this invocation succeeded; the next inspection can show the recorded health state.

Application logs can contain attacker-controlled content. Avoid putting credentials in them. On the VM, confirm persistent journal availability and configure bounded retention appropriate to disk capacity; the baseline does not set a host-wide journal limit for an unknown machine.

SELinux AVC logs and external service monitoring complement application logs. A compromised app can claim it is healthy. Monitor service restarts, denied accesses, resource pressure, image drift, and backup freshness from outside the container.

## Backup and restore exercise

The baseline's fake content can be restored without a live database. As **barnbarn**:

**VM · barnbarn**

```bash
systemctl --user stop training-web.service
```

Example · no terminal output · exit 0

The service was stopped through its owning user manager. The later request tests what that means for clients.

**VM · barnbarn**

```bash
mkdir -p "$HOME/container-lab/backups"
```

Example · no terminal output · exit 0

The directory now exists for the next step. mkdir -p also succeeds when an earlier run already created it.

**VM · barnbarn**

```bash
chmod 700 "$HOME/container-lab/backups"
```

Example · no terminal output · exit 0

Mode 0700 reserves directory traversal and access to the backup owner.

**VM · barnbarn**

```bash
tar -C "$HOME/container-lab/site" -czf "$HOME/container-lab/backups/site-lab.tgz" .
```

Example · no terminal output · exit 0

tar wrote the site tree to the gzip archive outside the document root. The dot selects the tree beneath the chosen base directory.

**VM · barnbarn**

```bash
mkdir -p "$HOME/container-lab/restore-check"
```

Example · no terminal output · exit 0

The directory now exists for the next step. mkdir -p also succeeds when an earlier run already created it.

**VM · barnbarn**

```bash
tar -C "$HOME/container-lab/restore-check" -xzf "$HOME/container-lab/backups/site-lab.tgz"
```

Example · no terminal output · exit 0

The archive was unpacked into a separate restore directory. The live document root remains available for a byte comparison.

**VM · barnbarn**

```bash
cmp "$HOME/container-lab/site/index.html" "$HOME/container-lab/restore-check/index.html"
```

Example · no terminal output · exit 0

cmp prints nothing for identical files. Exit 0 verifies that the restored index matches the original bytes.

**VM · barnbarn**

```bash
systemctl --user start training-web.service
```

Example · no terminal output · exit 0

The user manager accepted the start request. The HTTP request below tests when the application can actually answer.

**VM · barnbarn**

```bash
bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:8080/
```

Example output · exit 0

```text
curl: (7) Failed to connect to 127.0.0.1 port 8080 after 2 ms: Could not connect to server
Hello from a contained training service
```

The returned body came through the published loopback port. The helper retries during startup, so a transient connection error may precede the successful response.

This checks content recovery only. To validate service recovery, use a separate Quadlet/name/loopback port and mount `restore-check` with `:ro,Z`, then verify the greeting and its process/mount labels. Do not restore stale private categories over another live service. Production database backups need application-consistent snapshots or native dumps, off-host retention, and restore tests.

## Responding to suspected compromise

Isolate the service's network exposure, preserve relevant logs and configuration evidence, and stop it through systemd. Rotate exposed credentials at their issuing services. Rebuild from known-good inputs, inspect persistent data for tampering, and patch the entry point. If host compromise is plausible, rebuild the host from trusted media; recreating only the container is insufficient.

**Checkpoint:** demonstrate a content restore and a configuration/image rollback, recording which data is lost or preserved.

<details>
<summary>Worked solution: verify restored content and roll back a release</summary>

1. After the restore exercise, compare both files in the **VM · barnbarn** shell. Each comparison should exit 0.

```bash
cmp "$HOME/container-lab/site/index.html" "$HOME/container-lab/restore-check/index.html" &&
cmp "$HOME/container-lab/site/healthz" "$HOME/container-lab/restore-check/healthz"
```

2. Open a **VM administrator** shell with `just ssh`. Save the root-managed Quadlet in the administrator's temporary directory before testing an edit.

```bash
unit="/etc/containers/systemd/users/$(id -u barnbarn)/training-web.container"
saved=$(mktemp -d)
cd /
cp "$unit" "$saved/training-web.container"
sudo /usr/local/sbin/bb inspect training-web --format '{{.Image}}'
```

3. In the same administrator shell, restore the saved definition and check the source, generated command and HTTP response.

```bash
sudo install -m 0644 "$saved/training-web.container" "$unit"
sudo /usr/local/sbin/mgr daemon-reload
sudo /usr/local/sbin/mgr cat training-web.service
sudo /usr/local/sbin/mgr restart training-web.service
bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:8080/
cmp "$saved/training-web.container" "$unit"
```

4. The separate image-pair rehearsal requires the **two-service deployment** and a previous pair saved by its deployment helper. In the **VM · barnbarn** shell read `cat "$HOME/.local/state/training/previous"`. If there is no saved pair, defer this part. In a maintenance window run `just rollback` then `just verify` from the **workstation**. Back as **barnbarn**, run `podman inspect --format '{{.Name}} {{.Image}}' training-web training-go` and compare the IDs with the first two saved lines in web/Go order.
5. Record the result separately for site bytes, unit source and running images. Recreating a container discards its writable layer and scratch space. Its bind-mounted site persists; an image rollback cannot recover an earlier version of that site.

</details>

Reference: [Podman auto-update](https://docs.podman.io/en/latest/markdown/podman-auto-update.1.html).

<details>
<summary>Recover the document root</summary>

Back up the static tree while the service is stopped, unpack it into restore-check, and compare the actual index bytes. A tar exit code tells you the archive could be read. The comparison tells you that this file survived. Verify healthz as well before using the restored directory.

</details>

On the lab VM the volatile journal denied access to the workload account. As **VM administrator**, read the records for the service owner and unit with the following command (use training-go.service for Go).

**VM · administrator**

```bash
sudo journalctl "_UID=$(id -u barnbarn)" _SYSTEMD_USER_UNIT=training-web.service -n 20 --no-pager
```

Example output (excerpt) · exit 0

```text
Nov 18 22:41:01 localhost.localdomain training-web[37510]: 127.0.0.1 - - [18/Nov/2026 22:41:01] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:41:32 localhost.localdomain training-web[37510]: 127.0.0.1 - - [18/Nov/2026 22:41:32] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:42:03 localhost.localdomain training-web[37510]: 127.0.0.1 - - [18/Nov/2026 22:42:03] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:42:34 localhost.localdomain training-web[37510]: 127.0.0.1 - - [18/Nov/2026 22:42:34] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:43:17 localhost.localdomain training-web[40334]: 127.0.0.1 - - [18/Nov/2026 22:43:17] "GET /healthz HTTP/1.1" 200 -
…
Nov 18 22:43:22 localhost.localdomain training-web[41131]: 127.0.0.1 - - [18/Nov/2026 22:43:22] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:43:23 localhost.localdomain training-web[41131]: 192.168.122.29 - - [18/Nov/2026 22:43:23] "GET / HTTP/1.1" 200 -
```

These entries match the workload UID and the named user unit in the host journal. Timestamps let you correlate unit lifecycle and HTTP requests.
