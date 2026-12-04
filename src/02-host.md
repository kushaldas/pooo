# 2. Prepare and inventory Debian 13

Can this host run a labelled rootless process with enforceable resource limits?
Establish that before installing application-specific policy. Use a disposable
Debian 13 amd64 VM, with console access and a stopped-VM snapshot. The validation
host uses 2 vCPUs, 4 GiB RAM and a 30 GiB disk. The administrator is `debian`;
chapter 3 creates the separate non-sudo `barnbarn` account.

## Install the runtime from SUNET's APT repository

**VM administrator.** Confirm the destination before changing it:

```bash
id -un
cat /etc/os-release
dpkg --print-architecture
sudo -k -n id -u
```

Expect `debian`, `ID=debian`, `VERSION_ID="13"`, `amd64`, and `0`.
The course uses the packages built by
[podman/debian](https://platform.sunet.se/podman/debian), with
Kushal Das <kushal@sunet.se> as packager. They are published in the
[podman organization's package registry](https://platform.sunet.se/podman/-/packages).
The repository's own Packages tab may be empty when packages are not linked to
it; APT uses the organization registry directly.

**VM administrator.** Install the HTTPS tools, download the repository's public
signing key, and register the Debian 13 suite. These commands do not require a
Forgejo account or the CI publishing secret.

```bash
sudo apt-get update
sudo apt-get install ca-certificates curl
sudo install -d -m 0755 /etc/apt/keyrings
sudo curl -fsSLo /etc/apt/keyrings/forgejo-podman.asc \
  https://platform.sunet.se/api/packages/podman/debian/repository.key
sudo chmod 0644 /etc/apt/keyrings/forgejo-podman.asc

echo 'deb [arch=amd64 signed-by=/etc/apt/keyrings/forgejo-podman.asc] https://platform.sunet.se/api/packages/podman/debian trixie main' | \
  sudo tee /etc/apt/sources.list.d/sunet-podman.list
sudo apt-get update
```

`Signed-By` restricts this source to the named key. Expect the update to fetch
signed `trixie` metadata from `platform.sunet.se` without signature errors.
If it fails, inspect the URL, key file and host clock; do not disable signature
checking. Debian's normal repositories remain enabled for system dependencies.

**VM administrator.** Inspect the candidate versions and simulate the install
before accepting the actual transaction:

```bash
apt-cache policy sunet-podman sunet-buildah sunet-skopeo sunet-containers-common
sudo apt-get --simulate install sunet-podman sunet-buildah sunet-skopeo
sudo apt-get install sunet-podman sunet-buildah sunet-skopeo
podman --version
```

The candidate entries should name the SUNET repository. Review any removals:
the `sunet-*` packages replace Debian's corresponding runtime packages and
cannot coexist with them. Use a fresh course VM; migration of an existing
Podman store needs its own validation and a stopped-VM/store snapshot.

Installing these three packages pulls in the complete nine-package runtime:
Podman, Buildah, Skopeo, common configuration, crun, conmon, Netavark, Aardvark
DNS and passt/pasta. Pasta supplies rootless network connectivity; Netavark and
Aardvark supply named networks and DNS. No tarball or local `install.sh` is
needed. SELinux activation and workload-account creation are separate steps.

**VM administrator.** Record the exact versions you installed. Published builds
can change; the historical course results describe their recorded versions.

```bash
dpkg-query -W -f='${Package}\t${Version}\n' \
  sunet-podman sunet-buildah sunet-skopeo sunet-containers-common \
  sunet-crun sunet-conmon sunet-netavark sunet-aardvark-dns sunet-passt \
  | tee ~/sunet-podman-installed.tsv
```

Expect nine rows. Keep this inventory with your lab evidence. Repository
publication means the CI build and clean installation passed; it does not
establish every SELinux or application acceptance result for that build.

<details>
<summary>Keep the runtime unchanged during the course, then update deliberately</summary>

To prevent ordinary APT upgrades from changing this lab's runtime midway through
an exercise, hold its nine packages after installation:

```bash
sudo apt-mark hold sunet-podman sunet-buildah sunet-skopeo sunet-containers-common \
  sunet-crun sunet-conmon sunet-netavark sunet-aardvark-dns sunet-passt
```

At a planned update, first take a stopped-VM/store snapshot. Remove those same
holds, refresh the indexes and preview the complete transaction:

```bash
sudo apt-mark unhold sunet-podman sunet-buildah sunet-skopeo sunet-containers-common \
  sunet-crun sunet-conmon sunet-netavark sunet-aardvark-dns sunet-passt
sudo apt-get update
sudo apt-get --simulate install sunet-podman sunet-buildah sunet-skopeo
```

Review the proposed versions, then run the installation command above and repeat
the inventory and runtime tests. Restore the holds while continuing the course.
A newer runtime may migrate its store; installing older package files alone is
not a recovery procedure.

</details>

## Activate Debian's default SELinux policy

Fresh Debian cloud images may start with SELinux disabled. Activation and
filesystem labelling precede every containment test. Keep the serial console
available during both reboots. See [Debian's setup procedure](https://wiki.debian.org/SELinux/Setup).

**VM administrator**. First [transfer the sources](16-vm-handoff.md#transfer-the-sources-manually) to `~/code`. Then run:

```bash
cd ~/code
sudo bash scripts/prepare-debian-host.sh prepare
sudo reboot
```

Reconnect as `debian`. Inspect these results before enabling enforcement:

```bash
/usr/bin/sestatus
sudo -k -n id -u
ip address
ip route
systemctl --user status --no-pager
sudo ausearch --input-logs -m AVC,USER_AVC -ts boot -i
```

Confirm the loaded policy is `default`, the filesystem relabel has completed,
and administration and networking work. Investigate relevant denials before
proceeding. Then enable enforcement persistently and reboot:

```bash
cd ~/code
sudo bash scripts/prepare-debian-host.sh enforce
sudo reboot
```

After reconnecting, `/usr/sbin/getenforce` must print `Enforcing` and
`/usr/bin/sestatus` must show the `default` policy. Repeat the administration
and network checks. Do not run denial exercises in permissive mode.

## Inventory the actual host

**VM administrator:**

```bash
uname -r
dpkg-query -W sunet-podman sunet-containers-common sunet-passt sunet-crun \
  sunet-conmon sunet-netavark sunet-aardvark-dns selinux-policy-default libsepol2 systemd
findmnt -no FSTYPE /sys/fs/cgroup
sudo systemctl is-active auditd
sudo ss -lntup
```

Expect `cgroup2` and active audit collection. Inspect listening addresses:
`127.0.0.1:8080` is local IPv4 ingress; `0.0.0.0:8080` is not. The course
needs no public application port and does not change the host firewall.
Keep the existing SSH access rules under the VM administrator's control.

Debian provides the base container module in `selinux-policy-default`.
The SUNET common package supplies the measured rootless runtime adaptation;
chapter 3 explicitly enrolls `barnbarn`. A separate `sunet-selinux` package
is future work. The custom application modules use Debian-specific policy
interfaces, with runtime evidence recorded in
[DEBIAN-RESULTS.md](../validation/DEBIAN-RESULTS.md).

The host has its own APT database, kernel and SELinux policy. Image build steps
use a separate filesystem and package database. [Chapter 4](04-first-container.md#compare-host-and-container-identities)
compares the two after starting the first container.

After chapter 3, capture `bash scripts/collect-host-info.sh > host-inventory.txt
2>&1` in the workload shell. Review hostnames and addresses before sharing it.
Record observed results separately from expected teaching outcomes.
