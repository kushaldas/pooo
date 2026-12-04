# Containing a compromised web application

We will build a small container service, give it only what it needs, and check what an attacker could do after gaining code execution inside it. The host will be **Debian 13**. Podman runs containers, Quadlet describes how systemd manages them, and SELinux helps decide which host objects their processes may access.

**The objective is containment, not a promise of zero escapes.** Containers share the host kernel. A kernel or runtime vulnerability can cross these boundaries. If your requirement is to withstand an unknown kernel escape, use a separate VM boundary for each trust domain in addition to these controls.

## How to use the course

### Connect to your VM

Use your own fresh x86_64 Debian 13 VM. Chapter 2 installs Podman and activates SELinux before any containment exercise. Log in with the cloud image’s `debian` administrator account. The deployment recipes use SSH key authentication and unattended sudo. Get the VM's hostname or reachable IP address from your VM provider or its console. At the console, run `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub` and keep the fingerprint for the first connection.

**Workstation.** Set `DEBIANHOST` to your VM’s hostname or IP address. The recipes supply the SSH username `debian`. In the directory containing the course’s `justfile`, put the following line in your local `.envrc`, replacing the example hostname with your own.

```bash
export DEBIANHOST=vm.example.org
```

With the direnv shell hook enabled, review the file and run `direnv allow` from the course directory. Direnv then exports the variable whenever you enter that directory. If you use a shell without direnv, run the export in each workstation terminal you use for the labs.

Open the first SSH connection from that terminal.

```bash
ssh -o HostKeyAlgorithms=ssh-ed25519 -o ConnectTimeout=8 "debian@${DEBIANHOST:?Set DEBIANHOST first}"
```

Compare SSH's fingerprint with the one from the console before accepting it. Once logged in, run `id -un` and `cat /etc/os-release`. Expect `debian` and Debian 13. Complete [host preparation](02-host.md) before deployment or containment tests; a fresh Debian image may have SELinux disabled. For the automated deployment, check that `sudo -k -n id -u` prints `0`. Run `exit` to return to the workstation. You can now use `just ssh` from the course directory to reconnect to this VM.

### Choose how to set up the labs

First install the SUNET packages from the public APT repository and activate Debian SELinux as described in [chapter 2](02-host.md). Both paths below require enforcing mode.

- **Work through the chapters by hand.** Start as `debian`. Transfer the course files to the VM using the [manual transfer instructions](16-vm-handoff.md#transfer-the-sources-manually). In [chapter 3](03-rootless.md), run `sudo bash scripts/setup-barnbarn.sh` from `~/code` on the VM. That step creates the locked workload account and installs the operator commands.
- **Start with the running example.** From the workstation, run `just deploy`, then `just verify`. Deployment runs the same chapter 3 setup and starts the Python and Go services. To switch to the manual exercises afterward, run `just reset-lab` from the workstation as described in chapter 3.

**After setup**, use `sudo /usr/local/sbin/bb ps` on the VM to list containers in the `barnbarn` store. Use `sudo /usr/local/sbin/mgr is-active default.target` to check that account's systemd user manager. For exercises labelled **workload account**, `sudo /usr/local/sbin/barnbarn-run` opens a shell as `barnbarn`. All three helpers are installed by the setup script.

### Follow a lab

Read the question, predict the result, run the command in the indicated shell, and compare your evidence with the worked solution. Keep the same shell for steps that share variables. Output labelled **Example** illustrates the fields to inspect; addresses, IDs, versions and timestamps will vary on your VM. Only results explicitly recorded as Debian observations establish a measured Debian outcome.

| Label | Where to run it |
| --- | --- |
| **Workstation** | Where this course lives. Run just, SSH, book builds and browser tests here. |
| **Admin on VM** | The `debian` account with sudo on the remote machine |
| **barnbarn on VM** | The dedicated, non-sudo account running the application |
| **Container** | A command explicitly invoked through `podman exec` or `podman run` |

The VM run is recorded in [chapter 16](16-vm-handoff.md). Expected results are teaching targets. The evidence record identifies measured outcomes and outstanding checks.

[Chapter 21](21-tunnelbana.md) completes a browser login from a Flask relying party through Tunnelbana to a Django SAML identity provider. [Chapter 22](22-podman2-by-hand.md) deploys Caddy using the released SUNET podman2 scripts. [Chapter 23](23-podman2-updates.md) tests its policy, updates the image and rolls it back.

## What we will construct

The baseline is a Debian 13 Python static server on port 8080, published only on host IPv4 loopback. It runs as a non-root UID in a rootless container, reads a private SELinux-labelled content directory, has a read-only image filesystem, no Linux capabilities, the default seccomp filter, and bounded resources. Quadlet gives it repeatable startup and logs. Chapter 18 adds a Go service on host port 8081 with its own private content directory.

An SSH tunnel lets you use the service without opening a public port. Later exercises explore persistent writes, secrets, network separation, and optional stricter policy. These additions are separate exercises; they do not silently change the baseline.

<details>
<summary>What “application compromise” means in these labs</summary>

Assume an attacker can run arbitrary instructions as the application's existing UID, inspect its environment, read its files, and initiate any network connection its environment allows. We simulate this through short `podman exec` probes as the normal application user. The baseline uses these probes; chapter 20 additionally exercises the unchanged Verybad application through its intentionally unsafe HTTP handlers on private loopback. No escape exploit is used.

A compromised service can still read its own secrets, corrupt its writable data, send misleading responses, and consume its assigned resources. If it has a database credential, SELinux cannot make that credential harmless. If it is allowed to reach a host administration API, a filesystem label cannot protect that API from valid authenticated requests.

The account launching a rootless container is a separate trust boundary. Someone who controls that account's shell can change its containers, labels, and Quadlets. Rootless Podman is not a mechanism for preventing the account owner from managing their own containers. Keep administrative credentials and unrelated workloads out of that account.

</details>

## Host and container identity

The VM and the training images both use Debian, with independent filesystems
and package databases. The kernel and loaded SELinux policy belong to the VM.
[Chapter 1](01-threat-model.md#which-user-and-which-kernel) starts with host-only
identity checks. Chapter 2 installs the runtime and policy tools; chapter 4
compares the host and container after the first service starts.
