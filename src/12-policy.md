# 12. Diagnose SELinux and refine policy

**Goal:** repair the cause of a denial without removing confinement.

When a legitimate operation fails, inspect this sequence:

1. Does the path exist in this container, with the expected mount mode?
2. Can the application UID traverse parent directories and access the file under DAC?
3. Does the process have the expected confined type and private categories?
4. Does the target have the intended type and categories?
5. Does the relevant AVC show a genuine missing permission rather than a wrong label?

**barnbarn on VM:**

**VM · barnbarn**

```bash
podman inspect training-web --format '{{.ProcessLabel}} {{.MountLabel}}'
```

Example output · exit 0

```text
system_u:system_r:container_t:s0:c393,c764 system_u:object_r:container_file_t:s0:c393,c764
```

The first context belongs to the process and the second describes the mount label. Compare the domain and object type, then the final category pair.

**VM · barnbarn**

```bash
ls -ldZ "$HOME/container-lab/site"
```

Example output · exit 0

```text
drwxr-xr-x. 2 barnbarn barnbarn system_u:object_r:container_file_t:s0:c393,c764 39 Nov 18 22:31 /home/barnbarn/container-lab/site
```

Find container_file_t and the final category pair on this host object. Compare those categories with the intended reader’s process label.

**VM · barnbarn**

```bash
ls -lZ "$HOME/container-lab/site/index.html"
```

Example output · exit 0

```text
-rw-r--r--. 1 barnbarn barnbarn system_u:object_r:container_file_t:s0:c393,c764 40 Nov 18 22:42 /home/barnbarn/container-lab/site/index.html
```

Find container_file_t and the final category pair on this host object. Compare those categories with the intended reader’s process label.

**VM · barnbarn → container**

```bash
podman exec training-web cat /proc/self/attr/current
```

Example output · exit 0

```text
system_u:system_r:container_t:s0:c393,c764
```

The kernel reports the context of the process reading this file inside the container. Find container_t and compare its categories with the host-side inspection.

**VM · barnbarn**

```bash
journalctl --user -u training-web.service -n 100 --no-pager
```

Expect timestamped entries from the named user unit. The deployed host stores per-user journals. If a manual installation reports insufficient permissions, use the administrator’s UID and unit filters to read the same events.

**Admin on VM:**

**VM · administrator**

```bash
sudo ausearch --input-logs -m AVC,USER_AVC -ts recent -i
```

Example output · exit 1

```text
<no matches>
```

An empty result means the audit search found no matching record in this window. A failed read alone cannot supply its missing subject, target and permission fields.

**VM · administrator**

```bash
sudo semanage permissive -l
```

Example output (excerpt) · exit 0

```text
Builtin Permissive Types
dhcpc_hook_t
systemd_hibernate_resume_t
systemd_zram_generator_t
go_fdo_server_t
…
virtsecretd_t
bootupd_t
```

The headings distinguish local permissive overrides from policy-supplied permissive types. Check specifically for the workload domain when investigating an unexpected success.

**VM · administrator**

```bash
getsebool -a | grep '^container_'
```

Example output (excerpt) · exit 0

```text
container_can_execstack --> off
container_connect_any --> off
container_manage_cgroup --> off
container_manage_public_content --> off
container_modify_selinux_labels --> off
…
container_use_xserver_devices --> off
container_user_exec_content --> on
```

Each line pairs a policy boolean with its current setting. For example, container_manage_cgroup being off means its conditional rules are inactive.

**VM · administrator**

```bash
sudo semodule -l
```

Example output (excerpt) · exit 0

```text
container
```

The module list inventories policy loaded on the host. The container module is the relevant component for these confined processes.

A globally enforcing host can still have permissive domains. Verify that the relevant container domain is not permissive. Booleans and custom policy are host-wide changes that can affect more than this workload.

**Do not pipe all audit events into `audit2allow` and install the result.** A denial may be evidence of an attack or an incorrect mount. Automatically authorizing it teaches the host to allow the problem.

**Checkpoint:** take one lab AVC and explain its subject, object, operation, and why a label or configuration correction is preferable to a new allow rule.

<details>
<summary>Worked solution: decide whether an AVC justifies a policy change</summary>

1. For the chapter 6 canary, record the reader and target while both probes still exist. On the **VM as barnbarn** run:

```bash
podman inspect mcs-other --format '{{.ProcessLabel}}'
ls -liZ "$HOME/container-lab/mcs-private/canary"
```

2. Repeat the timed read and correlate its event using the [chapter 6 worked solution](06-mcs.md#2-try-a-different-private-process-label). In the **VM administrator** shell, `sudo ausearch --input-logs -m AVC,USER_AVC -ts recent -i` searches the recent window. Copy the actual source, target, class and permission from a matching record.
3. For another tenant’s privately labelled data, the intended policy is denial. Preserve that separation. For the service’s own content, check that the correct source directory was mounted privately and compare its categories with the service’s. A broad allow rule could expose other tenants. The course search returned no matching AVC, so the subject/target/permission attribution remains unresolved for that run.

</details>

<details>
<summary>An advanced path to an application-specific SELinux domain</summary>

Generic container policy is a useful baseline. An application-specific domain can further constrain object access, but this is an optional policy-engineering exercise after the standard labs pass. Do not claim the book's baseline has a custom policy: it uses the installed container policy and MCS.

First write the required access contract: content reads, scratch writes, network use, and no host device access. Export a reviewed inspection of the container without secrets. If the distribution supplies a compatible `udica` package, it can help generate a candidate policy from container inspection data. Confirm support with `dnf info udica` and the installed manual; it is not a mandatory dependency of this course.

Treat generated policy as source for review, not an approval decision. Understand every type/attribute and allow rule, use the installed container-policy interfaces, and verify that the new process type remains subject to the intended MCS constraints. A custom domain that accidentally loses category constraints can make isolation worse even if its name sounds restrictive.

Install only a reviewed module on the snapshot VM, select the new domain through the supported `SecurityLabelType=` Quadlet option, regenerate, restart, and inspect the **actual** process label. Run the entire positive and negative suite, including cross-container MCS checks. Test a wrong-type canary separately from a wrong-category canary to avoid conflating TE with MCS. Record the module source, version, checksum, and baseline policy package version.

For rollback, stop the service, restore its previous label configuration, reload the manager, remove only the named test module with `semodule -r MODULE_NAME`, and restart under the baseline policy. Never remove or replace the distribution's container policy wholesale. A working custom type must be reviewed again when its base policy changes.

</details>

<details>
<summary>When no AVC appears</summary>

The denial might be DAC, a read-only mount, seccomp, or a network timeout. Confirm which process attempted which operation and when. Some policy denials can be suppressed by `dontaudit`. Only in a controlled diagnostic session, an administrator may temporarily disable those suppression rules with `semodule -DB`, reproduce one operation, collect logs, then restore them with `semodule -B`. This changes audit visibility, not enforcing mode, and can generate substantial log volume.

Do not leave diagnostic changes active or turn the entire machine permissive to collect an indiscriminate allowlist. Preserve timestamps and correlate events with the exact short probe.

</details>

<details>
<summary>Interpret an audit entry</summary>

For the chapter 6 denial, find the process domain in scontext, the file type and categories in tcontext, and the operation in the braces. An expected owner read followed by a category mismatch is a reason to keep the policy as deployed. An unrelated AVC from another process cannot explain this request.

</details>

On the lab VM the volatile journal denied access to the workload account. As **VM administrator**, read the records for the service owner and unit with the following command (use training-go.service for Go).

**VM · administrator**

```bash
sudo journalctl "_UID=$(id -u barnbarn)" _SYSTEMD_USER_UNIT=training-web.service -n 20 --no-pager
```

Example output (excerpt) · exit 0

```text
Nov 18 22:38:57 localhost.localdomain training-web[37510]: 127.0.0.1 - - [18/Nov/2026 22:38:57] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:38:58 localhost.localdomain training-web[37510]: 192.168.122.29 - - [18/Nov/2026 22:38:58] "GET / HTTP/1.1" 200 -
Nov 18 22:38:58 localhost.localdomain training-web[37510]: 192.168.122.29 - - [18/Nov/2026 22:38:58] "GET / HTTP/1.1" 200 -
Nov 18 22:39:02 localhost.localdomain training-web[37510]: 192.168.122.29 - - [18/Nov/2026 22:39:02] "GET / HTTP/1.1" 200 -
Nov 18 22:39:28 localhost.localdomain training-web[37510]: 127.0.0.1 - - [18/Nov/2026 22:39:28] "GET /healthz HTTP/1.1" 200 -
…
Nov 18 22:43:18 localhost.localdomain training-web[40334]: 192.168.122.29 - - [18/Nov/2026 22:43:18] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:43:18 localhost.localdomain training-web[40334]: 127.0.0.1 - - [18/Nov/2026 22:43:18] "GET /healthz HTTP/1.1" 200 -
```

These entries match the workload UID and the named user unit in the host journal. Timestamps let you correlate unit lifecycle and HTTP requests.
