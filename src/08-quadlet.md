# 8. Convert the application to Quadlet

**Goal:** express the working container declaratively and let systemd manage its lifecycle.

A Quadlet `.container` file is input to the systemd generator. The administrator installs its source in the directory for one numeric UID. The user's manager generates and runs the service, using the image built in that user's store in chapter 4.

**VM administrator.** Open a second terminal with `just ssh`. Install the unit from the administrator's course checkout.

```bash
cd ~/code
unit_dir="/etc/containers/systemd/users/$(id -u barnbarn)"
sudo install -d -m 0755 "$unit_dir"
sudo install -m 0644 examples/quadlet/training-web.container "$unit_dir/"
sudo /usr/local/sbin/mgr daemon-reload
sudo /usr/local/sbin/mgr show training-web -p SourcePath
```

Expect a source under the per-UID directory you just selected. Return to the workload shell from chapter 3 for the generator and runtime exercises below. The excerpts use 1001 as an example UID. Compare the path with the value from `id -u barnbarn` on your guest.

The complete baseline file is:

```ini
{{#include ../examples/quadlet/training-web.container}}
```

`%h` resolves to this user's home directory. `User` and `Group` are in `[Container]`, so they refer to the payload. `PodmanArgs` carries stable CLI resource flags explicitly; it does not bypass validation. No label-disabling option appears: private `Z` labeling and the engine's default confinement remain active.

## Validate before starting

**VM · barnbarn**

```bash
/usr/lib/systemd/system-generators/podman-system-generator --user --dryrun
```

Example output (excerpt) · exit 0

```text
quadlet-generator[40284]: Loading source unit file /etc/containers/systemd/users/1001/training-go.container
quadlet-generator[40284]: Loading source unit file /etc/containers/systemd/users/1001/training-web.container
---training-web.service---
```

The installed generator shows the unit it can produce from these files. Inspect its service name and generated launch command before starting it.

**VM · barnbarn**

```bash
systemctl --user daemon-reload
```

Example · no terminal output · exit 0

The user manager reran its generators and reloaded unit definitions. Starting or restarting a service is a separate step.

**VM · barnbarn**

```bash
systemctl --user cat training-web.service
```

Example output (excerpt) · exit 0

```text
# /run/user/1001/systemd/generator/training-web.service
SourcePath=/etc/containers/systemd/users/1001/training-web.container
ExecStart=/usr/bin/podman run --name training-web --replace --rm --log-driver journald --cgroups=split --pids-limit 64 --pull never --tmpfs /tmp:rw,noexec,nosuid,nodev,size=16m,mode=1777 --read-only-tmpfs= …
```

The generated unit identifies its source and contains the actual Podman launch command. Persistent edits belong in the .container source.

**VM · barnbarn**

```bash
systemctl --user start training-web.service
```

Example · no terminal output · exit 0

The user manager accepted the start request. The HTTP request below tests when the application can actually answer.

**VM · barnbarn**

```bash
systemctl --user status training-web.service --no-pager
```

Example output (excerpt) · exit 0

```text
● training-web.service - Training web application with layered containment
     Loaded: loaded (/etc/containers/systemd/users/1001/training-web.container; generated)
     Active: active (running) since Wed 2026-11-18 22:43:17 UTC; 24ms ago
 Invocation: 8958c2a7227d445b8b59744af60571de
   Main PID: 40334 (conmon)
…
               ├─40324 /usr/bin/pasta --config-net -t 127.0.0.1/8080-8080:8080-8080 --dns-forward 169.254.1.1 -u none -T none -U none --no-map-gw --quiet --map-guest-addr 169.254.1.2 --netns /run/user/1001 …
               └─40334 /usr/bin/conmon --api-version 1 -c 21a98e31c9df8d412c3a2b94d607d79f8d328de109b504932e0b6b308033a34b -u 21a98e31c9df8d412c3a2b94d607d79f8d328de109b504932e0b6b308033a34b -r /usr/bin/cr …
```

Active describes systemd’s view of the service. Check the HTTP response and container probe for the application’s view.

**VM · barnbarn**

```bash
journalctl --user -u training-web.service -n 50 --no-pager
```

Expect timestamped entries from the named user unit. The deployed host stores per-user journals. If a manual installation reports insufficient permissions, use the administrator’s UID and unit filters to read the same events.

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

If the generator path differs, locate it with `dpkg-query -L sunet-podman` and use the installed path. If an option is rejected, consult the installed manual; do not remove a security restriction merely to make the unit appear. Record the supported equivalent and regenerate.

Use `[Install] WantedBy=default.target` for startup. **Do not run `systemctl --user enable training-web.service`**: the generated service is not an ordinary persistent unit to enable. Linger from chapter 3 supplies the user-manager boot lifecycle.

## Prove equivalence

Repeat the label, capability, no-new-privileges, seccomp, mount, and HTTP checks from earlier chapters. Inspect the generated `ExecStart` for all intended restrictions. A `.container` file in the right directory is not proof that the intended unit is running.

<details>
<summary>Worked solution: compare the generated command with the running service</summary>

1. As **VM · barnbarn**, inspect the generated command and the live container.

```bash
systemctl --user show training-web.service -p ExecStart
podman inspect training-web --format '{{.Config.User}} {{.HostConfig.ReadonlyRootfs}} {{.ProcessLabel}}'
podman exec training-web sh -c 'id; grep -E "^(CapEff|NoNewPrivs|Seccomp):" /proc/self/status'
podman exec training-web findmnt -T /srv/site -no OPTIONS
curl -fsS --max-time 5 http://127.0.0.1:8080/healthz
```

2. Look for UID/GID 10001, a read-only root, a private `container_t` label, zero effective capabilities, `NoNewPrivs: 1`, seccomp mode 2, a read-only site mount and `ok`. If the image lacks `findmnt`, run `podman exec training-web cat /proc/self/mountinfo` and read the mount options for `/srv/site`.
3. If the source and generated command agree but the running values differ, check which unit created the container and when it last restarted. Save the discrepancy before recreating anything.

</details>

**VM · barnbarn**

```bash
podman healthcheck run training-web
```

Example · no terminal output · exit 0

The probe ran inside this container. Exit 0 means this invocation succeeded; the next inspection can show the recorded health state.

**VM · barnbarn**

```bash
podman inspect training-web --format '{{.State.Health.Status}}'
```

Example output · exit 0

```text
healthy
```

This is Podman’s recorded health state for the container after the probe.

Health checks record health; the baseline deliberately does not assume “unhealthy” will restart the process. `Restart=on-failure` responds to service failure. As an optional experiment, if the installed manual supports it, add `HealthOnFailure=kill` in a `[Container]` drop-in and verify the resulting exit/restart behavior. Avoid combining competing restart mechanisms.

**Checkpoint:** log out, log back in, and confirm the service remains available. During a planned VM reboot, verify it starts without first logging in as `barnbarn`.

<details>
<summary>Worked solution: distinguish logout survival from startup after boot</summary>

1. In the **VM · barnbarn** shell record the unit’s start time, then leave the workload shell with `exit`. Close any other barnbarn login sessions so this really tests the last logout.

```bash
systemctl --user show training-web.service -p ActiveEnterTimestamp
```

2. From the **VM administrator** shell (use `just ssh` from the workstation if needed), check the service externally while barnbarn is logged out.

```bash
loginctl show-user barnbarn -p Linger -p Sessions
curl -fsS --max-time 5 http://127.0.0.1:8080/
```

3. Expect linger enabled, no remaining login sessions for barnbarn, and the site greeting. For the separate boot check, wait for an already planned reboot. Log in only as the administrator and repeat the HTTP request before opening a barnbarn shell. Record `cat /proc/sys/kernel/random/boot_id` before and after the reboot to distinguish the two boots. Until that second check runs, record startup after reboot as unverified.

</details>

<details>
<summary>Editing, rolling back, and disabling a generated service</summary>

For an edit: save a copy of the previous source outside the generator search directory, edit the `.container`, run the generator dry run, execute `daemon-reload`, inspect `systemctl --user cat`, and restart. Reloading the manager alone does not recreate the running container.

To stop temporarily, use `systemctl --user stop training-web.service`. To keep it from starting after the next boot, remove/comment the `[Install]` startup relationship in its Quadlet, then reload the user manager and stop it. Alternatively move the source outside the search path and reload. Do not leave a backup with a `.container` extension in that path.

For rollback, restore the known-good source and known-good image reference, regenerate, restart, and rerun acceptance checks. Never hand-edit generator output in the runtime directory: it will be replaced on the next reload or boot.

Do not manually `podman rm -f training-web` while systemd is managing it. Systemd may restart it, and you can create confusing races. Stop the service through systemd first.

</details>

Reference: [Quadlet lifecycle and search paths](https://docs.podman.io/en/latest/markdown/podman-systemd.unit.5.html).

<details>
<summary>Follow one configuration change</summary>

1. Use the active chapter 8 service in the **VM · barnbarn** shell. Compare the same port at each step.

```bash
grep '^PublishPort=' "/etc/containers/systemd/users/$(id -u)/training-web.container"
systemctl --user show training-web.service -p ExecStart
podman port training-web
curl -fsS --max-time 5 http://127.0.0.1:8080/healthz
```

2. Follow VM loopback port 8080 from the source to the publish argument to the live mapping. The final request should return `ok`. If a source edit only appears in the first line, check generation and restart before crediting the new setting.


Read PublishPort in the source, find the corresponding publish argument in the generated service, then compare podman port with the actual curl request. These observations answer three different questions about intent, generated configuration and runtime behavior.

</details>

On the lab VM the volatile journal denied access to the workload account. As **VM administrator**, read the records for the service owner and unit with the following command (use training-go.service for Go).

**VM · administrator**

```bash
sudo journalctl "_UID=$(id -u barnbarn)" _SYSTEMD_USER_UNIT=training-web.service -n 20 --no-pager
```

Example output (excerpt) · exit 0

```text
Nov 18 22:38:57 localhost.localdomain training-web[37510]: 127.0.0.1 - - [18/Nov/2026 22:38:57] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:38:58 localhost.localdomain training-web[37510]: 192.168.122.29 - - [18/Nov/2026 22:38:58] "GET / HTTP/1.1" 200 -
Nov 18 22:38:58 localhost.localdomain training-web[37510]: 192.168.122.29 - - [18/Nov/2026 22:38:58] "GET / HTTP/1.1" 200 -
Nov 18 22:39:02 localhost.localdomain training-web[37510]: 192.168.122.29 - - [18/Nov/2026 22:39:02] "GET / HTTP/1.1" 200 -
Nov 18 22:39:28 localhost.localdomain training-web[37510]: 127.0.0.1 - - [18/Nov/2026 22:39:28] "GET /healthz HTTP/1.1" 200 -
…
Nov 18 22:43:18 localhost.localdomain training-web[40334]: 192.168.122.29 - - [18/Nov/2026 22:43:18] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:43:18 localhost.localdomain training-web[40334]: 127.0.0.1 - - [18/Nov/2026 22:43:18] "GET /healthz HTTP/1.1" 200 -
```

These entries match the workload UID and the named user unit in the host journal. Timestamps let you correlate unit lifecycle and HTTP requests.
