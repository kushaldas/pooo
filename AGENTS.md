# pooo — Podman containment training

## Project goal

Build and maintain an mdBook course for an AlmaLinux 10 host, teaching Podman,
systemd Quadlet, SELinux type enforcement and Multi-Category Security (MCS),
and complementary host/container hardening. Assume the web application may be
compromised and teach how to contain its authority and limit damage.

Do not promise that shared-kernel containers prevent every escape. Explain the
remaining kernel/runtime risks and when separate VM trust boundaries are needed.

## How to teach a lab

Write for someone who can use a shell and is learning both Podman and SELinux.
By the end of a lab, the reader should be able to predict an access decision,
test that prediction, and explain which control produced the result.

1. **Start with a question the reader can test.** For example, “Can the web
   server read its own index page and still be denied another tenant’s page?”
   Name the process, the object it wants to access, and the requested operation.
   Introduce terms such as *domain* when the reader first needs them.
2. **Observe the application before designing the restriction.** List the files
   it reads or writes, the programs it starts, and the connections it needs.
   With disposable inputs and SELinux enforcing, show what the ordinary
   container policy permits. Keep the upstream application and the test input
   the same when comparing policies so the learner can explain the difference.
3. **Make each step runnable from a fresh shell.** Say which terminal, account,
   and working directory to use. Repeat the login, `cd`, or variable assignment
   where the reader needs it. Before a command, say what question it answers.
   Afterward, point to the relevant output and explain how to interpret it.
   Put long diagnostic output in a collapsible, annotated transcript.
4. **Build the policy from the inventory.** Connect each rule to a specific
   operation. Show the actual CIL, Dockerfile, or Quadlet used by the lab and
   explain why each change is needed. When the explanation cites line numbers,
   display matching numbers in the rendered example and keep copied code clean.
5. **Ask for a prediction, then provide a worked solution.** Give each learner
   exercise a descriptive `<details>` solution with commands, expected output,
   and the reasoning behind the answer. Pair an allowed operation with a
   closely matched denied one. For a claimed SELinux denial, show how to match
   the audit event to the operation and read its source context, target context,
   object class, denied permission, and enforcement status.
6. **Teach recovery and the limits of the result.** If a check fails, give the
   next diagnostic command and explain what its output would distinguish.
   Show how to identify and remove the lab’s own objects so the reader can
   repeat the exercise. Close by stating what the evidence establishes and
   which capabilities the confined process still has.

## Course and validation conventions

- Build the course chapter by chapter, with simple explanations and executable
  exercises. Put substantial technical depth inside HTML `<details>` blocks with
  meaningful `<summary>` text.
- Use the execution labels workstation, VM administrator, workload account,
  or container. Keep rootful and rootless Podman stores separate.
- Give prerequisites, expected results, positive and negative controls,
  troubleshooting, and narrowly scoped cleanup where appropriate.
- Distinguish expected results from observed results. Never mark a VM check as
  passed because the documentation builds or a configuration looks correct.
- Preserve SELinux enforcement. Do not solve failures with privileged containers,
  label disabling, permissive domains, broad relabels, or indiscriminate policy
  generation. Diagnose DAC, mount restrictions, TE, and MCS separately.
- The baseline is a dedicated non-sudo `barnbarn` account, non-root payload UID/GID
  10001, private labelled mounts, read-only root/content, dropped capabilities,
  no-new-privileges, default seccomp, bounded resources, and loopback publishing.
- Keep production parity gaps and version-dependent behavior explicit. The
  installed AlmaLinux manuals and Quadlet generator are the compatibility gate.

## Files and commands

- `examples/podman2/`: released podman2 helpers, unchanged Caddy profile and CIL,
  and the administrator exercises for chapters 22 and 23.
- `scripts/setup-barnbarn.sh`: locked workload account, linger and operator wrappers.
- `book.toml`: mdBook configuration.
- `src/SUMMARY.md` defines the reading order for the introduction, SELinux primer
  and numbered chapters.
- `src/`: editable course sources.
- `examples/web/`: Debian 13 Dockerfile for the Python standard-library server.
- `examples/quadlet/`: reference container and optional backend network.
- `scripts/check_book.py`: local links, includes, and markup checks.
- `scripts/collect-host-info.sh`: read-only Linux/Podman inventory.
- `scripts/install-alma-sudo.sh`: remote administrator bootstrap.
- `validation/VM-RESULTS.md`: actual runtime evidence and unresolved checks.
- `book/`: generated HTML; edit sources instead.
- `dist/`: release archives; regenerate after relevant source changes.

The workstation justfile deploys and verifies the VM lab. Run authoring checks from the project root:

```sh
python3 scripts/check_book.py
mdbook build
bash -n scripts/collect-host-info.sh scripts/install-alma-sudo.sh
python3 -m py_compile scripts/check_book.py
```

For local reading:

```sh
mdbook serve --hostname 127.0.0.1 --port 3000
```

The authoring build used mdBook 0.5.4 and needs no extra preprocessor. The checks
above passed during initial authoring; they do not validate Podman or SELinux.

## SUNET comparison

The user explicitly authorized reading `../puppet-sunet`. Use that checkout to
understand `manifests/dockerhost2.pp` and its templates/dependencies. Do not modify
that separate project unless requested.

Chapter 18 records the reviewed clean revision:
`a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5`.
Recheck the revision and working tree before updating the comparison. Do not
assume it matches the current remote `testing` branch or every deployed host.

Preserve a source-grounded feature matrix covering packages/updates, Compose to
Quadlet lifecycle, IPv4/IPv6 and firewall ownership, DNS, logs, health and run-once
monitoring, cleanup retention/freshness, and the additional SELinux controls.
Differentiate implemented training examples from production design work.

## Remote machine

Use the workstation environment variable `ALMAHOST` for every remote lab operation. It contains the x86_64 VM hostname or IP address only. Connect as `almalinux` using `"almalinux@${ALMAHOST:?Set ALMAHOST first}"`. Run recipes from the course root so the configured direnv shell hook can load the local `.envrc`. In a noninteractive shell, use `direnv exec . just verify` (or the requested recipe) with the approved `.envrc`. If the variable is missing or empty, stop before connecting. Use a verified SSH host key and a bounded timeout. Start with read-only account, OS, architecture and enforcement checks. The install scripts bootstrap passwordless sudo for almalinux from the supplied password file. Keep credentials out of argv, logs and archives. Keep the non-sudo barnbarn workload account and its Podman store separate. Avoid broad prunes, destructive resets, firewall changes that could lock out access and unrequested reboots.

## Credentials and deliverables

Keep the local `.envrc`, `.direnv/`, macOS metadata (`.DS_Store` and `._*`), `.local/` and `host-inventory.txt` out of Git and release archives. Exclude keys, known-host
state, raw sensitive inventory, Python caches, and temporary files from release
archives. Use disposable identities for the login lab.

The existing archive is `dist/almalinux-podman-training.zip`, containing editable
sources and rendered HTML. The initial persistent upload failed with a missing
destination-folder error; the local files remain intact. Do not claim that an
upload succeeded. Include this AGENTS.md in future source archives.

Continue independently on authorized documentation and local checks when remote
access is blocked, and report the exact blocker without claiming VM validation.
