# 5. SELinux types, labels, and bind mounts

**Goal:** recognize the two independent permission systems on a bind mount.

Linux ownership and mode bits are discretionary access control (DAC). SELinux adds mandatory access control (MAC). Both must permit an operation. A directory can be readable by mode bits and still be denied by SELinux.

A typical process label looks like `system_u:system_r:container_t:s0:c123,c456`. The **type** is `container_t`; the **categories** are `c123,c456`. The actual categories are allocated at runtime; do not copy these illustrative numbers.

| Mount suffix | Intention | Consequence |
| --- | --- | --- |
| `:ro,Z` | Private read-only content | Relabels for this container's private access |
| `:Z` | Private writable data | Same private labeling, with writes allowed by mount/DAC |
| `:ro,z` | Intentionally shared read-only content | Relabels with a shared container label; loses private MCS separation for it |
| No `z` or `Z` | Preserve existing label | You must already have the appropriate labels and access policy |

`Z` changes labels on the host source, not just a view inside the container. Only apply it to a dedicated directory you intend to give to the container. **Never recursively relabel `/`, `/etc`, `/home`, or your entire home directory for a container.**

## Inspect the baseline

Restart the chapter 4 container, leaving it running for inspection:

**VM · barnbarn**

```bash
podman run -d --name training-web --user 10001:10001 \
  -p 127.0.0.1:8080:8080 \
  -v "$HOME/container-lab/site:/srv/site:ro,Z" localhost/training-web:lab
```

Example output · exit 0

```text
3042751c9ecd97a20d8dd4a48290ca90d4ce2d01fcd99a2c6b5e1bc14ebe52d9
```

The long value is the new container ID. Detached startup returns before the application or probe has necessarily completed its work.

**VM · barnbarn**

```bash
podman inspect training-web --format '{{.ProcessLabel}} {{.MountLabel}}'
```

Example output · exit 0

```text
system_u:system_r:container_t:s0:c14,c372 system_u:object_r:container_file_t:s0:c14,c372
```

The first context belongs to the process and the second describes the mount label. Compare the domain and object type, then the final category pair.

**VM · barnbarn**

```bash
ls -Zd "$HOME/container-lab/site"
```

Example output · exit 0

```text
system_u:object_r:container_file_t:s0:c14,c372 /home/barnbarn/container-lab/site
```

Find container_file_t and the final category pair on this host object. Compare those categories with the intended reader’s process label.

**VM · barnbarn**

```bash
ls -Z "$HOME/container-lab/site/index.html"
```

Example output · exit 0

```text
system_u:object_r:container_file_t:s0:c14,c372 /home/barnbarn/container-lab/site/index.html
```

Find container_file_t and the final category pair on this host object. Compare those categories with the intended reader’s process label.

**VM · barnbarn → container**

```bash
podman exec training-web cat /proc/self/attr/current
```

Example output · exit 0

```text
system_u:system_r:container_t:s0:c14,c372
```

The kernel reports the context of the process reading this file inside the container. Find container_t and compare its categories with the host-side inspection.

Expected: the process is confined, and private mount categories correspond to its allocation. Use the actual output in the next chapter; empty labels or an unconfined domain are a stop condition.

<details>
<summary>Decide what to change after a permission error</summary>

With this chapter’s web container still running, use the **VM · barnbarn** shell. These checks only read the lab site.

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

**Checkpoint:** explain why `chmod 777` cannot repair an SELinux denial, and why `:z` is not a stronger version of `:Z`.

<details>
<summary>Worked solution: separate mode bits from private labels</summary>

1. Before stopping the chapter’s container, inspect it as **VM · barnbarn**:

```bash
ls -ldZ "$HOME/container-lab/site"
ls -lZ "$HOME/container-lab/site/index.html"
podman inspect training-web --format '{{.ProcessLabel}}'
```

2. Read the mode bits, then compare the file type and category pair with the process context. Changing the mode to 0777 would widen ordinary permissions while leaving the SELinux decision in place.
3. Uppercase `:Z` gives a mount private labelling for its container. Lowercase `:z` requests a label intended for sharing between containers. Changing the suffix changes who can access the data. Keep the private mount for tenant-specific content.

</details>

**VM · barnbarn**

```bash
podman stop training-web
```

Example output · exit 0

```text
training-web
```

Podman finished stopping this named container. Its image and bind-mounted content remain available for the next exercise.

**VM · barnbarn**

```bash
podman rm training-web
```

Example output · exit 0

```text
training-web
```

The stopped container was removed, freeing its name for the next run.



<details>
<summary>Persistent labeling, relabel races, and pod sharing</summary>

`chcon` changes an existing inode's context; it does not update the default file-context database. `semanage fcontext` describes a persistent path-to-context rule, and `restorecon` applies the defaults. Use administrator-managed file contexts for stable host service paths, but do not casually apply `restorecon` to active Podman private bind mounts: it can remove their allocated private categories and break or broaden access.

A common operational failure is mounting the same host path with `:Z` into two independent containers. The second relabel can make the first lose access. Prefer separate directories. If sharing is intentional, design it explicitly, document its trust implications, and verify the resulting labels. Containers in a pod share a security context; `:Z` does not create an isolation boundary between members of the same pod.

Do not fix a bind-mount failure with `--privileged`, `--security-opt label=disable`, a broad SELinux boolean, or permissive mode. Check existence, ownership, parent traversal, mount mode, types, and categories separately. A permitted read needs the entire chain to work.

</details>

<details>
<summary>Read the process and file side by side</summary>

Compare the final fields of ProcessLabel and the index file label. The process has a domain such as container_t and the file has an object type such as container_file_t. Private content also carries the assigned categories. Read-only mounting is another decision made when the process asks to write.

</details>
