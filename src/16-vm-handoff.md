# 16. Remote machine handoff and troubleshooting

Connect to your x86_64 AlmaLinux 10 VM as `almalinux`. The administrator owns the course copy in `/home/almalinux/code`. The workload account owns a separate copy in `/home/barnbarn/code`, the container store and the user services.

## Connect from your workstation

At the VM console, read the public host-key fingerprint with `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`. On the workstation, enter the course directory with `ALMAHOST` exported as in the [first connection instructions](introduction.md#connect-to-your-vm). On first connection compare the ED25519 fingerprint with the console value before accepting it.

```bash
ssh -o HostKeyAlgorithms=ssh-ed25519 -o ConnectTimeout=8 "almalinux@${ALMAHOST:?Set ALMAHOST first}"
```

**VM administrator**. Confirm which machine you reached.

```bash
id -un
sudo -k -n id -u
cat /etc/almalinux-release
uname -m
getenforce
```

Expect `almalinux`, `0`, AlmaLinux 10, `x86_64` and `Enforcing`. Exit back to the workstation. From the course root, run:

```bash
just deploy
just verify
just network
```

An earlier edition used a separate account named `labweb`. On a reused guest, check `sudo ss -ltnp` before deployment. Existing listeners on 8080 or 8081 will conflict with the baseline, as will ports 18443–18445 for chapter 21. Start on a clean guest or schedule retiring the previous exercise with its owner. Creating `barnbarn` gives it a separate store and subordinate ID ranges.

Deployment creates the workload account and its user manager, installs the course files for both accounts, builds the Python and Go images and starts their Quadlets. Verification checks the HTTP content, health and cleanup job. The network recipe probes IPv4 and IPv6 separately. Chapter 21 has separate deployment and browser checks.

### Transfer the sources manually

For a manual walkthrough, use the workstation terminal where `ALMAHOST` is exported. Run the following from the course root. The archive travels over the verified SSH connection and contains only course inputs.

```bash
set -o pipefail
tar --exclude='._*' --exclude='__pycache__' --exclude='.venv' --exclude='.pytest_cache' -czf - \
    README.md justfile book.toml src examples scripts theme validation |
  ssh -o StrictHostKeyChecking=yes -o ConnectTimeout=8 "almalinux@${ALMAHOST:?Set ALMAHOST first}" \
    'mkdir -p ~/code && tar xzf - -C ~/code'
```

**VM administrator**. After creating the account in [chapter 3](03-rootless.md), copy these inputs to its working directory.

```bash
cd ~/code
sudo /usr/local/sbin/barnbarn-run mkdir -p code
set -o pipefail
tar cf - README.md book.toml src examples scripts theme validation |
  sudo /usr/local/sbin/barnbarn-run tar xf - -C code
sudo /usr/local/sbin/barnbarn-run
cd ~/code
id -un
podman info --format '{{.Host.Security.Rootless}}'
```

Expect `barnbarn` and `true`. Rootless Podman and `systemctl --user` commands throughout the course run in this shell.

## Troubleshooting

| Symptom | Next check |
| --- | --- |
| Host key changed | Compare the new fingerprint at the VM console before updating the entry for this address. |
| SSH permission denied | Check the login, workstation SSH agent and authorized public key for almalinux. An alternate identity can be selected with `LAB_KEY`. |
| Missing user bus | As almalinux run `loginctl show-user barnbarn -p Linger -p RuntimePath`. Use the administrator’s `mgr` command to check the user manager. |
| Unit missing | As barnbarn run the installed Quadlet generator with `--user --dryrun` and use `systemctl --user show UNIT -p SourcePath` to identify the loaded source. |
| Image missing | Run `id -un` and `podman images` in the workload shell. |
| Permission denied | Compare mount flags, mapped UID, process and file contexts and the matching AVC. |
| cgroup2 console warning | As almalinux run `sudo journalctl -k -b -g 'Same superblock.*cgroup2'`. Compare timestamps with container starts and inspect the effective cgroup limits. |

## Runtime evidence

{{#include ../validation/VM-RESULTS.md}}

The source archive retains the historical command ledger in `validation/COMMANDS.md`.
