# 2. Prepare and inventory AlmaLinux 10

**Goal:** establish a supported baseline before changing container settings.

Use a disposable AlmaLinux 10 VM with console access and a snapshot. A starting lab allocation is 2 vCPUs, 4 GiB RAM, and 30 GiB disk; this is an estimate, not a measured requirement. Select the installation image matching your CPU architecture and virtualization platform. The remote x86_64 VM has six vCPUs, 3.6 GiB usable RAM and a 37 GiB root filesystem.

**Admin on VM**, after installation:

**VM · administrator**

```bash
cat /etc/os-release
```

Example output (excerpt) · exit 0

```text
NAME="AlmaLinux"
VERSION="10.3 (Mauve Lion)"
RELEASE_TYPE=stable
ID="almalinux"
ID_LIKE="rhel centos fedora"
…
REDHAT_SUPPORT_PRODUCT_VERSION="10.3"
SUPPORT_END=2035-06-01
```

The release file identifies the guest OS. Debian appears later inside the application images; this result describes the VM.

**VM · administrator**

```bash
uname -r
```

Example output · exit 0

```text
6.12.0-264.16.1.el10_3.x86_64
```

This is the running kernel release. Compare it with installed kernel RPMs before reasoning about a kernel warning.

**VM · administrator**

```bash
uname -m
```

Example output · exit 0

```text
x86_64
```

x86_64 identifies the guest CPU architecture. The Go installer selects the Linux amd64 build for it.

**VM · administrator**

```bash
sudo dnf check-upgrade --refresh
```

Exit 100 means DNF found available updates. Exit 0 means the package set is current. Compare `uname -r` with `rpm -q kernel-core` independently to identify a pending kernel restart. Schedule updates separately from the running lab.

**VM · administrator**

```bash
sudo dnf install podman container-selinux policycoreutils-python-utils \
  setools-console audit firewalld curl python3
```

Example output (excerpt) · exit 0

```text
Package podman-7:6.1.4-1.el10_3.alma.1.x86_64 is already installed.
Package setools-console-4.7.1-1.1.el10_3.x86_64 is already installed.
Nothing to do.
Complete!
```

The transaction reports whether the lab packages were already installed or needed changes. Read its final transaction result.

Review available updates during a maintenance window. Reboot after kernel or core system updates and reconnect. Use the distribution packages first; do not add a third-party Podman repository just to make a newer example work.

**VM · administrator**

```bash
getenforce
```

Example output · exit 0

```text
Enforcing
```

Enforcing means the kernel applies SELinux policy to access attempts. This is the starting condition for the denial exercises.

**VM · administrator**

```bash
sestatus
```

Example output (excerpt) · exit 0

```text
SELinux status:                 enabled
SELinuxfs mount:                /sys/fs/selinux
SELinux root directory:         /etc/selinux
Loaded policy name:             targeted
Current mode:                   enforcing
…
Memory protection checking:     actual (secure)
Max kernel policy version:      33
```

Compare the loaded policy with the current and configured modes. Here the targeted policy is active and both modes say enforcing.

**VM · administrator**

```bash
rpm -q podman container-selinux selinux-policy-targeted systemd crun conmon
```

Example output · exit 0

```text
podman-6.1.4-1.el10_3.alma.1.x86_64
container-selinux-2.250.0-1.el10.noarch
selinux-policy-targeted-42.1.27-2.el10_3.2.noarch
systemd-257-33.el10.alma.2.x86_64
crun-1.30.1-2.el10_2.x86_64
conmon-2.2.1-4.el10.x86_64
```

Each line identifies an installed RPM build. Multiple kernel-core lines can coexist; uname identifies the one in use.

**VM · administrator**

```bash
findmnt -no FSTYPE /sys/fs/cgroup
```

Example output · exit 0

```text
cgroup2
```

cgroup2 means the unified cgroup hierarchy is mounted here. The resource lab reads controller values from that hierarchy.

**VM · administrator**

```bash
sudo systemctl is-active firewalld
```

Example output · exit 0

```text
active
```

Active means firewalld is currently running. The zone query below identifies where its rules apply.

**VM · administrator**

```bash
sudo systemctl status auditd --no-pager
```

Example output (excerpt) · exit 0

```text
● auditd.service - Security Audit Logging Service
     Loaded: loaded (/usr/lib/systemd/system/auditd.service; enabled; preset: enabled)
     Active: active (running) since Wed 2026-11-18 22:04:50 UTC; 38min ago
 Invocation: 0920d843892946df8f4406746f1a32a8
       Docs: man:auditd(8)
…
Nov 18 22:05:35 localhost.localdomain auditd[3656]: Terminating plugins
Nov 18 22:05:35 localhost.localdomain sedispatch[6189]: sedispatch is exiting on stdin EOF
```

Read Active and the main process line for auditd. This checks the service that collects the audit records queried in the primer.

**VM · administrator**

```bash
sudo firewall-cmd --get-active-zones
```

Example output · exit 0

```text
public (default)
  interfaces: enp0s1 enp0s2
```

Interfaces appear beneath their active zone. Use the observed interface-to-zone mapping when reviewing ingress.

**VM · administrator**

```bash
sudo ss -lntup
```

Example output (excerpt) · exit 0

```text
Netid State  Recv-Q Send-Q Local Address:Port Peer Address:PortProcess
tcp   LISTEN 0      128        127.0.0.1:8080      0.0.0.0:*    users:(("pasta",pid=37486,fd=153))
tcp   LISTEN 0      128          0.0.0.0:22        0.0.0.0:*    users:(("sshd",pid=21935,fd=7))
tcp   LISTEN 0      128             [::]:22           [::]:*    users:(("sshd",pid=21935,fd=8))
```

Read the local address and port together. A loopback bind restricts local ingress; a wildcard address listens across interfaces of that address family.

Expected: SELinux **Enforcing**, targeted policy, cgroup filesystem **cgroup2**, and the required packages installed. If auditd is inactive, use the distribution's audit service procedure before the MCS lab. Do not disable SELinux to get past a failure. If the machine is permissive or disabled, correct its boot/configuration and relabel requirements before proceeding.

Preserve SSH access while adjusting a firewall. Confirm the actual active zone and existing SSH rule from the console; do not assume an interface belongs to `public`. The baseline web port needs no firewall opening.

## Record the host

Run the supplied read-only inventory script as the workload user once chapter 3 is complete:

**VM · barnbarn**

```bash
bash scripts/collect-host-info.sh > host-inventory.txt 2>&1
```

Example · no terminal output · exit 0

Standard output and errors went to host-inventory.txt. Review this local inventory before sharing it.

The file can contain hostnames and addresses; review it before sharing. Never include registry credentials or secret values. Add the relevant facts to `validation/VM-RESULTS.md`.

**Checkpoint:** do not advance until SELinux is enforcing and the rootless engine reports SELinux support and cgroup v2.

<details>
<summary>Worked solution: check the three prerequisites</summary>

1. In the **VM administrator** shell run `getenforce`. Expect `Enforcing`.
2. In a **VM workload-account shell**, run the following. If you are preparing a fresh VM and the account does not exist yet, complete the account and shell setup at the start of [chapter 3](03-rootless.md), then return here.

```bash
id -un
podman info --debug | grep -E '^[[:space:]]+(rootless|selinuxEnabled|cgroupVersion):'
```

3. Expect `barnbarn`, and the fields `rootless: true`, `selinuxEnabled: true` and `cgroupVersion: v2`. Record the actual values. A successful query under the administrator’s account describes a different engine.

</details>

<details>
<summary>Why version and filesystem details matter</summary>

“AlmaLinux 10” is a release family, not a fixed Podman version. Errata and minor releases change packages. Quadlet is shipped with Podman; copying a key from the upstream latest manual may fail on the installed generator. Record RPM versions and consult `man podman-systemd.unit` and `man podman-run` locally.

The storage filesystem must support the labels and features required by container storage. For this lab, keep the workload home and container storage on a normal local SELinux-capable filesystem such as the installer's XFS or ext4. Network home directories introduce user-namespace, ownership, and label complications; do not work around them by disabling labels.

Take snapshots at meaningful checkpoints: fresh updated OS, working rootless CLI service, and validated Quadlet. Snapshots help recover the lab; they are not substitutes for application-consistent production backups.

</details>

Reference: [AlmaLinux release notes](https://wiki.almalinux.org/release-notes/10.0.html). Use the release notes for the actual minor release when the VM is built.

<details>
<summary>Identify the two operating systems</summary>

1. On the **VM as administrator**, run `cat /etc/os-release` and `uname -r`.
2. Once the chapter 5 container runs, use the **VM · barnbarn** shell:

```bash
podman exec training-web cat /etc/os-release
podman exec training-web uname -r
```

3. Compare `ID` in the two release files and compare the two kernel releases on the same boot. Expect AlmaLinux on the VM, Debian in the container, and the same VM kernel release.


Read /etc/os-release during VM inventory, then read the same path inside the Python container in chapter 5. The host supplies the kernel and SELinux policy. Debian supplies the process libraries and filesystem. Use DNF for VM packages and apt during the image build.

</details>
