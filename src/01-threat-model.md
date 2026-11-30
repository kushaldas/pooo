# 1. Threat model and security boundaries

**Goal:** explain what each layer protects, and what it cannot protect.

The attacker begins inside the web application. Our assets are the host's privileged files and services, other applications' data, deployment credentials, and availability. The attacker must not be handed host control through mounts, sockets, or unnecessary privileges.

| Layer | Useful restriction | Remaining exposure |
| --- | --- | --- |
| Dedicated rootless account | Reduces the host authority behind the workload | Account-owned files and credentials are still sensitive |
| User namespaces and non-root UID | Reduces identity and privilege available to the process | Shared kernel is still reachable |
| SELinux type enforcement | Restricts permitted operations on labelled objects | Policy allowances can be broader than the app needs |
| SELinux MCS | Separates private container-labelled data | Does not isolate network peers or shared pod members |
| Capabilities and no-new-privileges | Removes privileged operations and exec-based privilege gain | Ordinary permitted syscalls remain |
| Seccomp | Filters syscall access | Allowed kernel paths may contain vulnerabilities |
| Read-only mounts and rootfs | Reduces tampering and persistence | Memory execution and authorized writes still work |
| Network policy | Reduces reachable targets and exfiltration routes | Allowed destinations can be abused |
| Resource limits | Bounds some denial-of-service effects | Disk, logs, network, and shared-host contention need other controls |
| Separate VM | Adds a separate kernel boundary | Hypervisor and management-plane risks remain |

## Exercise: state the contract

Create a short record with the application owner, allowed inputs, exact readable/writable directories, expected destinations, secrets, and recovery procedure. For the baseline, the only intended content mount is `$HOME/container-lab/site`, read-only; no production secrets are present.

A negative test needs a positive control. “Permission denied” alone does not prove SELinux worked. A file might simply have the wrong UID. “Connection failed” might mean no server was listening. We will collect enough evidence to distinguish these cases.

**Checkpoint:** explain why MCS cannot stop an attacker from using a database password already available to the application.

<details>
<summary>Worked solution: write the baseline contract and assess a stolen password</summary>

1. Start with the course definition. On the **workstation**, read the source from the project root.

```bash
cat examples/quadlet/training-web.container
```

2. A sample contract reads: “Owner: barnbarn. Payload: UID/GID 10001. Clients send HTTP requests through VM loopback port 8080. The app reads site files at /srv/site, writes temporary data in /tmp, and needs no credentials or external destinations. Rebuild the service from the reviewed image and restore site files from backup.” The loopback publish rule covers inbound traffic. Outbound enforcement requires the separate network checks in chapter 9.
3. If a later deployment gives the app a database password, compromised code running as the app can use that password wherever the app can reach the database. MCS can deny reads of another tenant’s files. Database privileges, network reachability and credential revocation determine the consequences of this password’s disclosure.

</details>

<details>
<summary>Trusted computing base and misleading security claims</summary>

The kernel, SELinux implementation and policy, OCI runtime, Podman, namespace helpers, systemd, administrative accounts, image build pipeline, and hypervisor are trusted components. A compromise in one may invalidate a higher-level test.

Avoid statements such as “non-root means safe,” “MCS prevents all escapes,” “noexec stops code execution,” or “a health check proves integrity.” These confuse a narrowly enforced restriction with a complete threat model. For example, an interpreter can read a script from a noexec filesystem and execute its contents; the mount flag only prevents certain direct execution paths.

The training checks are regression checks for configuration and observable policy. Passing them demonstrates those specific restrictions on that package/kernel combination. It is not a penetration test, formal verification, or evidence of immunity to unknown vulnerabilities.

Keep administrative automation outside the compromised application's writable paths. A privileged cron job that executes a script from an application-writable bind mount creates a bridge back into the host, regardless of whether the container itself is rootless.

</details>

<details>
<summary>Draw the data flow</summary>

1. Draw four stops: workstation `127.0.0.1:18080` → SSH → VM `127.0.0.1:8080` → container port 8080. Add a separate arrow from the server to `/srv/site/index.html`.
2. Once the service runs, use the **VM · barnbarn** shell to identify the host source and whether the container can write through that mount.

```bash
podman port training-web
podman inspect training-web --format '{{json .Mounts}}'
ls -l "$HOME/container-lab/site/index.html"
```

3. Find the entry with destination `/srv/site` and check for a read-only mount. The host owner still controls the backing file.


Trace a request from the workstation tunnel to VM loopback, through the port forward to port 8080, then to /srv/site/index.html. Mark who can change that file. The learner acting as barnbarn can edit it on the host. The confined Python process needs only read access.

</details>

## Which user and which kernel?

On the prepared VM as **barnbarn**, with the Python service running:

**VM · barnbarn → container**

```bash
podman exec training-web id -u
```

Example output · exit 0

```text
10001
```

10001 is the running application UID inside the container. Compare it with the workload account’s host UID in chapter 3.

**VM · barnbarn → container**

```bash
podman exec training-web uname -r
```

Example output · exit 0

```text
6.12.0-264.16.1.el10_3.x86_64
```

Record the kernel release seen by this container process. The next command asks the guest OS the same question.

**VM · barnbarn**

```bash
uname -r
```

Example output · exit 0

```text
6.12.0-264.16.1.el10_3.x86_64
```

The matching releases illustrate the shared kernel boundary between this guest and its containers.
