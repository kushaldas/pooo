# 17. Sources, compatibility, and glossary

The course combines original exercises with upstream interface documentation and a local source review. Web references were consulted on 2026-11-18. Upstream `latest` manuals are moving references; they are not a claim about which options your AlmaLinux RPM supports.

## Documentation

- [AlmaLinux 10.0 release notes](https://wiki.almalinux.org/release-notes/10.0.html): starting distribution context; use the actual installed minor release's notes.
- [Podman run](https://docs.podman.io/en/latest/markdown/podman-run.1.html): CLI flags and their semantics.
- [Quadlet lifecycle](https://docs.podman.io/en/latest/markdown/podman-systemd.unit.5.html): generator, search paths, user services, startup relationships.
- [Quadlet container options](https://docs.podman.io/en/latest/markdown/podman-container.unit.5.html): container key mappings.
- [Podman networks](https://docs.podman.io/en/latest/markdown/podman-network-create.1.html): network backend behavior.
- [Podman secrets](https://docs.podman.io/en/latest/markdown/podman-secret-create.1.html): creation, backend storage, replacement.
- [Podman auto-update](https://docs.podman.io/en/latest/markdown/podman-auto-update.1.html): update policy and systemd integration.
- [RHEL 10 MCS](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10/html/using_selinux/using-multi-category-security-mcs-for-data-confidentiality): category concepts; verify distribution policy locally.
- [Container SELinux policy manual source](https://github.com/containers/container-selinux/blob/main/container_selinux.8): policy terminology and types.
- [mdBook creation guide](https://rust-lang.github.io/mdBook/guide/creating.html): book structure and building.

Consult `man podman-run`, `man podman-systemd.unit`, `man container_selinux`, `man systemd.resource-control`, `man semanage-fcontext`, and `man restorecon` on the VM. Some newer upstream manuals split out `.container` options into a separate page; older packaged manuals may keep them together.

## Compatibility gates

| Feature | Check on VM | Course response if unsupported |
| --- | --- | --- |
| Rootless + SELinux + cgroup v2 | `podman info --debug`, process labels | Stop and repair prerequisites |
| Quadlet keys | Generator `--user --dryrun`, local manual | Find supported equivalent and inspect generated command |
| Health probes/action | Probe exit status and actual unhealthy behavior | Keep alert-only baseline until action is tested |
| Resource enforcement | Effective cgroup files | Fix controller delegation/configuration |
| Private volume categories | MCS experiment and AVC | Investigate policy/storage before proceeding |
| Network isolation | Controlled IPv4/IPv6 endpoints | Design rules for measured packet path |
| Optional custom policy tooling | Repository availability and local policy interfaces | Keep generic container policy; do not invent unsupported module syntax |

## Glossary

| Term | Meaning in this course |
| --- | --- |
| Rootless | Engine launched without host-root authority |
| Non-root payload | Application runs as a nonzero UID inside its container |
| DAC | Ownership, mode bits, and related discretionary filesystem checks |
| TE | SELinux type enforcement on domains and object types |
| MCS | Additional SELinux category constraints |
| AVC | Audit evidence of an SELinux access decision/denial |
| Quadlet | Declarative input used to generate systemd services for Podman |
| Capability | A kernel privilege separated from the traditional root privilege set |
| Seccomp | System-call filtering mechanism |
| Cgroup | Kernel resource-accounting/control grouping |
| Digest | Content identifier, not proof of publisher trust |
| Control plane | The accounts, sockets, configuration, and automation managing workloads |

Chapter 18 records the exact local SUNET revision reviewed. No claim is made that this local revision matches the current remote `testing` branch or every deployed SUNET host.

To evaluate an unfamiliar Quadlet key, trace it from the installed manual to the running process.

<details>
<summary>Worked solution: check a Quadlet key from manual to running process</summary>

1. As **VM · barnbarn** with the chapter 8 service installed, run `rpm -q podman` and `man podman-systemd.unit`. Search the manual for `NoNewPrivileges` with `/NoNewPrivileges`, then press `q`.
2. Compare the unit source, the installed generator’s interpretation and the running workload.

```bash
grep '^NoNewPrivileges=' "/etc/containers/systemd/users/$(id -u)/training-web.container"
/usr/lib/systemd/system-generators/podman-system-generator --user --dryrun
systemctl --user show training-web.service -p ExecStart
podman exec training-web grep '^NoNewPrivs:' /proc/self/status
```

3. Expected chain: the source requests `true`, the generated launch command includes the no-new-privileges option, and the process reports `1`. A generator error or a missing running service leaves the corresponding check unresolved.

</details>

## Find the manual shipped with this Podman RPM

On the VM as **almalinux**:

**VM · administrator**

```bash
rpm -q podman
```

Example output · exit 0

```text
podman-6.1.4-1.el10_3.alma.1.x86_64
```

This is the installed Podman package build. Use it when interpreting a difference from online manuals.

**VM · administrator**

```bash
rpm -ql podman | grep '/podman-systemd.unit.5'
```

Example output · exit 0

```text
/usr/share/man/man5/podman-systemd.unit.5.gz
```

The path identifies the locally packaged manual for the Quadlet generator and its unit keys.
