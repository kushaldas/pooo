# Debian 13 container containment training

An mdBook course for a Debian 13 amd64 host: rootless Podman, systemd Quadlet,
SELinux type enforcement and MCS, and containment after application compromise.
The administrator is `debian`; applications run through the locked non-sudo
`barnbarn` account with non-root payload UIDs.

On your workstation, set `DEBIANHOST` to the guest hostname or address. Recipes
connect as `debian@${DEBIANHOST}` with a verified host key. `LAB_KEY` optionally
selects a private key; `LAB_KNOWN_HOSTS` selects an already-verified host-key file. Start with [the introduction](src/introduction.md) and
[host preparation](src/02-host.md): install the SUNET packages from the
[public APT repository](https://platform.sunet.se/podman/debian), activate Debian's default SELinux policy, reboot and verify enforcement.
Package builds happen in Debian Docker containers; runtime validation uses one
Debian KVM VM. Packager: **Kushal Das <kushal@sunet.se>**.

For the manual walkthrough, follow the book in order: host identity, package
installation and SELinux activation, the host-only SELinux primer, workload
account creation, then the first container. Container inspection starts only
after that container is running. The two-service label comparison follows the
Go deployment in chapter 18.

For automated setup, run `just deploy` and `just verify` from this directory. Deployment creates
the workload account and builds the Python and Go images; Go compilation stays
inside a Debian image build stage. The services publish on VM loopback ports
8080 and 8081. `just network` tests the named network, DNS and IPv4/IPv6 paths.
`just reset-lab` removes only the training workloads and units for a manual
walkthrough. `just --list` lists the remaining operations.

The full course now targets Debian, including tested Verybad, identity and
Caddy exercises. Consult
[the Debian evidence](validation/DEBIAN-RESULTS.md) for passes and open failures.
Published package builds are candidates for runtime testing. Historical AlmaLinux results remain
in [VM-RESULTS.md](validation/VM-RESULTS.md) and
[COMMANDS.md](validation/COMMANDS.md), and original CIL files remain alongside
explicit `debian-13` variants. Those historical passes are not Debian results.

Chapter 20 includes the unchanged Verybad application and paired positive and
negative HTTP controls. Chapters 21–23 cover identity federation and SUNET
podman2 Caddy policy/update workflows. Their runtime status is recorded
separately; a successful book build does not execute these labs.

To check and render the book, use mdBook 0.5.4:

```sh
python3 scripts/check_book.py
mdbook build
mdbook serve --hostname 127.0.0.1 --port 3000
```

Open http://127.0.0.1:3000, or `book/index.html` for a static build. Source edits
belong under `src/` and `examples/`. Keep local SSH keys, `.envrc`, inventories,
credentials and build caches out of source archives.

Use this checkout for the current course sources and render it into `book/`.
Install the runtime through the SUNET APT repository as described in chapter 2,
then complete the SELinux and workload-account setup. Earlier archives are
historical snapshots and may still describe the package-bundle installation.
