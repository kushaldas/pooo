# 3. Rootless users and UID mapping

Which host identity owns a file written by UID 10001 in the container?
Rootless Podman and a non-root payload are separate controls. The engine runs
as `barnbarn`; the payload runs as UID/GID 10001 inside its user namespace.

## Create the locked workload account

Complete chapter 2 and transfer the course to `~/code` as described in
[chapter 16](16-vm-handoff.md#transfer-the-sources-manually). Run the setup
from the administrator's reviewed copy, never from workload-writable code.

**VM administrator (`debian`):**

```bash
cd ~/code
sudo bash scripts/setup-barnbarn.sh
id barnbarn
sudo passwd -S barnbarn
getent passwd barnbarn
grep '^barnbarn:' /etc/subuid /etc/subgid
loginctl show-user barnbarn -p Linger -p RuntimePath
sudo /usr/local/sbin/mgr is-active default.target
```

Expect a locked password, `/usr/sbin/nologin`, only the barnbarn primary group,
non-overlapping subordinate ID ranges and `Linger=yes`. The helper preserves
existing maps and refuses to repurpose an unrelated account. It installs
root-owned `bb`, `mgr` and `barnbarn-run`, starts the user manager and explicitly
runs `/usr/libexec/sunet-podman/configure-runtime` for Debian. That packaged
helper installs the measured runtime policy and boot-time runtime labels.
Do not add this account to sudo, docker or administrative groups.

If `just deploy` already created the two training services, use `just reset-lab`
on the workstation before following their manual creation. It removes only
the training units and containers, retaining images and content.

### Open the workload shell

**VM administrator:**

```bash
sudo /usr/local/sbin/barnbarn-run
```

**Workload account:**

```bash
id -un
printf '%s\n' "$XDG_RUNTIME_DIR" "$DBUS_SESSION_BUS_ADDRESS"
test -S "$XDG_RUNTIME_DIR/bus"
systemctl --user is-active default.target
podman info --format 'rootless={{.Host.Security.Rootless}} selinux={{.Host.Security.SELinuxEnabled}} cgroup={{.Host.CgroupsVersion}}'
```

Expect `barnbarn`, its `/run/user/UID` directory and Unix bus address, an active
user target, `rootless=true`, `selinux=true` and `cgroup=v2`. The wrapper sets
both session variables and enters the workload home. Debian's `mgr` uses this
same user bus. Linger keeps the manager running after SSH logout.

A missing socket is a user-manager problem; inspect
`sudo journalctl -u user@$(id -u barnbarn).service` from the administrator
shell. A successful Podman query as `debian` describes a different store.

## Predict the UID mapping

**Workload account:**

```bash
podman unshare cat /proc/self/uid_map
podman unshare cat /proc/self/gid_map
```

Each row contains `container-start host-start length`. On the validation VM,
container UID 0 maps to host UID 1001 and the range starting at container UID 1
maps to host UID 165536 for 65536 IDs. Your allocated values may differ.

<details>
<summary>Worked solution: calculate the host owner of UID 10001</summary>

Use the row containing 10001. The formula is
`host-start + 10001 - container-start`. With the observed range it gives
`165536 + 10001 - 1 = 175536`. Container UID 10001 does not equal the account's
host UID 1001. Compute this from the live map instead of hard-coding it:

```bash
podman unshare cat /proc/self/uid_map |
  awk '$1 <= 10001 && 10001 < $1+$3 {print $2+10001-$1}'
```

Later, compare that number with `stat -c '%u:%g'` on a disposable container
output. DAC ownership must permit an operation before you can isolate an
SELinux denial. A private `:Z` label does not fix a wrong Unix owner.

</details>

For data deliberately owned by the payload, perform a narrowly scoped chown
inside the rootless user namespace:

```bash
mkdir -p ~/container-lab/ownership-probe
podman unshare chown 10001:10001 ~/container-lab/ownership-probe
stat -c '%u:%g %n' ~/container-lab/ownership-probe
podman unshare chown 0:0 ~/container-lab/ownership-probe
rmdir ~/container-lab/ownership-probe
```

The course uses the default mapping throughout. Candidate 5 has an unresolved
`keep-id` start failure when crun writes `memory.max`; do not remove resource
limits to work around it. Changing mappings on an existing store also changes
how ownership is interpreted. Use disposable data for any alternate-map test.

## Keep the operator and payload boundaries visible

`sudo bb ...` selects barnbarn's rootless store; `sudo mgr ...` selects its
user systemd manager. Neither invokes rootful Podman. The locked login reduces
routine access, but someone who gains control of barnbarn can manage that
account's containers. Root-owned Quadlets and the later podman2 verification
helpers protect the administrator's intended launch definitions; they do not
turn a compromised workload account into a trusted administrator.

Run `exit` to leave the workload shell and return to `debian`.
