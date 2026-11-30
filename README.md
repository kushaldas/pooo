# AlmaLinux 10 container containment training

Use your own x86_64 AlmaLinux 10 VM. On the workstation, export `ALMAHOST` with
your VM’s hostname or IP address. If you use direnv, set it in the course
directory’s local `.envrc`. Connect as `almalinux` for administration. Chapter
3 installs `bb` and `mgr` for operating the locked `barnbarn` workload account.
Follow the [first connection and setup
instructions](src/introduction.md#connect-to-your-vm).

[Chapter 22](src/22-podman2-by-hand.md) runs the released SUNET podman2 scripts
by hand on AlmaLinux. [Chapter 23](src/23-podman2-updates.md) tests the
resulting policy and follows a same-tag update and rollback through the running
container.

A chapter-by-chapter mdBook for learning rootless Podman, systemd Quadlet,
SELinux type enforcement and MCS, and host defense after application
compromise.

The lab runs two Debian 13 images on the AlmaLinux 10 VM. Python serves static
content on VM loopback port 8080. Go serves a separate page on 8081. Both run
in barnbarn’s rootless Podman store.

From the workstation project root, run `just deploy`, then `just verify`. The
deployment needs Bash, tar, SSH, just and a verified VM host key. It uses the
workstation SSH agent or configured identity. LAB_KEY selects an explicit
private key. The VM needs working DNS, distribution repositories, Docker Hub
and access to the Go download service. Use `just --list` for operations. To
switch from the deployed lab to the chapter 3 walkthrough, run `just reset-lab`
from the workstation. It removes the lab workloads and their user service
definitions while preserving packages, images and bind-mounted content. Run
`just deploy` to bring the managed lab back.

See [the observed VM results](validation/VM-RESULTS.md), [the command
ledger](validation/COMMANDS.md), and [the SUNET worked
example](src/18-sunet.md).

[Chapter 21](src/21-tunnelbana.md) adds a Django SAML IdP, Tunnelbana 0.5.1 and
a Flask-OIDC relying party. After `just deploy`, run `just identity`. On the
Linux workstation install the Playwright browser with `uv run --project
examples/tunnelbana/tests --frozen playwright install chromium`, then run `just
identity-test`. For a manual login use `just identity-browser`. Both browser
recipes require NSS certutil.

## Read or build

The downloadable archive contains both editable sources and a rendered `book/`
directory. Open `book/index.html` to read offline. To rebuild, install mdBook
from its official distribution, then run from this directory:

```sh mdbook build mdbook serve --hostname 127.0.0.1 --port 3000 ```

Open http://127.0.0.1:3000. The original authoring build used mdBook 0.5.4. The
x86_64 course archive was rebuilt with mdBook 0.5.3. No extra preprocessor is
required. `python3 scripts/check_book.py` checks chapter links, includes, and
disclosure markup. Building the book does not execute the VM labs.

Start at [the course introduction](src/introduction.md). All runnable VM
commands are explicitly assigned to either the administrative account or the
dedicated `barnbarn` account. Copy this project into the VM only when ready; no
host setup is performed by building the book.

Start with [the hands-on SELinux primer](src/00-selinux-primer.md) for policy,
labels, transitions, file contexts and audit commands. The two application
Dockerfiles and Quadlets live under examples/. The deployment installs the Go
compiler for almalinux; the rootless service account is barnbarn.
