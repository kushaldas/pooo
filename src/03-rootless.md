# 3. Rootless users and UID mapping

**Goal:** keep the container engine out of the root account and distinguish host identities from container identities.

If you already ran `just deploy`, clear its workloads before starting the manual exercises. This frees the lab container names and published ports and removes the installed app Quadlets and cleanup timer/service. The workload account, packages, images, project files and website content stay available. You can run the reset again after a partial walkthrough.

**Workstation · project root**

```bash
just reset-lab
```

Then open the VM administrator shell with `just ssh`. On a fresh VM, skip the reset and begin with account setup below.

**VM administrator.** Can the workload keep its containers running after you log out, while its own login shell stays locked? From the administrator's course checkout on the dedicated training guest, run the same setup used by `just deploy`. For an empty checkout, follow the workstation transfer in [chapter 16](16-vm-handoff.md#transfer-the-sources-manually).

```bash
cd ~/code
sudo bash scripts/setup-barnbarn.sh
cd /
getent passwd barnbarn
sudo passwd -S barnbarn
id barnbarn
stat -c '%U %G %a' /home/barnbarn
sudo grep '^barnbarn:' /etc/subuid /etc/subgid
loginctl show-user barnbarn -p Linger -p RuntimePath
sudo /usr/local/sbin/bb info --format '{{.Host.Security.Rootless}} {{.Store.GraphRoot}}'
sudo /usr/local/sbin/mgr is-active default.target
```

Expect `/usr/sbin/nologin`, a locked password, only the primary group, a mode 700 home, two allocated ID ranges, and `Linger=yes`. The last two commands should show `true` with a store under the workload home and an active target. The numeric IDs in the examples are illustrative. Keep the host's allocated ranges when repeating the lab. They determine which on-disk IDs belong to the existing store.

### Open the workload shell

**VM administrator.** In operations, use `bb` for Podman and `mgr` for user units. For exercises that use pipes, shell variables or several utilities as the same UID, the course supplies an explicit shell through a third, course-only helper. The administrator authorizes it with sudo. Run `exit` to return to almalinux.

```bash
sudo /usr/local/sbin/barnbarn-run
```

**VM · barnbarn**

```bash
id
```

Example output · exit 0

```text
uid=1001(barnbarn) gid=1001(barnbarn) groups=1001(barnbarn) context=unconfined_u:unconfined_r:unconfined_t:s0-s0:c0.c1023
```

This shell belongs to barnbarn. Rootless Podman commands here use that account’s image and container storage.

### Connect the shell to the user manager

The course helper sets both variables when it starts the workload shell. To inspect how the user bus address is formed, run the following in that shell.

**VM · barnbarn**

```bash
export XDG_RUNTIME_DIR="/run/user/$(id -u)"
export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
systemctl --user status --no-pager
```

The first export selects the runtime directory for your current UID. The second points systemd clients at the user bus socket inside it.

Observed on the course VM after setting both variables (excerpt)

```text
● localhost.localdomain
    State: running
    Units: 116 loaded (incl. loaded aliases)
     Jobs: 0 queued
   Failed: 0 units
```

A status report means you reached the manager. If it reports `degraded`, the connection worked and you can inspect failed units with `systemctl --user --failed`.

<details>
<summary>Still getting a connection error after setting the variables?</summary>

Open a second terminal and run `just ssh` from the project directory. In that VM administrator shell, check the manager that owns the socket.

**VM · administrator**

```bash
loginctl show-user barnbarn -p Linger -p RuntimePath
systemctl is-active "user@$(id -u barnbarn).service"
```

Expect `Linger=yes`, a runtime path matching the directory you exported, and `active`. If linger is disabled, run the chapter’s `sudo loginctl enable-linger barnbarn` step. If the service is failed, inspect `sudo journalctl -b -u "user@$(id -u barnbarn).service"` for the startup error. Systemd manages the runtime directory and socket. Once the manager is active, retry the status command in the original `barnbarn` shell.

</details>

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

Start with `rootless: true` and `idMappings`. Together they explain whose host permissions the engine uses. Then find `selinuxEnabled: true`. Podman can apply SELinux labels on this host. Run `getenforce` in the same VM shell and expect `Enforcing` before continuing. Later, with the web service running, [chapter 5](05-selinux.md) checks its process domain and the label on its mounted files.

<details>
<summary>Read the complete podman info --debug output, line by line</summary>

**Example adapted from the 22 November 2026 replay** under the earlier workload account, with Podman 6.1.4 and AlmaLinux 10.3. The blocks below follow the original field order and illustrate the current account name. Text following `#` is a teaching note. For long lines the note appears immediately above the value. Indentation shows which settings belong together. Versions, usage figures, counts and paths may differ on your VM.

**Host and resource controls**

```text
host:  # The VM and the tools this Podman process can use.
  arch: amd64  # CPU architecture. Choose images with an amd64 build for this VM.
  buildahVersion: 1.45.2  # Version of the Buildah code Podman uses to build images.
  cdiSpecDirs:  # Directories searched for Container Device Interface specifications.
  - /etc/cdi  # Administrator-installed descriptions of devices that can be requested by name.
  - /var/run/cdi  # Runtime-generated device descriptions. A search path alone grants no device access.
  cgroupControllers:  # Resource controllers available to this rootless account.
  - cpu  # Controls how much CPU time a workload can consume.
  - memory  # Accounts for memory use and can enforce a memory limit.
  - pids  # Can cap the number of tasks, including threads.
  cgroupManager: systemd  # Podman asks systemd to manage its control groups.
  cgroupVersion: v2  # The unified cgroup v2 hierarchy is in use. Individual limits are set at launch.
  conmon:  # The monitor that tracks the container process and handles its output and exit.
    # Installed RPM, including its distribution release and architecture.
    package: conmon-2.2.1-4.el10.x86_64
    path: /usr/bin/conmon  # Host executable Podman invokes as the monitor.
    # Version reported by the executable. This build leaves its commit field empty.
    version: 'conmon version 2.2.1, commit: '
  cpuUtilization:  # Host CPU time split by activity. These percentages describe the VM as a whole.
    idlePercent: 94.21  # Share of CPU time spent idle.
    systemPercent: 1.71  # Share spent executing kernel code.
    userPercent: 4.08  # Share spent executing user-space code.
  cpus: 6  # Number of logical CPUs visible to the VM.
  databaseBackend: sqlite  # Podman records engine state in a SQLite database.
  distribution:  # Operating system in which Podman is running.
    # The VM runs AlmaLinux. A container can use a different distribution's files.
    distribution: almalinux
    version: "10.3"  # AlmaLinux release inside this VM.
  eventLogger: file  # Podman writes lifecycle events, such as starts and stops, to a file.
  freeLocks: 2044  # Unused internal Podman lock slots for managing objects concurrently.
  hostname: localhost.localdomain  # Host name of the VM where this engine runs.
```

**Which host identity does the container use?**

```text
  idMappings:  # How IDs in this rootless user namespace translate to IDs on the VM.
    gidmap:  # Group-ID mappings. Each list item describes one consecutive range.
    - container_id: 0  # First range begins at group 0 inside the namespace.
      host_id: 1001  # That group maps to barnbarn's group 1001 on the host.
      size: 1  # This first range covers exactly one group.
    - container_id: 1  # Second range begins at group 1 inside the namespace.
      host_id: 589824  # Its first host group comes from barnbarn's subordinate GID allocation.
      size: 65536  # There are 65,536 consecutive groups in this second range.
    uidmap:  # User-ID mappings. Read the next two ranges the same way.
    - container_id: 0  # The first inside UID is 0, called root inside the namespace.
      host_id: 1001  # Its host identity is UID 1001, the barnbarn account.
      size: 1  # Only UID 0 uses this first mapping.
    - container_id: 1  # The next inside range begins at UID 1.
      host_id: 589824  # Inside UID 1 corresponds to host UID 589824.
      size: 65536  # 65,536 UIDs map consecutively. The app's UID 10001 maps to 599824 here.
```

**Kernel, logs and networking**

```text
  # Running VM kernel. Every container in this VM relies on this kernel.
  kernel: 6.12.0-264.16.1.el10_3.x86_64
  linkmode: dynamic  # The Podman binary is dynamically linked and loads shared libraries.
  # Default destination for container stdout and stderr. The lab Quadlets select journald.
  logDriver: k8s-file
  # Bytes Linux estimates are available for new work, including reclaimable memory.
  memAvailable: 2741940224
  memFree: 638754816  # Bytes of RAM currently unused.
  memTotal: 3830345728  # Total usable VM memory in bytes. Set a workload's memory budget separately.
  networkBackend: netavark  # Netavark configures Podman networks.
  networkBackendInfo:  # Details of the selected network backend and its DNS helper.
    backend: netavark  # Name reported for the selected backend.
    # Name of the default Podman network. A container's actual network depends on its launch options.
    defaultNetwork: podman
    dns:  # Helper used for container name resolution on DNS-enabled Netavark networks.
      package: aardvark-dns-2.1.0-1.el10.x86_64  # RPM providing the DNS helper.
      path: /usr/libexec/podman/aardvark-dns  # Path to the DNS helper on the VM.
      version: aardvark-dns 2.1.0  # Version reported by that helper.
    package: netavark-2.1.0-1.el10.x86_64  # RPM providing the network backend itself.
    path: /usr/libexec/podman/netavark  # Path to the network configuration executable.
    version: netavark 2.1.0  # Version reported by the network backend.
```

**The runtime and its network helper**

```text
  ociRuntime:  # Program that starts a container process according to its OCI runtime configuration.
    name: crun  # Podman selected crun.
    # Installed crun RPM. The release identifies the distribution build.
    package: crun-1.30.1-2.el10_2.x86_64
    path: /usr/bin/crun  # Path to the runtime executable.
    version: |-  # The indented lines that follow are crun's own version banner.
      crun version 1.30.1  # Runtime release reported by crun.
      commit: 079ff6a7a16d029460af882f9ea44674e6a510b6  # Source revision used to build crun.
      rundir: /run/user/1001/crun  # Directory for crun's temporary runtime state under barnbarn's UID.
      spec: 1.0.0  # OCI runtime specification version reported by this build.
      # Compiled features include SELinux labels, Linux capabilities and syscall filters.
      +SYSTEMD +SELINUX +APPARMOR +CAP +SECCOMP +EBPF +CRIU +LIBKRUN +JSON_C
  os: linux  # Operating system family of the host.
  pasta:  # Helper for connecting a rootless network namespace to the host network.
    executable: /bin/pasta  # Path to the pasta executable.
    package: passt-0^20260728.gf8df3f1-1.el10.x86_64  # The passt RPM supplies pasta.
    version: |  # The following indented lines are pasta's own version and licence banner.
      pasta 0^20260728.gf8df3f1-1.el10.x86_64  # Build identifier reported by the helper.
      Copyright Red Hat  # Copyright notice emitted by the binary.
      GNU General Public License, version 2 or later  # Licence named in the banner.
        <https://www.gnu.org/licenses/old-licenses/gpl-2.0.html>  # Address of the licence text.
      # The banner summarizes redistribution rights here.
      This is free software: you are free to change and redistribute it.
      # The final banner line gives the warranty notice.
      There is NO WARRANTY, to the extent permitted by law.
```

**Who can control the engine, and which protections are available?**

```text
  remoteSocket:  # Local Unix socket through which clients can request Podman operations.
    exists: true  # Podman found the socket path during this check.
    # A client with access can control barnbarn's engine. Keep it outside the web container.
    path: /run/user/1001/podman/podman.sock
  rootlessNetworkCmd: pasta  # Default rootless networking helper selected by this installation.
  # Helper selected to forward published ports for rootless bridge networking.
  rootlessPortForwarder: rootlessport
  security:  # Engine security settings. Check a running process separately for its actual restrictions.
    # AppArmor is inactive in this example. This course uses SELinux for mandatory access control.
    apparmorEnabled: false
    # Default Linux privileges available for container launches. The lab drops the entire set.
    capabilities: CAP_CHOWN,CAP_DAC_OVERRIDE,CAP_FOWNER,CAP_FSETID,CAP_KILL,CAP_NET_BIND_SERVICE,CAP_SETFCAP,CAP_SETGID,CAP_SETPCAP,CAP_SETUID,CAP_SYS_CHROOT
    # The engine is running as an ordinary host user. The app's own UID is chosen at launch.
    rootless: true
    # System-call filtering is enabled for the engine's normal container configuration.
    seccompEnabled: true
    # Location of the default syscall filter profile.
    seccompProfilePath: /usr/share/containers/seccomp.json
    # Podman reports SELinux enabled. Check enforcement and the workload label separately.
    selinuxEnabled: true
  serviceIsRemote: false  # This command queried the local engine directly.
  swapFree: 4236242944  # Bytes of configured swap currently free.
  swapTotal: 4236242944  # Total configured swap space in bytes.
  uptime: 0h 22m 2.00s  # Time since the VM last booted.
  variant: ""  # Optional CPU variant string.
```

**Drivers and registries**

```text
plugins:  # Drivers and extensions this installation reports.
  authorization: null  # No authorization plugin is listed. Socket access still matters.
  log:  # Available ways to handle a container's standard output and error.
  - k8s-file  # Write records to a Kubernetes-format log file.
  - none  # Discard the container's log output.
  - passthrough  # Pass output directly to the process that launched the container.
  - journald  # Send records to the systemd journal. This is the lab Quadlets' choice.
  # Network drivers known to the engine. Rootless use depends on access to the parent interface.
  network:
  - bridge  # Connect endpoints through a software bridge.
  - macvlan  # Attach virtual interfaces with distinct MAC addresses to a parent interface.
  - ipvlan  # Attach interfaces that share the parent MAC address and use IP addresses for delivery.
  volume:  # Drivers available for named volumes.
  - local  # Podman can manage volumes on the local host.
registries:  # Image registry configuration used by this engine.
  search:  # Search order for unqualified image names when no short-name alias resolves them.
  - registry.access.redhat.com  # First search entry, a Red Hat registry.
  - registry.redhat.io  # Second search entry, Red Hat's authenticated registry.
  - docker.io  # Third search entry, Docker Hub. The lab names docker.io/library/debian explicitly.
```

**Where do containers, images and volumes live?**

```text
store:  # Storage belonging to the engine queried as barnbarn.
  containerStore:  # Container counts in this account's store at the time of the command.
    number: 6  # Total container records. An image can exist even when this count is zero.
    paused: 0  # Containers whose processes are currently paused.
    running: 6  # Containers currently running in this store.
    stopped: 0  # Containers retained after stopping.
  graphDriverName: overlay  # Overlay storage combines image layers with a writable container layer.
  graphOptions:  # Mount settings for that storage driver.
    overlay.mountopt: nodev  # Device nodes on this mount cannot be used to access devices.
  # Persistent image and container storage under barnbarn's home directory.
  graphRoot: /home/barnbarn/.local/share/containers/storage
  graphRootAllocated: 18970836992  # Total capacity in bytes of the filesystem containing graphRoot.
  graphRootUsed: 2282545152  # Bytes used on that filesystem, including files outside Podman's store.
  graphStatus:  # Features reported by the overlay storage driver.
    Backing Filesystem: xfs  # XFS provides the underlying filesystem for the layers.
    # The driver can use its native method of finding changes between layers.
    Native Overlay Diff: "true"
    # Directory entries report their file type, a feature overlay storage relies on.
    Supports d_type: "true"
    # This driver reports no support for shifting layer ownership through ID mapping.
    Supports shifting: "false"
    # The driver supports volatile overlay mounts with weaker crash durability.
    Supports volatile: "true"
    # Metadata-only copy-up is inactive. Changing metadata can require copying file data.
    Using metacopy: "false"
  imageCopyTmpDir: /var/tmp  # Temporary workspace for copying images.
  imageStore:  # Inventory of locally stored images.
    number: 32  # Number of images present for barnbarn, including images with no running container.
  runRoot: /run/user/1001/containers  # Location of temporary container storage state for this UID.
  # Persistent storage mode is in use, so container metadata can survive a reboot.
  transientStore: false
  # Default location for local named volumes. The lab's site directory is a bind mount.
  volumePath: /home/barnbarn/.local/share/containers/storage/volumes
```

**Which Podman build produced this report?**

```text
version:  # Build details for the Podman executable that produced this report.
  APIVersion: 6.1.4  # Version of Podman's API reported by this build.
  # Distributor identified in the build metadata.
  BuildOrigin: AlmaLinux Packaging Team <packager@almalinux.org>
  Built: 1795046400  # Build timestamp expressed as seconds since the Unix epoch.
  BuiltTime: Thu Nov 19 01:00:00 2026  # The same build timestamp in readable form.
  GitCommit: 464c15fec06f0074c916f9eff87c4806869c2833  # Podman source revision recorded at build time.
  GoVersion: go1.27.3 (Red Hat 1.27.3-1.el10_3.alma.1)  # Go toolchain used to compile this binary.
  Os: linux  # Target operating system for the binary.
  OsArch: linux/amd64  # Target operating system and CPU architecture together.
  Version: 6.1.4  # Installed Podman version to use when comparing features and manuals.
```

**Check your interpretation.** This report shows 32 images and six containers. Could it tell you that the web process runs as UID 10001 in the `container_t` domain?

<details>
<summary>Worked solution: distinguish engine settings from process evidence</summary>

1. As **VM · barnbarn**, run `podman ps`. Identify the running container names. Their workload UID, domain and capabilities require a separate inspection.
2. Once you reach the running service in chapter 5, collect the missing evidence in the same account:

```bash
podman exec training-web id -u
podman exec training-web cat /proc/self/attr/current
podman exec training-web grep '^CapEff:' /proc/1/status
ls -Z "$HOME/container-lab/site/index.html"
```

3. Expect UID 10001. Compare the process type and its categories with the page’s file type and categories. Record the actual capability mask; chapter 7 explicitly drops all capabilities. The engine inventory alone cannot supply any of these process readings.

</details>

For the field groups and output formats, see the installed `man podman-info` and the [Podman command reference](https://docs.podman.io/en/latest/markdown/podman-info.1.html).

</details>

**VM · barnbarn**

```bash
podman unshare cat /proc/self/uid_map
```

Example output · exit 0

```text
0       1001          1
         1     589824      65536
```

Inside UID 0 maps to host UID 1001. Inside UIDs starting at 1 map to host IDs starting at 589824. Apply the offset: container UID 10001 is host UID 599824 in this example.

**VM · barnbarn**

```bash
podman unshare cat /proc/self/gid_map
```

Example output · exit 0

```text
0       1001          1
         1     589824      65536
```

Read the same columns for groups. Container GID 0 maps to host GID 1001, and container GID 10001 maps to host GID 599824. File group ownership uses this second mapping.

**VM · barnbarn**

```bash
mkdir -p "$HOME/container-lab/site"
```

Example · no terminal output · exit 0

The directory now exists for the next step. mkdir -p also succeeds when an earlier run already created it.

**VM · barnbarn**

```bash
chmod 755 "$HOME/container-lab/site"
```

Example · no terminal output · exit 0

Mode 0755 lets other identities traverse and read this directory while reserving changes to its owner.

**VM · barnbarn**

```bash
printf 'Hello from a contained training service\n' > "$HOME/container-lab/site/index.html"
```

Example · no terminal output · exit 0

The shell wrote these bytes into the named host file. Later requests or canary reads give you a direct comparison with that content.

**VM · barnbarn**

```bash
printf 'ok\n' > "$HOME/container-lab/site/healthz"
```

Example · no terminal output · exit 0

The shell wrote these bytes into the named host file. Later requests or canary reads give you a direct comparison with that content.

**VM · barnbarn**

```bash
chmod 644 "$HOME/container-lab/site/"{index.html,healthz}
```

Example · no terminal output · exit 0

Mode 0644 allows ordinary file reads while reserving writes to the owner. SELinux and mount flags still apply.

Expected: rootless is true; SELinux is enabled; cgroups are v2. The account has no administrative group membership. The user manager is reachable. Linger means its services can continue after logout and start at boot.

**Checkpoint:** identify which host UID corresponds to container UID 0 and why container UID 10001 is a different identity in the default mapping.

<details>
<summary>Worked solution: translate container root and the payload UID</summary>

1. In the **VM · barnbarn** shell print your host UID, then the namespace map.

```bash
id -u
podman unshare cat /proc/self/uid_map
```

2. Read each row as inside start, host start, count. In this example the first row covered exactly one UID and mapped inside 0 to host 1001 (barnbarn).
3. UID 10001 falls in the second row. Subtract its inside start (1) and add its host start (589824). The answer for this range is 599824. Substitute your own range if the allocation differs.

</details>

<details>
<summary>Three distinct meanings of “user”</summary>

The host service owner is `barnbarn`. With the usual rootless mapping, container UID 0 maps to the host account, while additional container IDs map to subordinate host IDs. The application will run as container UID/GID 10001. Inspect the actual mappings instead of assuming the numeric host ID.

`User=10001` in Quadlet's **[Container]** section sets the application user inside the container. `User=` in **[Service]** is a systemd service identity setting and is not how you turn a system Quadlet into a rootless service. Use the rootless search path and the user manager.

`--userns=keep-id` and `--userns=auto` are useful alternative mappings, but they have different ownership and allocation behavior. Keep the default mapping for this course. Changing mappings mid-course can make existing data inaccessible. For an extension, create a separate disposable directory and compare `id`, `uid_map`, and host ownership under `keep-id`; never switch production data blindly.

Separate accounts are stronger administrative separation than multiple containers owned by one account. MCS labels are valuable inside an account's workloads, but an owner who can invoke Podman is authorized to choose mounts and labels. Do not treat mutually hostile operators as isolated merely because their containers have different MCS categories.

</details>

<details>
<summary>Translate one UID by hand</summary>

Read each uid_map row as inside-start, outside-start, length. If the second row is 1 589824 65536, UID 10001 maps to 589824 + (10001 − 1) = 599824 on the host. Use your own row values. This explains why a host directory owned by barnbarn can still reject writes from the payload.

</details>
