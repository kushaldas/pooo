# SELinux from the first label to a diagnosed denial

A visitor opens the lab website. To answer, the Python web server must read `/srv/site/index.html`. Now suppose a programming mistake makes the server try to read a private file instead. Both requests come from the same running program. How can Linux allow the first read and refuse the second?

**Security-Enhanced Linux (SELinux)** is a part of the Linux kernel that checks whether a running program may perform a particular operation. A running instance of a program is a **process**. SELinux attaches a **security context**, also called a **label**, to each process and to objects such as files and directories. The **policy** is the set of rules the kernel applies to those labels. On AlmaLinux, distribution packages supply the policy we inspect in this course.

### Start with one file read

| Question about the request | Name you will see | Answer for the website |
| --- | --- | --- |
| Who is asking? | Subject | The Python server process, running in the `container_t` domain |
| What is it trying to reach? | Target | The page, labelled with the file type `container_file_t` |
| What kind of object is the target? | Class | `file`, a regular file |
| What does the process want to do? | Permission | `read`, to get the bytes that will become the HTTP response |

**Type enforcement** uses the subject’s type, the target’s type, the class and the permission to decide whether a rule allows the operation. The type of a *process* is called its **domain**. Think of the domain as the set of policy restrictions that follows the running program. The type of a *file* tells the policy what purpose the file serves. If the policy has no applicable allowance, an enforcing kernel refuses the operation.

The familiar Unix owner, group and mode bits still matter. They implement **discretionary access control (DAC)**. For example, a file owner can use `chmod` to give other users read permission. SELinux adds **mandatory access control (MAC)**. The kernel also requires the access to satisfy the loaded policy. Changing mode bits cannot grant a missing SELinux permission. Conversely, a suitable SELinux label cannot give a process the directory traversal or file-read permission it lacks under DAC.

**Try a prediction.** Two files contain identical HTML. Both have mode 0644, so their mode bits allow other users to read them. One has the type used for the website’s content; the other has a type the server’s domain cannot read under the policy. Assuming the paths are accessible and all other checks pass, which read succeeds, and why?

<details>
<summary>Worked solution: predict a read from the two labels</summary>

1. Start with the reader. On the **VM as administrator**, ask which rules can grant a file read to the website’s domain for its usual content type.

```bash
sesearch --allow -s container_t -t container_file_t -c file -p read
```

2. Look for an allow rule containing `read`. The printed source or target may be an attribute that groups several types. This establishes a type-level allowance.
3. In the question, both files pass the mode-bit check. The first file also passes the type check. The second has a type the domain cannot read, so enforcing SELinux refuses that read. The hypothetical second type has no name in the question. A real diagnosis also needs the actual labels, categories and a matching audit event.

</details>

**Prerequisites.** An AlmaLinux 10 VM with SELinux enforcing and an administrative shell. The examples use `policycoreutils-python-utils` for semanage, `setools-console` for sesearch and seinfo, and `audit` for ausearch. `just deploy` provisions the course tools and services. For a manual installation follow [host preparation](02-host.md). Sections 1–4 work before either container exists. All commands in those sections run as the **VM administrator**.

## 1. Is SELinux enforcing, and who is running this shell?

A **mode** tells you how the kernel handles a policy denial. In *enforcing* mode it blocks the operation. In *permissive* mode it allows the operation while evaluating policy and can record a denial for diagnosis. In *disabled* mode SELinux is inactive. Start by finding the current mode; the later file experiment depends on knowing which system you are observing.

Each command below has its own output. **Exit 0** means the command completed successfully. For a query, read the answer it printed. For example, a successful mode query can report any mode.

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

Read two lines first. `Loaded policy name: targeted` identifies the distribution policy in memory. It defines confined domains for particular workloads and also permits broadly privileged login domains. `Current mode: enforcing` tells you what the kernel does with a denial **now**. “Targeted” and “enforcing” answer different questions.

### Read a security context from left to right

The next two commands examine your own shell. In everyday Unix usage, “user” usually means a Linux account such as `almalinux`. SELinux also has its own identity and role fields. Here is how to read the exact context you will see below.

| Field | Value from this shell | What it means |
| --- | --- | --- |
| SELinux user | `unconfined_u` | A policy identity that the Linux account receives at login. Multiple accounts can map to the same identity. |
| Role | `unconfined_r` | Part of the policy that limits which process domains this SELinux identity may enter. |
| Type (domain) | `unconfined_t` | The rules for this running shell. This domain has broad access under the targeted policy. A service can run in a much narrower domain. |
| Level or range | `s0-s0:c0.c1023` | The shell’s permitted security range. Here `s0` is the sensitivity level and `c0.c1023` spans categories 0 through 1023. Section 5 shows why individual containers get a smaller set. |

The colons after the type belong to the level or range. On a first reading, find the **third field**. It answers the most frequent question in this chapter. Which type’s rules apply?

**VM · administrator**

```bash
id
```

Example output · exit 0

```text
uid=1001(almalinux) gid=1001(almalinux) groups=1001(almalinux),10(wheel) context=unconfined_u:unconfined_r:unconfined_t:s0-s0:c0.c1023
```

The UID and groups describe the Linux login. The numeric UID depends on when the account was created on your VM. The context at the end describes the same shell to SELinux.

**VM · administrator**

```bash
id -Z
```

Example output · exit 0

```text
unconfined_u:unconfined_r:unconfined_t:s0-s0:c0.c1023
```

Read the fields left to right. The SELinux user is unconfined_u, the role is unconfined_r, and the shell’s domain is unconfined_t.

**VM · administrator**

```bash
ps -p 1 -o pid,comm,label
```

Example output · exit 0

```text
PID COMMAND         LABEL
      1 systemd         system_u:system_r:init_t:s0
```

PID 1 is systemd. Its domain is init_t, so the service manager already has a different security identity from your login shell.

**VM · administrator**

```bash
sudo semanage login -l
```

Example output (excerpt) · exit 0

```text
Login Name           SELinux User         MLS/MCS Range        Service
__default__          unconfined_u         s0-s0:c0.c1023       *
root                 unconfined_u         s0-s0:c0.c1023       *
```

The `__default__` row supplies the SELinux identity for logins without a more specific mapping. The final field says which login service the mapping covers.

## 2. What do file labels mean, and which rule permits a read?

A file’s label describes an object. In the next output, read `system_u:object_r:etc_t:s0` as a system-labelled object, with the ordinary object role `object_r`, type `etc_t`, and level `s0`. The labels are independent of the Linux owner displayed by a long directory listing. The same owner can have files of many different types.

The `-Z` option adds SELinux labels to familiar commands such as `id` and `ls`. Adding `-d` to `ls` asks for the directory itself. First look at two directories, then check a particular file inside one of them.

**VM · administrator**

```bash
ls -Zd /etc /var/tmp
```

Example output · exit 0

```text
system_u:object_r:etc_t:s0 /etc
system_u:object_r:tmp_t:s0 /var/tmp
```

The third field inside each label is the type. /etc has etc_t, while /var/tmp has tmp_t. The -d option shows the directory itself.

**VM · administrator**

```bash
ls -Z /etc/passwd
```

Example output · exit 0

```text
system_u:object_r:passwd_file_t:s0 /etc/passwd
```

The type is passwd_file_t. A file under /etc can have a more specific type than its parent directory.

### Translate an allow rule into a sentence

Return to the Python server’s file read. Policy authors often give several types a common **attribute** and write one rule for the whole group. An attribute is a named set of types, much like a group in a catalogue. It is separate from a Linux user group. This explains why a search for `container_t` can return a rule that spells the source differently.

**VM · administrator**

```bash
seinfo -t container_t -x
```

Example output · exit 0

```text
Types: 1
   type container_t alias svirt_lxc_net_t,
    container_domain,
    mcs_constrained_type,
```

Types: 1 means the policy knows this type. The attributes following container_t let a single policy rule refer to a group of types; mcs_constrained_type matters in chapter 6.

**VM · administrator**

```bash
sesearch --allow -s container_t -t container_file_t -c file -p read
```

Example output · exit 0

```text
allow svirt_sandbox_domain container_file_t:file { append create execmod execute execute_no_trans getattr ioctl link lock map open read relabelfrom relabelto rename setattr unlink watch watch_reads write };
```

In plain language, the rule says, “A process whose domain belongs to `svirt_sandbox_domain` may perform the listed operations, including `read`, on a regular file whose type is `container_file_t`.” The command supplied the source (`-s`), target (`-t`), class (`-c`) and requested permission (`-p`). You see a longer list inside the braces because the tool prints the matching rule in full.

**Why does the rule also say `write` if the website is read-only?** The rule describes the type-enforcement layer. The service mounts its document root read-only. Even with a type-level allowance for writing, a write through that mount fails. Chapter 7 shows the resulting error.

<details>
<summary>Three policy terms you will meet during troubleshooting</summary>

A **boolean** is an on/off setting for rules the policy authors made conditional. A **permissive domain** is a domain for which SELinux can report denials while letting its processes continue, even on an otherwise enforcing host. A **module** is a package of policy definitions loaded alongside other modules. These three queries inspect the settings already in effect.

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

The VM listed built-in permissive types. The full list contained no container_t entry, so this check found no domain-level exception for the workload.

**VM · administrator**

```bash
sudo semodule -l | grep '^container'
```

Example output · exit 0

```text
container
```

The matching module name shows that the container policy component is loaded.

</details>

## 3. Repair a label on a disposable file

A file has an **actual label** stored with it on the filesystem. The system also keeps **file-context rules** that say which label is expected at a particular path. A mismatch is possible because editing a rule and changing a file are separate operations. You can therefore ask what a repair would do before applying it.

| Your question | Tool | What it reads or changes |
| --- | --- | --- |
| What label does this file carry now? | `ls -Z` | Reads the actual label on disk |
| What type should this path receive? | `semanage fcontext`, then `matchpathcon` | Defines a persistent path rule, then looks up the expected context |
| What happens if the file gets the wrong type? | `chcon` | Changes the live file label for this exercise |
| How do I put the expected type back? | `restorecon` | Looks up the path and applies the expected type |

Follow the **type** from file creation through the deliberate mismatch and its repair. The file contents stay the same throughout. Use one shell for this exercise so the path variables survive. The practice file models a page served by a web server running directly on the **host**. Chapter 5 uses Podman’s private container labels for a different deployment.

**VM · administrator**

```bash
labdir=$(mktemp -d /var/tmp/selinux-primer-XXXXXXXX)
```

Example · no terminal output · exit 0

mktemp created a private practice directory. The assignment captured its unique path in labdir, so keep this shell open for the following steps.

**VM · administrator**

```bash
page="$labdir/index.html"
```

Example · no terminal output · exit 0

page now expands to the practice filename. Assigning the variable does not create the file.

**VM · administrator**

```bash
printf 'SELinux practice page\n' > "$page"
```

Example · no terminal output · exit 0

Shell redirection placed the text in the practice file. The next command reads its initial mode and SELinux type.

**VM · administrator**

```bash
ls -lZ "$page"
```

Example output · exit 0

```text
-rw-r--r--. 1 almalinux almalinux unconfined_u:object_r:user_tmp_t:s0 22 Nov 18 22:42 /var/tmp/selinux-primer-LtgrkBLt/index.html
```

Read the line twice. For DAC, the leading `-` identifies a regular file and the next nine characters split into three groups. In `rw- r-- r--`, the owner can read and write, the group can read, and others can read. The two `almalinux` fields give the Linux owner and group. For SELinux, find `user_tmp_t` inside the context. This newly created file currently has the type used for user temporary content.

**VM · administrator**

```bash
sudo semanage fcontext -a -t httpd_sys_content_t "$labdir/index[.]html"
```

Example · no terminal output · exit 0

The local policy database now has an exact path rule. The brackets make the dot in index.html literal in this regular expression.

**VM · administrator**

```bash
matchpathcon "$page"
```

Example output · exit 0

```text
/var/tmp/selinux-primer-LtgrkBLt/index.html	system_u:object_r:httpd_sys_content_t:s0
```

This is the expected context from the path database. Compare its httpd_sys_content_t type with the type ls showed on disk.

**VM · administrator**

```bash
sudo restorecon -v "$page"
```

Example output · exit 0

```text
Relabeled /var/tmp/selinux-primer-LtgrkBLt/index.html from unconfined_u:object_r:user_tmp_t:s0 to unconfined_u:object_r:httpd_sys_content_t:s0
```

The verbose message gives the before and after labels. restorecon applied the expected type to this single file.

**VM · administrator**

```bash
matchpathcon -V "$page"
```

Example output · exit 0

```text
/var/tmp/selinux-primer-LtgrkBLt/index.html verified.
```

Verified means the file now satisfies the expected labelling check. This is the successful control for the deliberate mismatch.

The persistent rule matches exactly this generated file path. Adding the rule changes the expected type. restorecon reconciles the file on disk. The first verification succeeded before the deliberate label change. Leave the directory permissions created by mktemp in place; no web service needs access to this practice directory.

**VM · administrator**

```bash
sudo chcon -t tmp_t "$page"
```

Example · no terminal output · exit 0

chcon assigned tmp_t directly to the file. The persistent path rule still calls for httpd_sys_content_t.

**VM · administrator**

```bash
ls -lZ "$page"
```

Example output · exit 0

```text
-rw-r--r--. 1 almalinux almalinux unconfined_u:object_r:tmp_t:s0 22 Nov 18 22:42 /var/tmp/selinux-primer-LtgrkBLt/index.html
```

The live label now includes tmp_t. The owner and filename stayed the same across the change.

**VM · administrator**

```bash
matchpathcon -V "$page"
```

Example output · exit 1

```text
/var/tmp/selinux-primer-LtgrkBLt/index.html has context unconfined_u:object_r:tmp_t:s0, should be system_u:object_r:httpd_sys_content_t:s0
```

The mismatch is intentional. Read the actual type before “should be” and the expected type after it. Exit 1 makes the discrepancy testable from a script.

The last command is an intentional negative control. It should exit nonzero and show the difference. chcon changed the live label. The stored path rule still specifies httpd_sys_content_t. Preview the repair, apply it, verify the result and remove only this exercise’s mapping and file.

**VM · administrator**

```bash
sudo restorecon -n -v "$page"
```

Example output · exit 0

```text
Would relabel /var/tmp/selinux-primer-LtgrkBLt/index.html from unconfined_u:object_r:tmp_t:s0 to unconfined_u:object_r:httpd_sys_content_t:s0
```

“Would relabel” previews the repair. The -n option leaves the disk label in place.

**VM · administrator**

```bash
sudo restorecon -v "$page"
```

Example output · exit 0

```text
Relabeled /var/tmp/selinux-primer-LtgrkBLt/index.html from unconfined_u:object_r:tmp_t:s0 to unconfined_u:object_r:httpd_sys_content_t:s0
```

The verbose relabel line records the repair from tmp_t back to httpd_sys_content_t.

**VM · administrator**

```bash
matchpathcon -V "$page"
```

Example output · exit 0

```text
/var/tmp/selinux-primer-LtgrkBLt/index.html verified.
```

Verified means the file now satisfies the expected labelling check. This is the successful control for the deliberate mismatch.

**VM · administrator**

```bash
sudo semanage fcontext -d "$labdir/index[.]html"
```

Example · no terminal output · exit 0

The exact temporary override has been removed from the local file-context database.

**VM · administrator**

```bash
sudo restorecon -v "$page"
```

Example output · exit 0

```text
Warning no default label for /var/tmp/selinux-primer-LtgrkBLt/index.html
```

With the override gone, the tool reports the default available for this generated path. A warning here can accompany a successful exit.

**VM · administrator**

```bash
rm -- "$page"
```

Example · no terminal output · exit 0

The practice file has been unlinked. The -- ends option parsing before the pathname.

**VM · administrator**

```bash
rmdir -- "$labdir"
```

Example · no terminal output · exit 0

rmdir succeeds only when the directory is empty, so this also checks that the fixture left no other files there.

If interrupted, use the same shell and the cleanup commands beginning with semanage fcontext -d. If you lost the shell, `sudo semanage fcontext -l -C` lists local overrides so you can identify the exact generated path.

## 4. Investigate a denied request

An application error such as “Permission denied” does not name the check that failed. Record the operation, time, path, calling process and expected outcome. Then ask whether the kernel recorded a matching SELinux decision.

**AVC** stands for *access vector cache*, where SELinux caches access decisions. In troubleshooting, “an AVC” usually means an audit record describing one of those decisions. When reading a denial, reconstruct the same sentence you used for the allow rule. `scontext` tells you **who asked**, `tcontext` tells you **what they tried to reach**, `tclass` identifies the **kind of object**, and the permission in braces identifies **what they tried to do**. For example, `search` on a directory concerns traversing the path; `read` on a file concerns reading its contents. For this read-only inventory use the **VM administrator** login.

**VM · administrator**

```bash
sudo auditctl -s
```

Example output (excerpt) · exit 0

```text
enabled 1
failure 1
pid 3656
rate_limit 0
backlog_limit 8192
…
backlog_wait_time_actual 0
loginuid_immutable 0 unlocked
```

Check enabled and lost. Enabled reports the kernel audit state; lost counts dropped audit records.

**VM · administrator**

```bash
sudo systemctl is-active auditd
```

Example output · exit 0

```text
active
```

Active confirms that the audit daemon is running. You still need a matching event to attribute a particular denial.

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
sudo semanage port -l | grep '^http_port_t'
```

Example output · exit 0

```text
http_port_t                    tcp      80, 81, 443, 488, 8008, 8009, 8443, 9000
http_port_t                    udp      80, 443
```

These rows map protocols and port numbers to the SELinux port type. A listed port may have no listener; check sockets separately.

**Read the port query separately.** A confined service that asks to bind a network port also makes a request subject to policy. A port type groups protocol-and-port combinations for those rules. The listing above shows the mapping. A listening socket and a successful client request provide the runtime evidence.

Port types matter when a confined daemon asks the kernel to bind a socket. A port-type listing answers a policy question. Use ss on the host and an actual client request to establish where a container port is published.

| Question | Command family | What the result tells you |
| --- | --- | --- |
| Can this UID reach the file? | id, namei -l, ls -ln | Owner, group and permissions along the path |
| Which filesystem is involved? | findmnt -T, mountinfo | Mount origin and read/write flags in the relevant namespace |
| What labels are in use? | id -Z, ps -eZ, ls -Z | Current subject and object contexts |
| What label belongs at this host path? | matchpathcon, semanage fcontext -l -C | Default context and local path overrides |
| Which policy is active? | sestatus, semodule -l, semanage permissive -l | Global mode, modules and domain exceptions |
| Which types and rules exist? | seinfo, sesearch | Attributes, classes and candidate allow rules |
| Which conditional rules may apply? | getsebool, semanage boolean -l | Boolean values and descriptions |
| What did the kernel record? | ausearch, auditctl -s, journalctl -k | Audit decisions, audit subsystem state and kernel diagnostics |

<details>
<summary>Decide what to change after a permission error</summary>

With the chapter 5 web container running, use the **VM · barnbarn** shell. These checks only read the lab site.

```bash
ls -ldZ "$HOME/container-lab/site" "$HOME/container-lab/site/index.html"
podman inspect training-web --format '{{json .Mounts}}'
podman exec training-web id
podman exec training-web ls -ldZ /srv /srv/site /srv/site/index.html
podman exec training-web cat /srv/site/index.html
```

1. Match the source directory and destination to the service contract.
2. Inside the container, check traversal on each parent and read permission on the page for the displayed UID and groups.
3. Compare `podman inspect --format '{{.ProcessLabel}}' training-web` with the page label above. If the read fails, use the timed audit search in [chapter 6](06-mcs.md#2-try-a-different-private-process-label) before attributing the failure.


Suppose the content should be readable but the container returns an error. First check that the file exists and has the expected bytes from the host. Inspect the actual mount source and target. Use the payload UID and parent traversal permissions to evaluate DAC. Compare the actual process and file labels, including the categories. An unintended source directory or a missing private mount option can account for a denial under a correct policy.

For ordinary host-managed paths use file-context rules and targeted restorecon. For a Podman private bind mount let the intended container apply its assigned private category to a dedicated source directory. Running restorecon on a live privately labelled tree can remove that assignment. Generating an allow rule from an unexplained denial could grant access that the service contract never required.

</details>

## 5. Apply the tools to both containers

The Python and Go services both use the process type `container_t` and both serve files of type `container_file_t`. Type alone gives you no way to distinguish Python’s content from Go’s. **Multi-Category Security (MCS)** adds categories to the level field. Think of each category as a membership tag. The container policy can compare the process’s categories with the file’s categories when deciding access.

Podman assigns categories when it starts each ordinary private container. The `:Z` option on a bind mount tells Podman to label the designated host directory for that container’s private use. In this exercise, expect the reader and its own document root to carry the same pair. The numbers themselves have no application-specific meaning and can change on the next run.

After the deployment, run the following as **barnbarn**. Compare their process types, categories, and the labels of their separate document roots.

**VM · barnbarn**

```bash
podman inspect training-web training-go --format '{{.Name}} {{.ProcessLabel}} {{.MountLabel}}'
```

Example output · exit 0

```text
training-web system_u:system_r:container_t:s0:c379,c565 system_u:object_r:container_file_t:s0:c379,c565
training-go system_u:system_r:container_t:s0:c534,c853 system_u:object_r:container_file_t:s0:c534,c853
```

Read across the first row. Python runs in `container_t` with categories `c379,c565`; its mount label ends with that same pair. Now read down to Go. Its domain is also `container_t`, but its pair is `c534,c853`. The next command checks what is actually on the host directories.

**VM · barnbarn**

```bash
ls -Zd ~/container-lab/{site,go-site}
```

Example output · exit 0

```text
system_u:object_r:container_file_t:s0:c534,c853 /home/barnbarn/container-lab/go-site
system_u:object_r:container_file_t:s0:c379,c565 /home/barnbarn/container-lab/site
```

Match each directory’s final category pair to its app in the preceding output. This verifies the host-side labels on the two document roots.

**VM · barnbarn → container**

```bash
podman exec training-web cat /proc/self/attr/current
```

Example output · exit 0

```text
system_u:system_r:container_t:s0:c379,c565
```

The kernel reports the context of the process reading this file inside the container. Find container_t and compare its categories with the host-side inspection.

**Test your interpretation.** Imagine Go receives a read-only mount of Python’s page, preserving the page’s existing label. Both processes run as UID 10001 and the file is mode 0644. Which field predicts the failed read?

<details>
<summary>Worked solution: compare the two readers with the same page</summary>

1. On the deployed VM as **barnbarn**, print both process labels and the label of the actual Python page.

```bash
podman inspect --format '{{.Name}} {{.ProcessLabel}}' training-web training-go
ls -Z "$HOME/container-lab/site/index.html"
```

2. Match the category list after `s0:` on the page to each process. In the recorded example Python had `c379,c565` and Go had `c534,c853`. Both processes used `container_t`.
3. Predict that Python can read its page and the ordinary Go reader with the other pair will be refused if given that same privately labelled file. This comparison is a prediction. [Chapter 6](06-mcs.md) runs the owner, other-reader and matching-level controls against one canary.

</details>

<details>
<summary>Follow a domain transition and find the tools for policy administration</summary>

When systemd starts the SSH server, which SELinux rules govern the server? A **domain** is the SELinux type of a running process. A **domain transition** happens when a process executes a program and begins running in a different domain. You can trace this example on the running VM without restarting SSH.

**Where to run the commands.** Use the **VM administrator** shell for every step below. If you are still in the container or the `barnbarn` shell from the previous exercise, open a new workstation terminal in the project directory and run `just ssh`. That opens a shell as `almalinux`.

**1. Find the starting domain.** On the VM, inspect PID 1, the systemd service manager.

```bash
ps -p 1 -o pid,comm,label
```

The course VM showed `systemd` with the label `system_u:system_r:init_t:s0`. Read the third field of that label. **`init_t` is the domain systemd starts from.**

**2. Find the type of the program systemd executes.** The SSH server program is a file on disk. Read its label.

```bash
ls -Z /usr/sbin/sshd
```

The course VM showed `system_u:object_r:sshd_exec_t:s0`. This time the third field, **`sshd_exec_t`**, describes the executable file. If your file shows a different type, run `matchpathcon /usr/sbin/sshd` to see which label the installed policy expects at that path.

**3. Put those two types into a policy query.** Give `sesearch` the starting domain with `-s init_t` and the executable’s file type with `-t sshd_exec_t`. The last argument, `-c process`, asks about the type the **process** will receive.

```bash
sesearch --type_transition -s init_t -t sshd_exec_t -c process
```

Observed rule on the course VM

```text
type_transition init_t sshd_exec_t:process sshd_t;
```

Read it from left to right. When a process in **`init_t`** executes a file labelled **`sshd_exec_t`**, the policy selects **`sshd_t`** as the new process domain by default. The executable keeps its file label. This rule selects the domain. Separate permission rules govern what the server can do once it is running.

**4. Check the running server.** Read the domain of the SSH daemon itself.

```bash
ps -C sshd -o pid,comm,label
```

**Expected result.** Look for a row with `sshd` in the command column and `sshd_t` in the third field of its label. Compare that field with the last word of the rule in step 3. The policy query tells you what domain to expect, and `ps` shows what is running now. If you see only a header, check `systemctl status sshd.service` to see whether the service is running on your VM.

**Where the administration tools fit.** The transition exercise ends with step 4. Use these read-only commands in the same VM administrator shell when you have one of the following questions.

| Question | Command | What to look for |
| --- | --- | --- |
| Which SELinux identity does a Linux login receive? | `sudo semanage login -l` | Find the login name or its default mapping, then read the SELinux user column. |
| Which roles can that SELinux user use? | `sudo semanage user -l` | Find the SELinux user from the preceding lookup, then read the roles on that row. |
| Does the policy define the role I saw on PID 1? | `seinfo -r system_r` | The course VM returned one matching role, `system_r`. |
| Is the policy switch for container cgroup management enabled? | `sudo semanage boolean -l` | Find `container_manage_cgroup`. The course VM showed `off` for both the current and persistent settings. |
| Is the container policy module installed? | `sudo semanage module -l` | Find the row named `container`. The course VM listed it at priority 200 in `pp` format. |

If you are investigating a file access failure, return to [the denial walkthrough](#4-investigate-a-denied-request) for directory permissions, mount checks and audit records. [Chapter 12](12-policy.md) explains when to consider a local policy module.

</details>

**Observed on the course VM.** The initial file was user_tmp_t. Applying the local rule produced httpd_sys_content_t. After changing it to tmp_t, matchpathcon -V exited 1. The dry run printed “Would relabel”; the repair restored httpd_sys_content_t and verification exited 0. After removing the override, restorecon reported no default label for this generated path. The file and directory were removed and the local override list contained no primer entry.

For more on the terms used here, see the [RHEL 10 SELinux guide](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10/pdf/using_selinux/Red_Hat_Enterprise_Linux-10-Using_SELinux-en-US.pdf).
