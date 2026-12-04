# Historical validation — superseded course edition

This file preserves AlmaLinux observations. It is not a Debian walkthrough or
evidence for the current course. Use [DEBIAN-RESULTS.md](DEBIAN-RESULTS.md) for
Debian measurements and `src/` for current instructions.

## Fresh AlmaLinux cloud account deployment, 30 November 2026

Connected to the course VM over verified SSH as `almalinux`, UID 1001 and a member of `wheel`. The guest reported AlmaLinux 10.3, x86_64 and enforcing SELinux. Passwordless sudo worked before deployment. The bootstrap used the existing cloud sudo policy. Deployment created `barnbarn`, UID 1002, with a locked password, its own primary group, linger and a rootless store in its own home.

| Exercise | Observed on this VM |
| --- | --- |
| Baseline | Two `just deploy` runs succeeded. `just verify` checked the Python and Go pages on loopback ports 8080 and 8081, both container health checks and the cleanup job. The user manager loaded both root-owned Quadlets from `/etc/containers/systemd/users/1002/`. The age-qualified monitor also passed. |
| Network and images | The internal-network exercise resolved the peer and received its HTTP response over IPv4 and IPv6. The freshness check matched the recorded Debian amd64 manifest to the current registry index and validated both running image IDs. |
| Login chain | `just identity` deployed the proxy, IdP and relying party. `just identity-test` confirmed the execution policy for all three services and all four browser tests passed. |
| Caddy lifecycle | From the administrator checkout, installed the released scripts, applied the Caddy catalog and published two builds under one registry tag. The live guard passed and Caddy returned `ok` on A, B and the restored A. The retirement exercise removed the unit and temporary registry and retained the three labelled datasets. To repeat on this VM, use the resume instructions in chapter 22. |
| Counter lab | The VM's Quadlet generator processed both networks and both service units. The counter application was not started in this replay. |

The following sections are dated records of earlier runs and preserve the logins used at the time.

## Locked barnbarn account and podman2 release lab, 28 November 2026

On the x86_64 AlmaLinux 10.3 course VM, SELinux stayed enforcing throughout. The older workload account already occupied the standard course ports. The tests used a fresh `barnbarn` account, UID/GID 1002, with its own store. Earlier results below retain the account names and IDs actually observed at the time.

| Check | Observed |
| --- | --- |
| Identity and manager | Password status `L`, shell `/usr/sbin/nologin`, only the primary group, `Linger=yes`. The `bb` wrapper reported rootless storage under `/home/barnbarn`. The `mgr` wrapper reached the active user manager. |
| Baseline Python and Go | Rebuilt both images, installed root-owned source Quadlets for UID 1002 and ran the workload installer twice. Both pages, container health checks and the cleanup job passed. The test copy used host ports 28080/28081 to coexist with the original services. Resetting these two test services returned both load states to `not-found`. |
| Chapters 20 and 21 | The installed Quadlet generator produced all eight service and network units from the current sources. This run did not replay the counter workload or browser login chain. |
| Manual catalog | Installed the released helpers, boot service and Caddy CIL; activated the single-record catalog. The source was `/etc/containers/systemd/users/1002/course-caddy.container`. The loopback HTTP check returned `ok`. Repeating check and apply preserved the running container ID. |
| Execution policy | BusyBox `true` succeeded in the ordinary image. The confined service ran `caddy version` and denied the same BusyBox invocation. Audit recorded file `entrypoint`, source `sunet_podman2_caddy_t`, target `container_file_t`, matching categories `c820,c821` and `permissive=0`. |
| Same tag and rollback | Published A, B and A to the disposable loopback registry. The image IDs began `5813f7eb9b94`, `314329c26770`, `5813f7eb9b94`. Each change recreated Caddy at the same executable pathname. The root-owned mode 0555 file kept its executable type, its image-ID attribute matched the running image, the live guard passed, and all three HTTP responses were `ok`. |
| Retirement and resumption | Removing the single course record retired the unit and kept the three labelled dataset directories. Removed the loopback registry and its configuration, restored the original Caddy catalog, ran apply and boot verification, and checked the live service. The final service listens on 127.0.0.1:18082. The VM was not rebooted. |

## Remote x86_64 lab · 22 November 2026

SSH connected with strict host-key checking as `alma@192.168.122.29`. The guest reported AlmaLinux 10.3, kernel `6.12.0-264.16.1.el10_3.x86_64`, six logical CPUs, cgroup v2 and SELinux Enforcing. Podman 6.1.4 used Netavark and crun 1.30.1. Auditd and firewalld were active. A fresh noninteractive sudo check worked for alma. The dedicated non-sudo workload account was labweb, UID 1001.

| Exercise | Observed on this machine |
| --- | --- |
| Baseline deployment | Repeated deployment served the expected Python and Go pages on VM loopback 8080 and 8081. Both health checks, the age-qualified monitor, image freshness and the cleanup freshness check passed. Labweb could read its own persistent unit journal. |
| Runtime controls | Both payloads reported UID 10001, zero effective capabilities, NoNewPrivs 1 and Seccomp 2. Their cgroups reported CPU quota `50000 100000`, memory 268435456 bytes and 64 PIDs. |
| Isolation | The private mount owner read the canary. A second container with the same image and UID received permission denied on the unchanged mount. The internal network test resolved its peer and read its health endpoint over both IPv4 and IPv6. |
| Chapter 19 | The Python-only domain received EACCES starting the pager. Event 1481 identified `ch19_python_t` to `ch19_less_exec_t`, file `execute_no_trans`, permissive=0. The pager domain ran the same program. |
| Chapter 20 | The Python and Redis Quadlets started and served the counter page showing zero. The scratch Rust image built natively. Its confined process served the Debian release information at `/getos` in its private network namespace. The temporary policy modules and fixtures were removed. |
| Chapter 21 | Django, Tunnelbana and Flask ran under labweb as UID/GID 10001 on read-only roots, with separate MCS pairs. The three HTTPS listeners bound to VM loopback ports 18444, 18443 and 18445 respectively. The repeated install retained the learner account. |
| Browser acceptance | Four Playwright tests passed. They checked discovery and public keys, IdP and SP metadata, a real SAML login and OIDC callback, the signed-in subject and email, RP logout, wrong-password rejection and rejection of an unsolicited callback. The interactive launcher also opened the RP sign-in page using the lab CA in an isolated Chrome profile. |
| Proxy confinement | The ordinary container domain printed the image pager’s version. In the running proxy audit event 3494 denied `entrypoint` on `/usr/bin/less` from `ch21_tunnelbana_t` to `container_file_t`, both at `s0:c142,c570`, class file, permissive=0. The proxy continued serving login traffic. |

### Chapter 21 executable allowlists on the remote host

The original replay above used a dedicated proxy domain. The updated deployment gives the IdP and RP separate domains as well. In the ordinary container domain, the same `/usr/bin/id -u` operation printed `10001` in all three service images. Under the deployed Quadlets it failed in all three. The loaded policy’s expanded regular-file entrypoint grants contained exactly one executable type per service. Only the IdP had an in-domain `execute_no_trans` grant, restricted to its own interpreter. The checks found no process transition or dynamic transition grants for these domains.

| Live control | Observed result |
| --- | --- |
| Runtime starting `id` | AVC events 5483 (proxy), 5486 (IdP) and 5489 (RP) denied `entrypoint` for `/usr/bin/id` with target type `container_file_t`. |
| Python starting `id` | Events 5487 (IdP) and 5492 (RP) denied `execute_no_trans` for the same utility. |
| Python starting Python | The IdP started its own interpreter. Event 5493 denied the RP the same operation on its labelled interpreter, `ch21_rp_exec_t:s0`. All listed AVCs had class `file` and `permissive=0`. |
| Application behavior | The Django supervisor, recovery worker and Gunicorn workers ran. After the execution checks, all four Playwright tests passed under the new domains, including the SAML-to-OIDC login. |

The upstream pulls resolved to `docker.io/kushaldas/django-idp@sha256:daa2caefe3553026c0ffb60e36c25b7d574dbdadcce2deb63c223212ec3bc8b9` and `docker.sunet.se/tunnelbana@sha256:1c24a8f03abaa90c2e3adc713ae181ca23916ef8d82ba41f4eea0266ba80af7f`. The Flask RP was built locally from its uv lockfile.

This replay covered the checks above. Reboot persistence, external NRPE delivery, production ingress and a command-by-command replay of every historical diagnostic remain outside this evidence.

## Historical evidence from the previous aarch64 VM

The entries below were collected on the earlier Vagrant guest.

### Observed environment · 18 November 2026 UTC

Strict host-key SSH authenticated as vagrant. The guest reported AlmaLinux 10.3, aarch64, QEMU, two vCPUs, 3.8 GiB RAM, XFS root on a 60 GiB filesystem and cgroup v2. SELinux was enforcing the targeted policy. The running kernel was 6.12.0-55.40.1.el10_0.aarch64. The installed default boot kernel was 6.12.0-264.16.1.el10_3.aarch64.

| Component | Observed |
| --- | --- |
| Engine | Podman 6.1.1, crun 1.30.1, conmon 2.2.1, systemd 257 |
| Policy | container-selinux 2.250.0-1.el10; selinux-policy-targeted 42.1.27-2.el10_3.2 |
| Workload account | labweb UID/GID 1001, no sudo, linger enabled. Inside ID 0 mapped to 1001; IDs 1–65536 began at host ID 589824. |
| Networking | Rootless, Netavark, pasta. Firewalld and auditd active. |
| Build inputs | Debian 13 base digest sha256:9c6e381421d0f48d1b8133e573f33c185ee16cbf505eda9c4a8a4791b25ea8a6. The containers reported Debian 13.7. Python reported 3.13.5. |
| Go compiler | Official go1.27.4.linux-arm64.tar.gz checksum passed. A fresh vagrant login shell found /home/vagrant/.local/bin/go and printed go version go1.27.4 linux/arm64. |
| Built images | Python 2e45d21bb85bea5c9b74e693ed4dcd7b418c3394626b1890d704747de060bfe4; Go 0caea76dbd209cc7e2ba13f156422e8ef40e3f6bc07471c6b0636f43fa81a1d4. IDs identify this particular build. |

### What ran and what the VM returned

| Exercise | Actual result |
| --- | --- |
| Primer | Deliberate tmp_t label mismatch returned 1; preview and repair succeeded; verification returned 0. The local file-context override was removed. |
| SELinux policy query | sesearch returned a file read allowance through svirt_sandbox_domain. The SSH example returned a process transition into sshd_t. |
| Python and Go | VM loopback ports 8080 and 8081 returned their distinct greeting pages. Both health checks succeeded. Stopping Go produced curl exit 7 on 8081 while Python continued serving. Restarting restored Go. |
| Rootless controls | Both apps ran as UID/GID 10001, in container_t with separate private categories. CapEff was zero, NoNewPrivs was 1, Seccomp was 2. |
| Filesystem | Python writes to /app and /srv/site failed with “Read-only file system” and exit 1. The same payload created and removed scratch files in /tmp. |
| MCS experiment | First run: owner c241,c271 read the canary; other c102,c135 received “Permission denied”, exit 1; the matching-level reader succeeded. The replay used fresh category pairs with the same outcomes. |
| Audit attribution | No matching AVC in the active audit log from ausearch. auditctl reported enabled=1, lost=0. The controlled reads were observed; the AVC evidence gate remains open. |
| Data and secrets | Writable mapped volume returned “fake record”; a fake 0400 mounted token returned “readable: True”. Both temporary fixtures were removed. |
| Resource controls | Both apps returned cpu.max = 50000 100000, memory.max = 268435456, pids.max = 64. |
| Control plane | Socket path checks passed inside the payload. labweb's podman.socket was disabled (exit 1) and inactive (exit 3). A later systemctl --user --failed showed zero failed units. |
| Health remediation | Six failures inside the startup grace period left the streak at zero. After grace, six failed checks yielded FailingStreak=6. The operator helper recreated Python; the container ID changed, /healthz returned ok and verify passed. |
| Recovery | Backup restored into a second directory; both index.html and healthz passed cmp. A confined reader read the restored greeting. The image-pair rollback recipe restarted both services successfully. Reverting incompatible schema changes or rolling back a different unit configuration was outside this exercise. |
| Networking | SSH forwards from the workstation returned both greetings. Direct attempts at the VM address on ports 8080 and 8081 both failed with curl exit 7. The internal network resolved peer over IPv4 and IPv6 and served HTTP over both, with no IPv4 default route. A separate bridge used 10.203.19.2 and fd72:bf1a:31::2 and had an IPv4 default route. |
| Monitoring | The startup checks returned CRITICAL at 1 second, WARNING at 70 seconds and OK at 168 seconds. A 26-hour-old cleanup success returned warning (1); 50 hours returned critical (2). The fixture timestamp was restored. |
| Maintenance | just deploy succeeded repeatedly. just update-runtime refreshed the distribution repositories and returned “Nothing to do”. just freshness matched the registry base digest. The cleanup oneshot returned Result=success and ExecMainStatus=0. The timer listed its next run; the dry run had no eligible images. |
| Journal and NRPE | Admin could read records filtered to UID 1001 and each unit. Journal usage was 16.5 MiB. The sudoers fragment passed visudo -cf. The guest lacked the NRPE include directory and daemon; an external NRPE transaction remains untested. |

### Failures that changed the instructions

- An early remote build returned “no FROM statement found”. Another nested login-shell command expanded the app variable before the build and selected examples//Dockerfile. The deployed script runs in labweb’s shell, passes the explicit Dockerfile path, and successfully built both images from the recorded digest.
- An immediate request occasionally returned connection refused or connection reset after systemd started a unit. The bounded HTTP helper retries real requests. The final checks compared response bytes with each service’s own index.
- The initial Python image ignored the ordinary stop signal as PID 1, and Podman resorted to SIGKILL after ten seconds. The delivered Dockerfile uses SIGINT. Stop and start succeeded with the rebuilt image.
- The user journal on this VM was volatile. journalctl --user reported insufficient permissions. The admin-side journal filter worked without adding labweb to a privileged group.
- Podman’s formatted StartedAt timestamp included both +0000 and UTC, which the original date parser rejected. The monitor now requests the Unix timestamp from Podman; all three uptime bands were exercised.
- A scripted SSH replay originally fed commands through stdin; a tool consumed later input. Replaying from a file with separate command stdin produced the chapter ledger.
- Starting a one-shot container added one kernel warning about inconsistent cgroup2 mount security settings. An exec and a health check each added zero in the same experiment. See chapter 16 for the measured versions and diagnostic commands.

### Coverage boundaries

The chapter walkthroughs and validation/COMMANDS.md contain 263 executed command examples from the 18 November replay, including administrative, workload, and workstation commands. Long outputs are excerpted. The DNF inventory used check-upgrade and reported a newer installed security kernel than the running kernel. The VM was already provisioned when the justfile was exercised; a fresh guest install is unverified. A full OS upgrade, reboot into the newer kernel, external production DNS/NAT/PMTU, central log forwarding, end-to-end NRPE, secret rotation and deletion of genuinely expired images were not validated. The internal DNS test does not measure upstream resolver reachability. Journald’s configured limits were inspected without filling the guest disk. The SUNET review used clean revision a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5.

### Chapter 3 user manager · 21 November 2026 UTC

On AlmaLinux 10.3, labweb had UID 1001, linger enabled, runtime path /run/user/1001 and an active user manager. With both session variables unset in a labweb shell, systemctl --user status reported the missing bus address and runtime directory. After exporting the runtime path and its Unix bus address, the socket check passed and the same status query exited 0 with state running and zero failed units.

### Chapter 3 rootless engine inventory · 21 November 2026 UTC

The local Podman 6.1.1 engine queried as labweb reported rootless operation, SELinux and seccomp enabled, and CPU, memory and PID controllers under cgroup v2. Its store contained twelve images and zero containers. Chapter 3 includes the annotated output of that query. No running workload label was available from this capture.

### Chapter 19 direct executable allowlists · 21 November 2026 UTC

AlmaLinux 10.3 aarch64 reported Enforcing. All three derived images built in labweb’s rootless store. The two original images each ran /usr/bin/id -u as 10001. In the restricted variants the Python HTTP page matched, the static Go healthcheck returned 0, and less 668-1 displayed the private test page. All three direct attempts to start /usr/bin/id returned “Permission denied”, exit 1. All three probes ran in container_t with different private category pairs. These tests exercised direct execution under the lab UID. They did not measure arbitrary code execution, the interactive pager UI or amd64 behavior.

### Chapter 19 SELinux type-enforcement replay · 22 November 2026 session

The guest was enforcing with libsepol 3.11 and container-selinux 2.250.0. The temporary ch19_exec module loaded at priority 400. Administrator-owned Python, Go and less copies were all mode 0755 and had distinct executable file types. The Python and pager domains served HTTP on private loopback; the Go domain passed its built-in health check. All three refused the image’s id executable, which succeeded as UID 10001 in the standard control. In the Python-only domain, Python received EACCES launching /opt/less; Python in the pager domain launched the same binary successfully. Direct less in the pager domain printed Debian 13.7. Audit serial 1418 in the active log recorded execute_no_trans, path /opt/less, source ch19_python_t:s0:c865,c880, target ch19_less_exec_t:s0, tclass=file, permissive=0. The temporary containers, fixture files, pager tag and module were removed; the final module listing had no ch19_exec entry and getenforce returned Enforcing.

### Chapter 20 policy authoring and Redis counter · 22 November 2026

The independent ch20_counter CIL module compiled and loaded at priority 400 on enforcing AlmaLinux 10.3 aarch64. The Python probe ran as UID 10001 in ch20_python_t. Its child launch of mode-0755 /usr/bin/id failed; audit serial 2026 identified execute_no_trans on container_file_t with matching private categories and permissive=0. The labelled Go binary passed its HTTP healthcheck in ch20_go_t and id was refused. Both Redis counter Quadlets and both network units generated. Python published only 127.0.0.1:18082; Redis had no host port mapping and ran in ch20_redis_t. The ACL refused GET on another key, the database domain refused id, and an invalid form returned HTTP 403. Over an SSH tunnel, Chrome displayed 0 → 1 after clicking, 1 after refresh, then 2 after clicking again. The web build used Debian python3-redis 6.1.0-2 and the Redis tag resolved to docker.io/library/redis@sha256:2e3eb11462c4e3759e6972678dd051d150ff54b1e60714b3c33b701260172a90. Cleanup removed the chapter containers, installed Quadlets, networks, secrets, test image tags, labelled fixture directory and module. The final module listing contained no ch20_counter entry and getenforce returned Enforcing.

### Historical Chapter 20 run with the earlier edited application · 22 November 2026

On enforcing AlmaLinux 10.3 aarch64 with Podman 6.1.1, the rootless Rust service started in `vb20_t:s0:c879,c956` on a loopback-only network namespace. The final locked build produced the same image ID as the running container. The image included Debian's coreutils date binary. Through the HTTP handler it returned a UTC date, and `/getos` returned Debian 13. POST, GET, overwrite and reread returned the expected contents. The new note carried `vb20_work_t` and the service's MCS categories.

| Test | Observed result in this run |
| --- | --- |
| Request `/exec/id` | HTTP 403 from the handler before any child launch. |
| Read `/etc/security.txt` | HTTP 403. Audit event 2630 denied `read` on `container_file_t:s0:c879,c956`. |
| Overwrite the same-owner control on writable tmpfs | HTTP 403. Event 2637 denied `write` on `vb20_release_t:s0:c879,c956`. The control still contained `reference`. |
| Change only the date copy's type to `vb20_server_t:s0`, then request `/exec/date` | HTTP 500. Event 2656 denied `execute_no_trans` on `/opt/vb/date`. Restoring `vb20_date_t` restored successful date output. |

All three AVCs identified source `vb20_t`, class `file` and `permissive=0`. The installed CIL matched the supplied source on export. Cleanup removed the running container, final image tag, private tmpfs, labeled bundle and priority-400 module. The final enforcement check returned `Enforcing`. The builder image and build cache can remain in the rootless store. This replay covered aarch64.

For the chapter 20 before-policy comparison, the same teaching application ran under the standard `container_t` domain with enforcing SELinux, no network peer and a private 8 MiB tmpfs. The date route returned UTC and the security.txt route returned the image marker. Two successful POSTs followed by a GET returned `changed`; the file was mode 0600 and carried `container_file_t` with the process’s categories. The fixed Rust handler returned HTTP 403 for the unapproved command. The temporary comparison container and its test image tag were removed. The custom-domain AVCs above come from the separate confined run.


### Chapter 20 with the unmodified upstream Verybad application · 22 November 2026

The Rust source matched upstream commit `61c045b9d95cac084b59f56a2477fa98239bd43f` byte for byte. Its SHA-256 was `2b4aec070d6fc38c3253a3159e2d36be0abc9873f43e636284acc0fadfaea7cb`. Both runs used the same rootless image on enforcing AlmaLinux 10.3 aarch64. Both had only a loopback listener in their private network namespace.

Under the standard `container_t` domain, the original HTTP handler launched both Debian date and the separate date-control copy. The marker read and reference-file overwrite succeeded. Under `vb20_t:s0:c748,c974`, the bare date request and the request with the `-u` argument succeeded. Both binaries had identical SHA-256 hashes and mode 0555. The approved file carried `vb20_date_t`. Reading Debian's os-release and creating, reading and overwriting an ordinary note still succeeded.

| Request to the original handler | Confined result and matching enforcing file AVC |
| --- | --- |
| Launch the date-control copy | HTTP 500, event 3863 denied `execute` on `container_file_t`. |
| Read the security.txt marker | HTTP 500, event 3870 denied `read` on `container_file_t`. |
| Overwrite the protected reference file | HTTP 500, event 3877 denied `write` on `vb20_release_t`. A subsequent read still returned `reference`. |
| Launch the approved date after temporarily changing only its type to `vb20_server_t` | HTTP 500, event 3896 denied `execute_no_trans`. Restoring `vb20_date_t` restored successful date output. |

All four records identified `vb20_t` as the source domain and `permissive=0`. The original request handler's panic on a failed system call explains the HTTP 500 responses.

Cleanup removed the comparison and confined containers, the lab image tag, the private work tmpfs, labeled fixtures and the priority-400 module. The VM reported Enforcing afterward.

### Chapter 20 direct labels in a private root filesystem · 22 November 2026

On enforcing AlmaLinux 10.3 aarch64, a disposable stopped container's ordinary rootless overlay showed a mount-wide `container_file_t` label. An attempted per-file relabel on a newly created scratch file there returned “Operation not supported”. The chapter now exports the small course image once into a private filesystem and starts the confined workload with Podman 6.1.1 `--rootfs`. The Dockerfile puts the Debian date binary directly at `/usr/bin/date`. Verybad's source still matches upstream revision `61c045b`.

A fresh setup assigned category pair `c176,c789`. Device and inode `64515:104987793` identified both the administrator's `rootfs/usr/bin/date` and the live container's `/usr/bin/date`, both labeled `vb20_date_t`. The host date was a different inode, type `bin_t`, and passed `matchpathcon -V`. The service returned the date with and without `-u`, returned Debian OS data, and created, overwrote and read back a note. The standard container domain also launched the date-control copy. In the custom domain the two executables were Unix mode 0755 and the following AVCs had `permissive=0`.

| Audit event | Operation denied |
| --- | --- |
| 4962 | `execute` on the ordinary `date-control` file |
| 4969 | `read` on the ordinary `security.txt` file |
| 4976 | `write` on the protected reference file on writable tmpfs |
| 5001 | `execute_no_trans` on `/usr/bin/date` after a deliberate type change to `vb20_server_t` |

Restoring the date type restored successful date output. The old copied-bundle results above describe the earlier layout.

The two temporary containers, image tag, private root filesystem, work tmpfs and exported-and-compared test module were removed. The final module listing had no vb20 entry and the VM remained enforcing.

### Chapter 21 · Tunnelbana native ARM build and OIDC discovery · 22 November 2026

On enforcing AlmaLinux 10.3 aarch64, Podman 6.1.1 built the upstream Dockerfile as `labweb` from revision `6b79b5fb61bd624efb19b127a6a3d0102ee1a271`. The first build context omitted the logo embedded by Rust and failed at compile time. Adding the tracked `assets/` directory and rebuilding produced `localhost/ch21-tunnelbana:6b79b5f` for `linux/arm64`, image ID `46dad6cce589d22c5c720d7b16a098b84f48925d35a54355cc3844ec9fc85eb8`. Podman reported omitting the Dockerfile HEALTHCHECK in its default OCI format. The extracted executable and root-owned labeled copy had SHA-256 `78910d4299a912575027faa17276fb1d79d494fb168c3310301a73deddfc6d11`.

| VM check | Observed result |
| --- | --- |
| Same image under standard container policy | `/usr/bin/less --version` printed `less 668`. |
| Effective custom policy | A single entrypoint target, `ch21_tunnelbana_exec_t`. The `execute_no_trans` query returned no allow rules. |
| Private config and server | The server ran as `ch21_tunnelbana_t:s0:c134,c315` and the config had `container_file_t:s0:c134,c315`. Podman listed no published port. |
| External HTTP checks in the private network namespace | Health returned `{"status":"ok"}`. Discovery returned issuer `https://proxy.example.invalid/OIDC` and its `/jwks` URI. The JWKS contained the EC public key with ID `ch21-lab` and no private `d` field. |
| Pager launch under the custom policy | Podman exec returned permission denied. Audit event 5613 recorded `crun`, `/usr/bin/less`, source `ch21_tunnelbana_t`, target `container_file_t`, matching categories, class `file`, denied `entrypoint` and `permissive=0`. The HTTP checks succeeded again afterward. |

Cleanup removed the test container, both disposable secrets, config copy, extracted binary and administrator-owned bundle. The exported priority-400 module matched the course file and was removed. A final inventory confirmed the native image was still available and the VM remained enforcing. The build sources remain under `/home/labweb/ch21-tunnelbana/source`. This run covered local discovery and public-key publication. Upstream sign-in, token issuance, TLS and Python plugins were outside the exercise.
