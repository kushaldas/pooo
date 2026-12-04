# 22. From a locked account to a confined Caddy service

Can an administrator install Caddy's executable and policy while the server runs entirely in `barnbarn`'s Podman store? By the end of the lab you should be able to point to the owner of the image, the source of the generated service, and the rule that permits its first executable.

Use a dedicated Debian 13 x86_64 VM with SELinux enforcing, sudo as `debian`, working DNS and access to the Debian repositories and Docker Hub. Transfer the sources to `~/code` as described in [chapter 16](16-vm-handoff.md#transfer-the-sources-manually). This lab owns its guest's **entire podman2 catalog**. A Cosmos-managed host already has an owner for that file. Use a separate guest for the exercise. Choose a guest with loopback port 18082 and the category pair `c820,c821` available for this service.

## Start with the account

**VM administrator.** From a fresh `just ssh` session, set up the account from chapter 3. Use a traversable working directory when invoking the Podman wrapper.

```bash
cd ~/code
sudo bash scripts/setup-barnbarn.sh
cd /
getent passwd barnbarn
sudo passwd -S barnbarn
id barnbarn
loginctl show-user barnbarn -p Linger -p RuntimePath
sudo /usr/local/sbin/bb info --format '{{.Host.Security.Rootless}} {{.Store.GraphRoot}}'
sudo /usr/local/sbin/mgr is-active default.target
```

Expect a locked password, the `nologin` shell, one group, a rootless store under `/home/barnbarn`, and an active user manager. Podman is daemonless. The persistent process that schedules the services is the systemd user manager for this UID. Linger lets it start at boot without a login. A container's payload UID is a separate choice. The Debian Caddy Quadlet runs payload UID/GID 10001, mapped through barnbarn's subordinate IDs. Writable datasets must use that mapped ownership.

<details>
<summary>How does a root operator select the right store and manager?</summary>

These are the two Puppet templates rendered with their default account. Trace which process receives your arguments.

```sh
{{#include ../examples/operations/bb}}
```

```sh
{{#include ../examples/operations/mgr}}
```

Compare `sudo /usr/local/sbin/bb ps` with `sudo /usr/local/sbin/mgr list-units --type=service`. The first lists containers in one store. The second reaches the manager even while it has a stopped or failed application to diagnose. For multi-command exercises the course also installs `barnbarn-run`, which starts an explicit command with that UID, home and user bus.

</details>

## Read the inputs before running them

The example derives from puppet-sunet tag `podman-2026-11-28-v02`, commit `560d0641d3b961851c9680a1cf88b724c7149b62`. The converger adds Debian policy-input labels, and the catalog selects the measured Debian Caddy variant. The first two columns below explain what to look for in the release. The third gives the administrator's equivalent operation. [Tagged puppet-sunet sources](https://github.com/SUNET/puppet-sunet/tree/560d0641d3b961851c9680a1cf88b724c7149b62)

| Puppet source | What it supplies | What you do on the VM |
| --- | --- | --- |
| `manifests/podman2.pp` | Account, subordinate ID prerequisites, linger, wrappers and packages | Run chapter 3 setup and inspect the account |
| `manifests/podman2/container.pp` | One JSON record per declared container | Render the profile, CIL, network fragment, bindings and categories into one catalog line |
| `manifests/podman2/lockdown.pp` | Root-owned catalog, privileged helpers, boot unit and check/apply ordering | Install the files and invoke the same helpers |
| `files/podman2/image.py` | Resolve and inspect a candidate, read files in the rootless image mount namespace | Let the converger compare the candidate with the reviewed profile |
| `files/podman2/converge.py` | Qualify the image, install policy, prepare labelled mounts, generate and activate the Quadlet | Apply the catalog under the host lock |
| `files/podman2/guard.py` and `boot.service` | Check serving policy at boot and verify the generated and live service at startup | Inspect the hooks and run the live check in chapter 23 |

**VM administrator.** Read the startup contract and find the canonical path Caddy executes. Identify the directories it needs to write.

```yaml
{{#include ../examples/podman2/caddy/debian-13/profile.yaml}}
```

Caddy starts at `/usr/bin/caddy`, reads the Caddyfile in `/etc/caddy`, and can write to its separate `/config` and `/data` bindings. The profile records startup metadata, including a digest of relevant OCI settings. The executable declaration records its path and type. On a compatible update the bytes at that path may change.

<details>
<summary>Read the Debian CIL alongside the inventory</summary>

```lisp
{{#include ../examples/podman2/caddy/debian-13/sunet_podman2_caddy.cil}}
```

Find the rule granting `entrypoint` on the executable type and the rule removing that permission for other types. Find the denial of `execute_no_trans`, which matters when an existing process tries to start another program. Compare the configuration directory's read permissions with the create and write permissions for data. The rules attach to process and object **types**. The catalog adds instance-specific MCS categories when it binds data.

</details>

The site supplies the following loopback listener and application configuration. The converger adds `Image`, `Pull=never`, the process label, read-only executable mount, private dataset mounts and lifecycle hooks.

```ini
{{#include ../examples/podman2/caddy/course-caddy.container}}
```

```caddyfile
{{#include ../examples/podman2/caddy/Caddyfile}}
```

## Assemble the host-side files

**VM administrator.** Use the trusted copy in debian's checkout. Before installing anything, check that port 18082 and the podman2 directories are unused.

```bash
cd ~/code/examples/podman2
ss -ltn 'sport = :18082'
ls -ld /etc/sunet-podman2 /var/lib/sunet-podman2 /usr/local/libexec/sunet-podman2
```

On a fresh guest expect a socket table header and missing directories. If this guest already has the course installation, inspect its catalog and continue at activation. After a previous retirement, restore the single course record using the command below. Use a fresh guest if it has another installation.

**VM administrator.** On a fresh guest, open a root shell in the trusted checkout. Run the next two blocks **in this shell**. The first block establishes the same package and ownership boundaries as the Puppet class. The path checks stop the shell if another installation already occupies these locations.

```bash
cd ~/code/examples/podman2
sudo /bin/bash
set -eu
umask 022
etc=/etc/sunet-podman2
bin=/usr/local/libexec/sunet-podman2
state=/var/lib/sunet-podman2
boot=/etc/systemd/system/sunet-podman2-boot.service
for path in "$etc" "$bin" "$state" "$boot"; do
  test ! -e "$path" && test ! -L "$path" || { echo "Path already in use: $path"; exit 1; }
done
apt-get install -y policycoreutils-python-utils python3-setools python3-yaml
install -d -m 0755 "$etc" "$bin" "$state"
install -m 0755 image.py converge.py guard.py "$bin/"
install -m 0644 boot.service "$boot"
install -m 0644 caddy/Caddyfile "$etc/Caddyfile"
```

**VM administrator, same root shell.** Generate the catalog. Each line is a complete JSON object. The temporary file is private to root and lives beside the destination, so a rename publishes the complete record. Inspect the record before enabling the boot check.

```bash
tmp=$(mktemp "$etc/.catalog.XXXXXXXX")
/usr/bin/python3 catalog.py > "$tmp"
/usr/bin/python3 -m json.tool "$tmp"
mv -T "$tmp" "$etc/catalog"
systemctl daemon-reload
systemctl enable sunet-podman2-boot.service
systemctl is-enabled sunet-podman2-boot.service
exit
```

Expect one record requesting `course-caddy` and an enabled boot check. The course archive includes the same installation steps in `examples/podman2/install-lab.sh` for repeat deployments on fresh guests.

<details>
<summary>Resume on the same guest after retiring the unit in chapter 23</summary>

**VM administrator.** Confirm that the course still owns these paths and that the catalog is empty. Re-render only the retired course entry.

```bash
cd ~/code/examples/podman2
tmp=$(mktemp)
/usr/bin/python3 catalog.py > "$tmp" &&
  sudo test ! -s /etc/sunet-podman2/catalog &&
  sudo install -m 0600 "$tmp" /etc/sunet-podman2/catalog.next &&
  sudo mv -T /etc/sunet-podman2/catalog.next /etc/sunet-podman2/catalog
rm -f "$tmp"
```

Continue with the apply command below to restore the running service using the reviewed catalog and existing labelled data.

</details>

<details>
<summary>Which parts of a Puppet declaration become the catalog record?</summary>

```python
{{#include ../examples/podman2/catalog.py}}
```

The record embeds the reviewed policy text. Each binding names an administrator-selected source directory below `/var/lib/sunet-podman2/data` and assigns its category level. The `conf` binding requests a root-owned copy of the site's Caddyfile. A second container would need its own record and distinct process category pair. The `after` field orders dependent units.

</details>

## Qualify and run the service

**VM administrator.** On a fresh guest, ask what the next apply would need to change. Read the diagnostic and then apply. A check can stage images and refresh verification state. A failed check can also indicate a registry or policy error, so inspect the message.

```bash
cd /
sudo sh -c 'umask 022; exec /usr/local/libexec/sunet-podman2/converge.py check'
sudo sh -c 'umask 022; exec /usr/local/libexec/sunet-podman2/converge.py apply'
sudo /usr/local/sbin/mgr show course-caddy -p SourcePath -p ActiveState
sudo /usr/local/sbin/bb inspect course-caddy --format '{{.Image}} {{.ProcessLabel}}'
curl --noproxy '*' -fsS http://127.0.0.1:18082/healthz
```

Expect a source under `/etc/containers/systemd/users/<uid>/`, an active service, the domain `sunet_podman2_caddy_t` at `s0:c820,c821`, and the body `ok`. The root process creates traversable release directories under umask 022. Private files such as the catalog have their own tighter modes. The account runs the published image with the resulting policy.

<details>
<summary>Predict whether a second check and apply will recreate a healthy container</summary>

**VM administrator.** In a fresh shell, record the container ID on both sides of the equivalent of the next configuration-management run.

```bash
cd /
before=$(sudo /usr/local/sbin/bb inspect -f '{{.Id}}' course-caddy)
sudo sh -c 'umask 022; exec /usr/local/libexec/sunet-podman2/converge.py check'
sudo sh -c 'umask 022; exec /usr/local/libexec/sunet-podman2/converge.py apply'
after=$(sudo /usr/local/sbin/bb inspect -f '{{.Id}}' course-caddy)
test "$before" = "$after" && echo 'same container'
```

With the same registry candidate, catalog and healthy service, expect the same ID. If qualification fails, inspect the named candidate or the missing dependency before proceeding. If systemd reports startup failure, use `sudo /usr/local/sbin/mgr status course-caddy --no-pager` and `sudo journalctl -b "_UID=$(id -u barnbarn)" _SYSTEMD_USER_UNIT=course-caddy.service`. A new boot registers the policy check ahead of this user's manager. Running the application once does not exercise a reboot.

</details>

Keep the service running for [chapter 23](23-podman2-updates.md). Its last exercise retires this single catalog entry.
