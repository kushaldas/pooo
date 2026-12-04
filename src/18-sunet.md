# 18. SUNET dockerhost2 to Podman and SELinux

**Goal:** preserve the operational capabilities you use from SUNET while adding explicit container confinement and testing the changed boundaries.

[Chapter 22](22-podman2-by-hand.md) runs the released SUNET podman2 scripts by hand on Debian. [Chapter 23](23-podman2-updates.md) tests the resulting policy and follows a same-tag update and rollback through the running container.

This chapter is based on the user-provided local checkout `../puppet-sunet`, commit **`a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5`**, inspected on 2026-11-18 with a clean working tree. The original requested [remote manifest](https://github.com/SUNET/puppet-sunet/blob/testing/manifests/dockerhost2.pp) could not be retrieved, so this is a comparison against that **local revision**, not an assertion about the current remote branch. The checkout was read, not modified.

The source manages a Debian/Ubuntu Docker host, including the Debian family used here. Its behavior is spread across the manifest, templates, monitoring scripts, and Compose wrappers. Merely replacing `docker` with `podman` would miss important operational behavior.

## Source map

Each entry links to the reviewed revision. The IDs also identify the source behind each row in the feature matrix.

<ol class="source-map">
<li><strong>S1 · Parameters, packages, files, optional NAT, NRPE integration, cleanup</strong><br><a href="https://github.com/SUNET/puppet-sunet/blob/a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5/manifests/dockerhost2.pp"><code>manifests/dockerhost2.pp</code></a></li>
<li><strong>S2 · Docker daemon networking, address pools, DNS, IPv6, logging</strong><br><a href="https://github.com/SUNET/puppet-sunet/blob/a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5/templates/dockerhost/daemon2.json.erb"><code>templates/dockerhost/daemon2.json.erb</code></a></li>
<li><strong>S3 · IPv4/IPv6 masquerade, forwarding, ICMP</strong><br><a href="https://github.com/SUNET/puppet-sunet/blob/a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5/templates/dockerhost/200-dockerhost2_nftables.nft.erb"><code>templates/dockerhost/200-dockerhost2_nftables.nft.erb</code></a></li>
<li><strong>S4 · Repository/key setup, low pin priority, explicit upgrade helper</strong><br><a href="https://github.com/SUNET/puppet-sunet/blob/a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5/manifests/apt/repo_docker.pp"><code>manifests/apt/repo_docker.pp</code></a>, <a href="https://github.com/SUNET/puppet-sunet/blob/a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5/files/docker/docker-upgrade"><code>files/docker/docker-upgrade</code></a></li>
<li><strong>S5 · Expected containers, health, uptime, run-once jobs</strong><br><a href="https://github.com/SUNET/puppet-sunet/blob/a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5/templates/dockerhost/check_docker_containers.erb"><code>templates/dockerhost/check_docker_containers.erb</code></a></li>
<li><strong>S6 · NRPE command and narrow sudo entry</strong><br><a href="https://github.com/SUNET/puppet-sunet/blob/a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5/templates/dockerhost/nagios_nrpe_checks.erb"><code>templates/dockerhost/nagios_nrpe_checks.erb</code></a>, <a href="https://github.com/SUNET/puppet-sunet/blob/a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5/templates/dockerhost/etc_sudoers.d_nrpe_dockerhost_checks.erb"><code>templates/dockerhost/etc_sudoers.d_nrpe_dockerhost_checks.erb</code></a></li>
<li><strong>S7 · Restart helper using health failing streak</strong><br><a href="https://github.com/SUNET/puppet-sunet/blob/a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5/templates/dockerhost/restart_unhealthy_containers.erb"><code>templates/dockerhost/restart_unhealthy_containers.erb</code></a></li>
<li><strong>S8 · Pull/check running-image freshness</strong><br><a href="https://github.com/SUNET/puppet-sunet/blob/a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5/templates/dockerhost/check_for_updated_docker_image.erb"><code>templates/dockerhost/check_for_updated_docker_image.erb</code></a></li>
<li><strong>S9 · Scheduled cleanup wrapper and freshness criteria</strong><br><a href="https://github.com/SUNET/puppet-sunet/blob/a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5/manifests/scriptherder/cronjob.pp"><code>manifests/scriptherder/cronjob.pp</code></a></li>
<li><strong>S10 · Compose deployment and systemd lifecycle</strong><br><a href="https://github.com/SUNET/puppet-sunet/blob/a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5/manifests/docker_compose.pp"><code>manifests/docker_compose.pp</code></a>, <a href="https://github.com/SUNET/puppet-sunet/blob/a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5/manifests/docker_compose_service.pp"><code>manifests/docker_compose_service.pp</code></a>, <a href="https://github.com/SUNET/puppet-sunet/blob/a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5/templates/dockerhost/compose2.service.erb"><code>templates/dockerhost/compose2.service.erb</code></a></li>
<li><strong>S11 · Inventory fact selecting dockerhost2 behavior</strong><br><a href="https://github.com/SUNET/puppet-sunet/blob/a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5/facts.d/sunet_dockerhost2.py"><code>facts.d/sunet_dockerhost2.py</code></a></li>
<li><strong>S12 · dockerhost2 exposure branch versus legacy DNAT path</strong><br><a href="https://github.com/SUNET/puppet-sunet/blob/a522ef072b2c3c1bfeb7a5b8f83a8be055d3a7a5/manifests/nftables/docker_expose.pp"><code>manifests/nftables/docker_expose.pp</code></a></li>
</ol>

The surrounding Puppet catalog, Hiera overrides, external modules, firewall base chains, and deployed workload configurations were not exhaustively audited. Defaults and observed template behavior below must not be mistaken for the effective configuration of every SUNET machine.

## Host-level feature mapping

The coverage column names the delivered implementation or the remaining site dependency. Chapter 16 records the observed outcomes.

| SUNET behavior at the reviewed revision | Podman/Debian equivalent | Security or compatibility decision | Coverage |
| --- | --- | --- | --- |
| Docker package/version, Compose plugin/version, stable/edge/test repository parameters (S1/S4) | Versioned SUNET Podman/Quadlet Debian packages distributed through the podman organization’s signed APT repository | Record exact Debian package versions and validate a selected candidate before promotion | Chapter 2 and just facts |
| Apt repository priority 1 and explicit `docker-upgrade` helper (S4) | Explicit host package maintenance window and recorded APT transaction for an explicitly selected candidate | Preserve intentional upgrades without copying apt pin semantics | just update-runtime |
| jq and Python YAML dependencies for helpers (S1) | Dependencies follow rewritten monitoring tools | Quadlet itself does not require Compose YAML parsing | Dependencies installed by setup-vm.sh |
| Removal of old Docker systemd overrides and `/etc/default/docker` (S1) | Migration inventory and targeted retirement of old units/configuration | Never delete legacy files on a live source host before rollback is secured | Fresh Debian VM; no Docker assets to retire |
| Docker's own iptables/ip6tables and masquerade disabled (S2) | Choose one supported network/firewall ownership model for Podman | Do not transplant disabled Docker networking flags or flush Netavark rules | Netavark and pasta; host firewall remains administrator-owned |
| Optional NAT; Docker IP forwarding follows `nat` (S1/S2) | Explicit routed versus NAT design for actual VM topology | Rootless baseline uses its helper; no promised bridge-level equivalence | Internal and bridge lab profiles; upstream routing is site-owned |
| Configurable IPv4 pool, default `172.16.0.0/12`, `/24` allocations (S1/S2) | Explicit reviewed Podman networks or managed address pools | Avoid overlap with LAN/VPN; do not copy this broad range automatically | LAB_IPV4_CIDR and LAB_IPV6_CIDR |
| Optional DNS override (S1/S2) | Per-container/network DNS configuration | Validate DNS and direct-IP egress separately; resolver configuration is not filtering | LAB_DNS and dual-stack service discovery |
| IPv6 enabled by default, configurable fixed CIDR, bridge IPv6 option (S1/S2) | Deliberate IPv6 network configuration and ingress/egress rules | Baseline publishes IPv4 loopback only; dual-stack parity must be tested | just network; production ingress requires addresses |
| nftables IPv4/IPv6 masquerade for Docker bridges (S3) | Supported Podman backend NAT or an explicitly managed routed boundary | Template uses fixed `172.16.0.0/12` and `fd00::/8`; do not assume overrides automatically alter it | Rootless bridge variant; external NAT parity unmeasured |
| Established and Docker-origin forwarding plus ICMP/ICMPv6 rules (S3) | Preserve needed connectivity and path-MTU behavior; restrict unneeded egress | Existing Docker-origin forwarding is broader than our desired egress contract | Backend-managed rules; site ICMP/PMTU policy requires real peers |
| json-file logging with `max-size=10k`, `max-file=3`; old logrotate file removed (S1/S2) | Baseline journald, with host retention and forwarding configured separately | Journald is not equivalent to per-container three-file retention; define disk budget | Installed journal budget; remote sink requires a collector |
| Conditional NRPE installation when fact says available (S1/S6) | Monitor user services and containers through a narrow collector | A rootful Podman command cannot see every rootless user's store | Conditional fixed NRPE check shipped |
| Expected-container discovery from systemd/Compose metadata (S5/S10) | Explicit expected Quadlet/service inventory per account | Do not parse only `/etc/systemd/system`; user-generated units live elsewhere | Two named units in lab-ops.sh |
| Running/health checks; runtime thresholds 120s OK, 60s warning boundary (S5) | Separate service, container-health, startup-age and request checks | Preserve state semantics, not just process existence | just monitor |
| `run_once` label: evaluate exited job's exit code (S5) | Explicit oneshot job result and completion freshness | A successful job need not be continuously running | Oneshot result and recorded success time |
| Unhealthy helper restarts when failing streak exceeds 5 (S7) | Tested `HealthOnFailure=kill` plus systemd restart limits, or dedicated remediation timer | Helper installation is not evidence that S1 schedules it; baseline alerts only | just remediate |
| Update checker pulls tags and compares running image IDs (S8) | Controlled image freshness check or opt-in auto-update workflow | Original check mutates local image storage; a status command is not always read-only | just freshness |
| Daily socket-mounted custodian cleanup, excluding selected release tags, max age 24h (S1) | Per-account native cleanup timer with explicit retention inventory | No cleanup container gets the engine socket; plain prune is not equivalent | Daily per-user timer and cleanup-plan |
| Cleanup monitoring: successful result within 25h OK / 49h warning (S1/S9) | Timer result plus independent last-success-age monitoring | Timer enabled does not mean cleanup has succeeded recently | just verify and just monitor |
| dockerhost2 fact derived from Cosmos host/class inventory (S11) | Explicit platform/backend fact in configuration management | Do not pretend a Podman host is a Docker host to reuse incompatible branches | just facts |
| `docker_expose` dockerhost2 branch removes legacy DNAT file and invokes firewall allow (S12) | Application publishing plus explicit allowed-source policy | Do not copy the legacy `to_docker` topology into this design | Loopback publish plus SSH; no external firewall allow needed |

## Translate the Compose service model

The reviewed `compose2.service.erb` binds the workload to `docker.service`, uses root's home for registry authentication, optionally pulls at start, starts Compose with force-recreation, stops with Compose down, and supports aliases and extra service settings. The wrapper manages service state and restricted configuration files.

For a Podman migration:

1. Inventory every Compose service, image, volume, secret, port, network, dependency, health check, one-shot task, and restart policy.
2. Assign a dedicated host account per trust domain. Decide which workloads genuinely need a shared pod; pod sharing also changes isolation and labels.
3. Create `.container`, `.network`, and where useful `.volume` inputs. Build and pre-pull images as the owning account; root's registry authentication and storage do not automatically apply.
4. Replace daemon ordering with explicit workload dependencies. `After=database.service` orders startup but does not prove database readiness. Use retries or a tested readiness mechanism.
5. Use `[Install]` relationships and linger for rootless boot operation. Review aliases and all inherited service extras individually; never blindly copy Docker-specific unit settings.
6. Keep declarative source outside application-writable mounts. A configuration manager may own rootless Quadlets under the documented per-UID administrative search path; a user-owned file is appropriate for learning but does not protect against compromise of that user account.
7. Validate stop/start and rollback behavior. Compose `down` and stopping one Quadlet do not have identical network/volume cleanup semantics.

A multi-container application should first migrate one service and its necessary network/data dependencies. Do not convert unrelated tenants into a single pod merely to reproduce Compose grouping.

<details>
<summary>Monitoring parity without a privileged container-engine socket</summary>

Define an expected inventory containing account, unit name, container name, service/job mode, startup grace, health requirement, and last successful completion age. Run a narrowly scoped collector in each owning account; combine its output with an external HTTP check and host audit/availability signals.

For a continuously running service, check `systemctl --user is-active`, the expected container's running state, health status when configured, and startup age. For jobs, inspect successful completion and freshness. Treat “no expected inventory” or unreadable engine state as UNKNOWN, not OK. Preserve Nagios exit codes 0/1/2/3 if integrating with NRPE.

If NRPE needs privilege to query another account, use an administrator-owned fixed wrapper with fixed targets and reviewed arguments. Do not grant arbitrary `sudo podman`, arbitrary shell, or a writable script executed as root. Ensure the collector cannot become a management API. A malicious app could forge application-level metrics, so collect status independently and protect the collector/configuration from app writes.

The source health helper's threshold is a failing streak greater than five. Podman retries plus failure action have different timing and state semantics. If exact behavior matters, write down the intended number of failures, probe period, restart backoff, and alert threshold, then measure those behaviors; do not equate similar parameter names.

</details>

<details>
<summary>Cleanup parity and retention safety</summary>

The SUNET cleanup command delegates to a custodian image with the Docker socket mounted and excludes `latest`, `staging`, `stable`, `*-staging`, and `*-production` image tags, with a 24-hour image-age setting. The external custodian implementation itself was not inspected; these are observed command arguments, not a claim about every internal selection rule.

Replace that operational goal with a host-installed per-account program and systemd timer. The program should enumerate candidates, retain all running-image IDs, deployed digests, rollback images, and explicitly protected release references, then report a dry-run plan before removing a selected image. Preserve tag-to-image relationships: several tags can refer to one image ID. Respect concurrent deployments and fail safely if the expected inventory cannot be read.

A native `podman image prune` does not reproduce the custodian's wildcard tag exclusions and age rules by itself. Never use `podman system prune --volumes` as a daily substitute. Volumes contain application data, and unused does not mean disposable.

After candidate selection is reviewed and tested, schedule the program as `Type=oneshot` under the owning user's manager with a daily timer and `Persistent=true`. Add bounded execution time and jitter if appropriate. Record the exit status and timestamp of the last successful run outside the application mounts. Alert on failure and on stale success, matching the 25/49-hour windows only if those remain your operational requirement. Test a deliberately failed run and a missed schedule.

The worked deployment installs this scoped timer. For a production rollout, first review the dry-run plan and protected image inventory.

</details>

## Add the SELinux controls explicitly

The reviewed dockerhost2 manifest/templates do not configure this course's SELinux MCS baseline. That observation is about these files, not a claim that all SUNET workloads lack security controls.

| New requirement | Implementation in this course | Acceptance evidence |
| --- | --- | --- |
| Enforcing container policy | Debian `selinux-policy-default` plus the measured SUNET runtime adaptation; no label disabling | Actual confined process label and enforcing policy |
| Private tenant data categories | Separate `:Z` mounts, no accidental shared `:z` | Chapter 6 allowed/denied/allowed experiment |
| Reduced host authority | Dedicated rootless account plus non-root payload | Rootless engine, mapping, UID evidence |
| Reduced kernel privilege | All capabilities dropped; NNP; default seccomp | Effective process status plus reviewed run flags |
| Limited persistence | Read-only root and content; explicit bounded scratch | Write-denial and scratch-positive controls |
| Protected control plane | No engine socket, host root, admin keys, or deployment mounts | Full mount/configuration review |
| Limited blast radius | Resource ceilings, isolated trust domains, tested egress | Cgroup readings and network matrix |
| More specialized MAC where justified | Optional reviewed app-specific type preserving MCS | Full suite rerun under custom domain |

## Migration acceptance gate

Before calling the replacement equivalent, complete a row-by-row record: **preserved**, **intentionally changed**, **not needed**, or **not yet implemented**, with evidence. The two-service lab does not implement an entire production host platform.

Require package and image update tests, restart/health/one-shot monitoring, IPv4 and IPv6 exposure checks, explicit DNS and egress behavior, bounded log retention, cleanup failure/freshness alarms, reboot persistence, backup restore, credential rotation, and rollback. Then add the SELinux positive/negative tests. Keep the old deployment recoverable until the replacement passes those gates.

**Checkpoint:** explain one capability you preserved, one behavior you intentionally tightened, and one remaining gap. For this draft: declarative service operation is demonstrated; the cleanup timer runs as the image owner; dual-stack network policy and full monitoring/cleanup integration require additional topology and operational tests.

<details>
<summary>Worked solution: give one preserved capability, one tighter control and one gap</summary>

1. From the **workstation project root**, inspect the course units and timer. Compare each item with the reviewed-revision matrix above.

```bash
cat examples/quadlet/training-web.container
cat examples/operations/training-cleanup.timer
```

2. **Preserved capability:** systemd manages service startup and restart. With the two-service lab deployed, run `just verify` on the **workstation** for the application and cleanup checks.
3. **Tighter control:** the web unit specifies a non-root payload and a private, read-only content mount. As **VM · barnbarn**, run `podman exec training-web id`, `podman inspect training-web --format '{{.ProcessLabel}}'` and `ls -Zd "$HOME/container-lab/site"`. Expect UID 10001 and matching private categories for the owner.
4. **Remaining gap:** a working internal DNS/HTTP peer test does not establish production firewall policy for every permitted and forbidden IPv4/IPv6 destination. Record the intended topology, owners of the firewall rules and outstanding tests separately from the lab results.

</details>

## Worked migration on the training VM

Take a concrete inventory from a two-service Compose project. In this worked example the Python service serves the public page and the Go service serves an independent page. Each needs a read-only content directory. Neither needs registry credentials, a database, or a published LAN port. S10 would supervise the project with one Compose unit. Here each row of that inventory becomes one user service. This is an example application for the migration, not a workload attributed to SUNET.

1. Prepare the two Debian images in chapter 4. As **barnbarn** in `~/code`, confirm both image IDs before touching either unit.

   **VM · barnbarn**

   ```bash
   podman images localhost/training-web:lab
   ```

   Example output · exit 0

   ```text
   REPOSITORY              TAG         IMAGE ID      CREATED         SIZE
   localhost/training-web  lab         2e45d21bb85b  14 minutes ago  185 MB
   ```

   The repository name and lab tag select the Python image; the short ID identifies the image that tag pointed to during this run.

   **VM · barnbarn**

   ```bash
   podman images localhost/training-go:lab
   ```

   Example output · exit 0

   ```text
   REPOSITORY             TAG         IMAGE ID      CREATED         SIZE
   localhost/training-go  lab         0caea76dbd20  20 minutes ago  155 MB
   ```

   Go has its own image ID in the same workload store. Its Quadlet can select that image independently of the Python service.

2. Give the Go service its own private content tree. Sharing the Python directory with a second private relabel would invalidate the first service's categories.

   **VM · barnbarn**

   ```bash
   mkdir -p "$HOME/container-lab/go-site"
   ```

   Example · no terminal output · exit 0

   The directory now exists for the next step. mkdir -p also succeeds when an earlier run already created it.

   **VM · barnbarn**

   ```bash
   printf 'Hello from Go\n' > "$HOME/container-lab/go-site/index.html"
   ```

   Example · no terminal output · exit 0

   The shell wrote these bytes into the named host file. Later requests or canary reads give you a direct comparison with that content.

   **VM · barnbarn**

   ```bash
   chmod 755 "$HOME/container-lab/go-site"
   ```

   Example · no terminal output · exit 0

   Mode 0755 lets other identities traverse and read this directory while reserving changes to its owner.

   **VM · barnbarn**

   ```bash
   chmod 644 "$HOME/container-lab/go-site/index.html"
   ```

   Example · no terminal output · exit 0

   Mode 0644 allows ordinary file reads while reserving writes to the owner. SELinux and mount flags still apply.

3. Install the two source units. The same workload account owns the images and the user manager. Chapter 8 explains the Python unit. Here is the complete Go unit.

```ini
{{#include ../examples/quadlet/training-go.container}}
```

   **VM administrator.** From a second `just ssh` session install both definitions for the workload UID. Return to the open workload shell for the rest of this exercise.

   ```bash
   cd ~/code
   unit_dir="/etc/containers/systemd/users/$(id -u barnbarn)"
   sudo install -d -m 0755 "$unit_dir"
   sudo install -m 0644 examples/quadlet/training-{web,go}.container "$unit_dir/"
   ```

   **VM · barnbarn**

   ```bash
   systemctl --user daemon-reload
   ```

   Example · no terminal output · exit 0

   The user manager reran its generators and reloaded unit definitions. Starting or restarting a service is a separate step.

   **VM · barnbarn**

   ```bash
   systemctl --user start training-web.service training-go.service
   ```

   Example · no terminal output · exit 0

   The user manager accepted the start request. The HTTP request below tests when the application can actually answer.

4. Check each layer that the SUNET monitor would need to observe. An active unit proves that systemd has a service. A successful health command adds evidence from inside the container. Fetching the page also exercises port forwarding and the content mount.

   **VM · barnbarn**

   ```bash
   systemctl --user is-active training-{web,go}.service
   ```

   Example output · exit 0

   ```text
   active
   active
   ```

   systemctl prints one state per requested unit in argument order. Two active lines establish that both service units started.

   **VM · barnbarn**

   ```bash
   podman healthcheck run training-web
   ```

   Example · no terminal output · exit 0

   The probe ran inside this container. Exit 0 means this invocation succeeded; the next inspection can show the recorded health state.

   **VM · barnbarn**

   ```bash
   podman healthcheck run training-go
   ```

   Example · no terminal output · exit 0

   The probe ran inside this container. Exit 0 means this invocation succeeded; the next inspection can show the recorded health state.

   **VM · barnbarn**

   ```bash
   bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:8080/
   ```

   Example output · exit 0

   ```text
   Hello from a contained training service
   ```

   The returned body came through the published loopback port. The helper retries during startup, so a transient connection error may precede the successful response.

   **VM · barnbarn**

   ```bash
   bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:8081/
   ```

   Example output · exit 0

   ```text
   Hello from Go
   ```

   The returned body came through the published loopback port. The helper retries during startup, so a transient connection error may precede the successful response.

   **VM · barnbarn**

   ```bash
   podman port training-go
   ```

   Example output · exit 0

   ```text
   8080/tcp -> 127.0.0.1:8081
   ```

   The right-hand port is 8081 on VM loopback. The left-hand port is 8080 inside Go. This is why the two applications can use the same internal port.

   **VM · barnbarn**

   ```bash
   journalctl --user -u training-go.service -n 10 --no-pager
   ```

   Expect timestamped entries from the named user unit. The deployed host stores per-user journals. If a manual installation reports insufficient permissions, use the administrator’s UID and unit filters to read the same events.

5. Test independent recovery. Stop Go, observe a refused connection on 8081, then fetch Python on 8080. Restart Go and fetch the same content again. In a real cutover, keep the previous image ID and unit source until both service owners accept these checks.

   **VM · barnbarn**

   ```bash
   systemctl --user stop training-go.service
   ```

   Example · no terminal output · exit 0

   The service was stopped through its owning user manager. The later request tests what that means for clients.

   **VM · barnbarn**

   ```bash
   curl -fsS --max-time 2 http://127.0.0.1:8081/
   ```

   Example output · exit 7

   ```text
   curl: (7) Failed to connect to 127.0.0.1 port 8081 after 0 ms: Could not connect to server
   ```

   Curl failed to connect after Go stopped. The failure on 8081 is the negative control for the next successful Python request on 8080.

   **VM · barnbarn**

   ```bash
   curl -fsS http://127.0.0.1:8080/
   ```

   Example output · exit 0

   ```text
   Hello from a contained training service
   ```

   The greeting is a real response from Python. In the two-service exercise this also checks that Python stays up while Go is stopped.

   **VM · barnbarn**

   ```bash
   systemctl --user start training-go.service
   ```

   Example · no terminal output · exit 0

   The user manager accepted the start request. The HTTP request below tests when the application can actually answer.

   **VM · barnbarn**

   ```bash
   bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:8081/
   ```

   Example output · exit 0

   ```text
   curl: (56) Recv failure: Connection reset by peer
   Hello from Go
   ```

   The returned body came through the published loopback port. The helper retries during startup, so a transient connection error may precede the successful response.

The matrix above tracks the host-level migration separately. These two HTTP responses cannot establish firewall parity, backup freshness or successful completion of scheduled jobs.

On the lab VM the volatile journal denied access to the workload account. As **VM administrator**, read the records for the service owner and unit with the following command (use training-go.service for Go).

**VM · administrator**

```bash
sudo journalctl "_UID=$(id -u barnbarn)" _SYSTEMD_USER_UNIT=training-web.service -n 20 --no-pager
```

Example output (excerpt) · exit 0

```text
Nov 18 22:43:17 localhost.localdomain training-web[40334]: 127.0.0.1 - - [18/Nov/2026 22:43:17] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:43:18 localhost.localdomain training-web[40334]: 192.168.122.29 - - [18/Nov/2026 22:43:18] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:43:18 localhost.localdomain training-web[40334]: 127.0.0.1 - - [18/Nov/2026 22:43:18] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:43:21 localhost.localdomain training-web[40334]: 127.0.0.1 - - [18/Nov/2026 22:43:21] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:43:22 localhost.localdomain training-web[41131]: 127.0.0.1 - - [18/Nov/2026 22:43:22] "GET /healthz HTTP/1.1" 200 -
…
Nov 18 22:43:25 localhost.localdomain training-web[41131]: 192.168.122.29 - - [18/Nov/2026 22:43:25] "GET / HTTP/1.1" 200 -
Nov 18 22:43:25 localhost.localdomain training-web[41131]: 192.168.122.29 - - [18/Nov/2026 22:43:25] "GET / HTTP/1.1" 200 -
```

These entries match the workload UID and the named user unit in the host journal. Timestamps let you correlate unit lifecycle and HTTP requests.

## Compare the two services’ SELinux labels

The Python and Go services both use the process type `container_t` and both serve files of type `container_file_t`. Type alone gives you no way to distinguish Python’s content from Go’s. **Multi-Category Security (MCS)** adds categories to the level field. Think of each category as a membership tag. The container policy can compare the process’s categories with the file’s categories when deciding access.

Podman assigns categories when it starts each ordinary private container. The `:Z` option on a bind mount tells Podman to label the designated host directory for that container’s private use. In this exercise, expect the reader and its own document root to carry the same pair. The numbers themselves have no application-specific meaning and can change on the next run.

With both services running from the steps above, run the following as **barnbarn**. Compare their process types, categories, and the labels of their separate document roots.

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

## Operate the migrated pair

The installer enables persistent per-UID journals and flushes the journal after applying the storage budget. This lets barnbarn read its own user-unit logs on a fresh Debian installation.

Run these recipes from the **workstation** at the project root. `just deploy` uses the existing verified SSH host key, copies the course scripts and examples into the VM, provisions the workload account and rebuilds both apps. It installs a VM-wide journal budget of 64 MiB volatile or 256 MiB persistent storage and seven days maximum retention. Check the budget before using this recipe on another machine.

| Operation | Command | How to interpret it |
| --- | --- | --- |
| Select the lab backend | `just facts` | Look for rootless=true, netavark, the OCI runtime and package versions. |
| Reconcile both apps | `just deploy` | Builds both candidates in the same user store, installs the source units, restarts them, reads both pages and runs the maintenance job. |
| Test content and health | `just verify` | Compares actual response bytes to each service's index and checks health and last successful cleanup. |
| Check service age | `just monitor` | Critical below 60 seconds, warning below 120, OK thereafter if the other tests pass. Planned restarts also reset the clock. |
| Recover sustained failure | `just remediate` | Restarts a managed unit only when its probe failing streak exceeds five. Operator-invoked, as distinct from an automatic restart policy. |
| Review an update | `just freshness` | Checks the recorded build base against the Debian tag’s index or its Linux amd64 manifest, then checks both running image IDs. Debian package and Go source changes still require a rebuild. |
| Update host runtime packages | `just update-runtime` | Stops with the explicit-candidate installation instructions from chapter 2. Review candidate versions from the SUNET APT repository, preview the complete transaction and rerun validation after updating. |
| Restore deployed image IDs | `just rollback` | Reassigns both lab tags to the saved pair and restarts their units. Unit source, site data and database schema require their own rollback procedures. |
| Preview cleanup | `just cleanup-plan` | Lists eligible retired training tags. An empty list is normal after initial deployment. |
| Check private network connectivity | `just network` | Checks peer DNS and HTTP over both IP families on a separate internal network. |

The cleanup service and deployment take the same lock. Cleanup considers only deployment-created retired tags at least 24 hours old. Images still held by another tag or a container are retained. This narrower candidate set protects release names, rollback images and unrelated repositories. The daily timer records success only after completing the scan. The monitor checks both the last service result and the age of the success timestamp. An age over 25 hours is warning; over 49 hours is critical.

For an existing Debian NRPE installation with the nagios user and /etc/nagios/nrpe.d include directory, setup installs the fixed check_training command and validates the sudoers fragment. The command runs as barnbarn and accepts no arguments. The training VM did not have an NRPE daemon. A monitoring server, its allowlist, TLS, log forwarding, upstream routing and production ingress require deployment-specific endpoints.

As **VM administrator**, inspect journal usage and the workload logs. As **barnbarn**, inspect the scheduled job separately.

**VM · administrator**

```bash
sudo journalctl --disk-usage
```

Example output · exit 0

```text
Archived and active journals take up 16.5M in the file system.
```

The total covers this VM’s stored journal files. It provides a usage measurement to compare with the configured retention budgets.

**VM · administrator**

```bash
sudo journalctl "_UID=$(id -u barnbarn)" _SYSTEMD_USER_UNIT=training-go.service -n 10 --no-pager
```

Example output (excerpt) · exit 0

```text
Nov 18 22:32:58 localhost.localdomain training-go[34041]: training-go
Nov 18 22:32:58 localhost.localdomain training-go[34076]: dcf11eca7f050fa3ad1f945410b73f473cf280700a3f2622152c422c3f5b61ab
Nov 18 22:34:12 localhost.localdomain training-go[34791]: training-go
Nov 18 22:34:12 localhost.localdomain training-go[34848]: 26d48976acc823afe99a47bcf9b758cced51905e2d26655182822b7aa24d5e9f
Nov 18 22:38:57 localhost.localdomain training-go[37395]: training-go
…
Nov 18 22:43:25 localhost.localdomain training-go[41634]: training-go
Nov 18 22:43:25 localhost.localdomain training-go[41670]: 9cdc0d0332768a93906a69f7173301395573a6db27d2083ee6e089a353053378
```

These entries match the workload UID and the named user unit in the host journal. Timestamps let you correlate unit lifecycle and HTTP requests.

**VM · barnbarn**

```bash
systemctl --user list-timers training-cleanup.timer
```

Example output (excerpt) · exit 0

```text
NEXT                            LEFT LAST PASSED UNIT                   ACTIVATES
Thu 2026-11-19 00:07:11 UTC 1h 23min -         - training-cleanup.timer training-cleanup.service
1 timers listed.
Pass --all to see loaded but inactive timers, too.
```

NEXT is the scheduled activation time and ACTIVATES identifies the oneshot service. A schedule alone cannot establish when cleanup last succeeded.

**VM · barnbarn**

```bash
systemctl --user show training-cleanup.service -p Result -p ExecMainStatus
```

Example output · exit 0

```text
Result=success
ExecMainStatus=0
```

Result and ExecMainStatus describe the most recent run. Success with status 0 complements the separate last-success age check.

## Compare the workstation recipes with a live run

Read these in order after the pair is deployed. The final three recipes change VM state.

**Workstation**

```bash
just facts
```

Expected: `backend=netavark rootless=true runtime=crun`, followed by the installed SUNET package and Debian base-policy versions. Record your output for the selected candidate.

Read backend, rootless and runtime together. The following package lines identify the implementations on this guest.

**Workstation**

```bash
just verify
```

Example output · exit 0

```text
OK both pages and health checks passed; cleanup age 431s
bash scripts/deploy-lab.sh verify
```

The check compared both HTTP response bodies with their expected files and checked health and cleanup freshness. The age is measured in seconds.

**Workstation**

```bash
just monitor
```

Example output · exit 0

```text
training-web uptime 168s
training-go uptime 165s
OK both pages and health checks passed; cleanup age 432s
bash scripts/deploy-lab.sh monitor
```

Compare each service’s age with the 60- and 120-second startup bands. The final line also accounts for health, page contents and cleanup age.

**Workstation**

```bash
just cleanup-plan
```

Example output · exit 0

```text
bash scripts/deploy-lab.sh plan
```

The recipe invocation line comes from just. When no eligible image follows it and the exit code is zero, this dry run found nothing to remove.

**Workstation**

```bash
just network
```

Example output · exit 0

```text
training-net-42960
931d12d070206c0a7105814885d5b2e11fa2354b24e5bddf503a099ce56c5089
AF_INET DNS and HTTP OK at 10.89.0.2
AF_INET6 DNS and HTTP OK at fd47:fce:4ed4:3fa9::2
Iface	Destination	Gateway 	Flags	RefCnt	Use	Metric	Mask		MTU	Window	IRTT
eth0	0000590A	00000000	0001	0	0	0	00FFFFFF	0	0	0
bash scripts/deploy-lab.sh network
```

The two address families each resolved the peer and received the expected HTTP response. The routing table belongs to the disposable internal client.

**Workstation**

```bash
just freshness
```

Example output · exit 0

```text
bash scripts/deploy-lab.sh freshness
Deployed docker.io/library/debian@sha256:1c2fd3096624441883bc13fd646c376664b3ee8a990fde0f6246e567349512e9; registry sha256:3cda3ca472ce45507a5109c6a3907093e24d9ae67d55954c9a07a45665dafba2
Registry linux/amd64 manifest: sha256:1c2fd3096624441883bc13fd646c376664b3ee8a990fde0f6246e567349512e9
```

Here the registry tag identifies an index for several platforms. The deployed digest matches its Linux amd64 entry. A receipt that records the whole index can match the registry digest directly. The recipe also checks each running container's image ID against its local deployment tag.

**Workstation**

```bash
just remediate
```

Example output · exit 0

```text
bash scripts/deploy-lab.sh remediate
```

No restart is needed while the health failure streak stays within the configured threshold. The chapter 16 record shows the separate six-failure experiment.

**Workstation**

```bash
just rollback
```

Example output · exit 0

```text
Hello from a contained training service
Hello from Go
bash scripts/deploy-lab.sh rollback
curl: (56) Recv failure: Connection reset by peer
```

The helper restarted the units using the saved image pair and fetched both greetings. This lab rollback retains the current content directories.

Runtime updates use an explicitly selected package candidate. Follow
[chapter 2](02-host.md) and preserve a stopped-VM snapshot before changing the
runtime/store. `just update-runtime` intentionally stops with that instruction;
it does not upgrade to whatever happens to be newest in APT. Re-run the runtime,
network, application and containment checks after installing a candidate.

**Workstation**

```bash
just deploy
```

Example output (excerpt) · exit 0

```text
Successfully tagged localhost/training-web:candidate
Successfully tagged localhost/training-go:candidate
Hello from a contained training service
Hello from Go
OK both pages and health checks passed; cleanup age 0s
```

Deployment built or reused both images, installed the units, requested both pages, and checked cleanup freshness. The final OK line comes after those checks.
