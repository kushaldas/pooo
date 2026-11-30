# 11. Resource limits and availability

**Goal:** prevent one application from consuming the entire host's routine capacity.

The baseline sets a 256 MiB memory limit, 0.5 CPU quota, and a 64-process limit. These are training values, not a production sizing recommendation. The 16 MiB scratch tmpfs bounds that mount's capacity; it does not bound all storage.

**barnbarn on VM:**

**VM · barnbarn**

```bash
podman stats --no-stream training-web
```

Example output · exit 0

```text
ID            NAME          CPU %       MEM USAGE / LIMIT  MEM %       NET IO       BLOCK IO    PIDS        CPU TIME    AVG CPU %
21a98e31c9df  training-web  4.08%       10.55MB / 268.4MB  3.93%       542B / 856B  0B / 0B     1           125.437ms   4.08%
```

This is a point-in-time resource sample. Compare current usage with the limit shown, then read the cgroup files for the effective ceilings.

**VM · barnbarn**

```bash
podman inspect training-web
```

Example output (excerpt) · exit 0

```text
          "ImageName": "localhost/training-web:lab",
          "ProcessLabel": "system_u:system_r:container_t:s0:c393,c764",
               "User": "10001:10001",
               "ReadonlyRootfs": true,
```

These fields come from the created container. Compare its image, user and runtime settings with the flags or unit source used to launch it.

**VM · barnbarn → container**

```bash
podman exec training-web cat /sys/fs/cgroup/memory.max
```

Example output · exit 0

```text
268435456
```

268435456 bytes is 256 MiB. This is the memory ceiling visible from the payload cgroup.

**VM · barnbarn → container**

```bash
podman exec training-web cat /sys/fs/cgroup/pids.max
```

Example output · exit 0

```text
64
```

64 is the cgroup task ceiling. Both processes and threads count against the PID controller.

**VM · barnbarn → container**

```bash
podman exec training-web cat /sys/fs/cgroup/cpu.max
```

Example output · exit 0

```text
50000 100000
```

The quota and period are in microseconds. 50000 per 100000 gives this cgroup half a CPU on average over each period.

On the expected private cgroup v2 view, memory should be `268435456`, pids `64`, and CPU a quota/period ratio of `0.5` (commonly `50000 100000`). Paths and delegated controller visibility must be confirmed on the VM. If files are unavailable, inspect the process's cgroup from the host and verify the effective leaf settings; do not treat missing evidence as success.

Do not run a fork bomb, disk filler, or unbounded allocator to test this. Reading enforced cgroup values and exercising ordinary requests provides a safe first gate. Later, use a deliberately bounded stress test in a snapshot with a console and explicit stop conditions.

**Checkpoint:** list which resources are not covered by the three limits.

<details>
<summary>Worked solution: read the limits and identify what still needs a budget</summary>

1. As **VM · barnbarn**, read the three controls from the running service.

```bash
podman exec training-web cat /sys/fs/cgroup/cpu.max
podman exec training-web cat /sys/fs/cgroup/memory.max
podman exec training-web cat /sys/fs/cgroup/pids.max
```

2. The course readings give half a CPU, 256 MiB and 64 tasks. A value of `max` in a ceiling field means that field imposes no finite ceiling at this cgroup.
3. For examples outside these limits, run `df -h "$HOME"` on the **VM as barnbarn**. A full filesystem can stop writes even if all three cgroup readings look fine. Persistent data, image layers, backups and journal growth need storage budgets. Network throughput needs a separate control as well.

</details>

<details>
<summary>Limits outside the container's main cgroup</summary>

Storage exhaustion can occur in persistent volumes, image layers, image caches, logs, backups, and the host journal. Consider dedicated filesystems or supported quotas, journal size limits, free-space alerts, and retention. Container memory accounting includes tmpfs usage, but disk-backed bind mounts need their own planning. Network bandwidth, file-descriptor pressure, and global kernel resources are additional concerns.

The rootless runtime can have a helper or conmon outside the payload cgroup, depending on configuration. Container limits and user-slice limits answer different questions. Inspect the actual systemd/cgroup tree before assuming a launcher-level `MemoryMax` covers all descendants. A host-level budget for the dedicated user can be useful, but it must leave room for runtime overhead and recovery operations.

Set limits from measurements of startup, normal load, peak load, and failure handling. An overly tight PID or memory ceiling can prevent health probes from running or create restart storms. The Quadlet start-rate limits bound repeated starts, but then an operator must diagnose and use `systemctl --user reset-failed training-web.service` after fixing the cause.

</details>

<details>
<summary>Read a CPU quota</summary>

A cpu.max value of 50000 100000 allows 50 milliseconds of CPU time in each 100-millisecond period. A 256 MiB memory ceiling appears as 268435456 bytes. Record both the configured value and the effective value so a missing controller is visible.

</details>
