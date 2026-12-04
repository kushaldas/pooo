# 6. Prove MCS isolation

**Goal:** show that a second confined container cannot read a private file even when ordinary permissions permit it.

Run this only in the disposable lab. Keep the baseline service stopped. All commands below are **barnbarn**, except the marked administrator audit steps. The probe containers use `--network none` and fake data only.

## 1. Create an owner and positive control

**VM · barnbarn**

```bash
mkdir -p "$HOME/container-lab/mcs-private"
```

Example · no terminal output · exit 0

The directory now exists for the next step. mkdir -p also succeeds when an earlier run already created it.

**VM · barnbarn**

```bash
chmod 755 "$HOME/container-lab/mcs-private"
```

Example · no terminal output · exit 0

Mode 0755 lets other identities traverse and read this directory while reserving changes to its owner.

**VM · barnbarn**

```bash
printf 'fake tenant A record\n' > "$HOME/container-lab/mcs-private/canary"
```

Example · no terminal output · exit 0

The shell wrote these bytes into the named host file. Later requests or canary reads give you a direct comparison with that content.

**VM · barnbarn**

```bash
chmod 644 "$HOME/container-lab/mcs-private/canary"
```

Example · no terminal output · exit 0

Mode 0644 allows ordinary file reads while reserving writes to the owner. SELinux and mount flags still apply.

**VM · barnbarn**

```bash
podman run -d --name mcs-owner --network none --user 10001:10001 \
  --cap-drop all --security-opt no-new-privileges \
  -v "$HOME/container-lab/mcs-private:/probe:ro,Z" \
  localhost/training-web:lab sleep infinity
```

Example output · exit 0

```text
900ca63989054d7436fe5990837a6ef8c5bb1c5e1c506356e5c7e948c96dbc1d
```

The ID belongs to the owner probe. Its private :Z mount gives the canary the owner’s categories. Leave this process running so its categories stay allocated.

**VM · barnbarn → container**

```bash
podman exec mcs-owner cat /probe/canary
```

Example output · exit 0

```text
fake tenant A record
```

The owner read the known canary bytes. This positive control establishes that the mount, path and ordinary read permissions work.

**VM · barnbarn**

```bash
podman inspect mcs-owner --format '{{.ProcessLabel}}'
```

Example output · exit 0

```text
system_u:system_r:container_t:s0:c780,c955
```

Record this process’s category pair. The useful comparison is with the other live reader and the unchanged file label.

**VM · barnbarn**

```bash
ls -lZ "$HOME/container-lab/mcs-private/canary"
```

Example output · exit 0

```text
-rw-r--r--. 1 barnbarn barnbarn system_u:object_r:container_file_t:s0:c780,c955 21 Nov 18 22:43 /home/barnbarn/container-lab/mcs-private/canary
```

Find container_file_t and the final category pair on this host object. Compare those categories with the intended reader’s process label.

Expected: the owner reads the fake record. Keep it alive so its category allocation remains in use.

## 2. Try a different private process label

**Do not add `z` or `Z` to this second mount.** Doing so would change the experiment's file label.

**VM · barnbarn**

```bash
podman run -d --name mcs-other --network none --user 10001:10001 \
  --cap-drop all --security-opt no-new-privileges \
  -v "$HOME/container-lab/mcs-private:/probe:ro" \
  localhost/training-web:lab sleep infinity
```

Example output · exit 0

```text
2ab2872c57bd30f218e1d93dbcc32702bee6c91a56963a1aa9e730c5276b56c2
```

This is a second process with the same image, UID and mount source. Its read-only mount omits Z so that starting it preserves the owner’s label on the canary.

**VM · barnbarn**

```bash
podman inspect mcs-other --format '{{.ProcessLabel}}'
```

Example output · exit 0

```text
system_u:system_r:container_t:s0:c724,c938
```

Record this process’s category pair. The useful comparison is with the other live reader and the unchanged file label.

**VM · barnbarn → container**

```bash
podman exec mcs-other cat /probe/canary
```

Example output · exit 1

```text
cat: /probe/canary: Permission denied
```

Exit 1 and Permission denied are the expected negative result. The owner read the same bytes as UID 10001, and the canary remained mode 0644. Compare the two process labels above.

Expected: the read exits nonzero with permission denied. Inspect both labels; their category pairs must differ. The same image, UID, mount source, and mode bits are used. We varied the container label.

**Admin on VM**, soon after the denied read:

**VM · administrator**

```bash
sudo ausearch --input-logs -m AVC,USER_AVC -ts recent -i
```

Example output · exit 1

```text
<no matches>
```

An empty result means the audit search found no matching record in this window. A failed read alone cannot supply its missing subject, target and permission fields.

Find the event for this file/read and container process. Record its source context, target context, object class and denied permission. Do not attribute an unrelated AVC to this test. If the read succeeds or no useful evidence exists, stop and investigate; do not mark the test passed.

<details>
<summary>Worked solution: match the failed read to an audit event and explain the denial</summary>

**Answer for the recorded run.** The owner read the canary and the second reader received “Permission denied”. The audit search returned `<no matches>`. We know the labels of the reader and file from inspecting them. We do not know which permission the kernel denied from that error message alone. The correct entry for this run is **“read denied, AVC attribution unresolved.”**

**1. Record what you will look for.** Keep both containers running. In the same `barnbarn` shell as the exercise, run these commands on the VM host.

**VM · barnbarn**

```bash
podman inspect --format '{{.Name}} {{.ProcessLabel}}' mcs-owner mcs-other
ls -lidZ "$HOME/container-lab/mcs-private" "$HOME/container-lab/mcs-private/canary"
```

Write down the **full process label of mcs-other** and the **full file label of canary**, including their categories. The first number on each `ls` line is the inode, which identifies the object on its filesystem. Keep the directory row too. To read the canary, the kernel first has to let the reader traverse its parent directory.

**2. Make one read attempt and note its time.** Run the next block in that same shell. The timestamps come from the VM clock. The line immediately after `podman exec` prints its exit status.

**VM · barnbarn → container**

```bash
date '+%F %T %z'
podman exec mcs-other cat /probe/canary
printf 'Reader exit status: %s\n' "$?"
date '+%F %T %z'
```

Expect `Permission denied` and status 1. If the command prints the fake record, the negative control failed. Recheck the two process labels and the file label from step 1, and check that the second mount omitted both `:z` and `:Z`.

**3. Look up that attempt.** In a second workstation terminal, run `just ssh` to open an `debian` administrator shell. Run the search below **on the VM**, soon after the attempt.

**VM · administrator**

```bash
sudo ausearch --input-logs -m AVC,USER_AVC -ts recent -i
```

Look near the time you recorded for an `avc: denied` record with `comm="cat"`. Compare its `scontext` with the **mcs-other** process label. Compare its `tcontext` with the object label and, when present, its `name` and `ino` with the filename and inode from step 1. A container ID or the name `mcs-other` need not appear in the record. The command name alone is too common to identify your test.

If a candidate event contains several records, find its serial number. In `msg=audit(...:12345)`, the serial would be `12345`. To read all records belonging to your candidate together, enter **your** number at the prompt.

**VM · administrator**

```bash
read -r -p 'Audit event serial: ' serial
sudo ausearch --input-logs -ts recent -a "$serial" -i
```

**4. Write down what the kernel denied.** For practice, here is an **illustrative excerpt** using the labels printed earlier in this chapter. The course VM did not produce this record.

```text
avc: denied { open } ... comm="cat" name="canary"
scontext=system_u:system_r:container_t:s0:c724,c938
tcontext=system_u:object_r:container_file_t:s0:c780,c955
tclass=file permissive=0
```

| Field | Answer for the illustrative excerpt |
| --- | --- |
| Source context — who asked? | `system_u:system_r:container_t:s0:c724,c938`, the second reader. |
| Target context — which object? | `system_u:object_r:container_file_t:s0:c780,c955`, the canary carrying the owner’s categories. |
| Object class — what kind of object? | `file`, a regular file. |
| Denied permission — which operation failed? | `open`, copied from the braces. The user asked `cat` to read the file; opening it was the first operation blocked in this example. |

Use the permission in **your** record. For example, if it says `{ search }` and `tclass=dir` and matches the parent directory, report **directory traversal denied**. That explains how the read attempt failed before reaching the file. If it says `permissive=1`, the kernel logged a decision it allowed to proceed; that record alone cannot explain an enforced failure.

**5. If the search returns no match**, check the audit service, kernel audit status and SELinux mode in the administrator shell.

**VM · administrator**

```bash
systemctl is-active auditd
sudo auditctl -s
/usr/sbin/getenforce
```

Look for an active audit service, enabled auditing, the `lost` counter and `Enforcing`. A rising loss counter means records are being dropped. Even a zero counter does not guarantee that policy logged this particular denial. Check the VM time against the search window. If no event matches after the timed retry, record the failed read and leave the audit fields unresolved. The matching-level read in step 3 of the chapter provides a separate control.

</details>

## 3. Controlled sharing positive control

Extract the owner's complete level, then deliberately run a short probe with that same level. This is a demonstration of why labels are part of the trusted deployment configuration, not a recommended general sharing pattern.

**VM · barnbarn**

```bash
OWNER_LABEL=$(podman inspect mcs-owner --format '{{.ProcessLabel}}')
```

Example · no terminal output · exit 0

The shell captured the live owner’s complete process context. Keeping that container running preserves its allocated level for this test.

**VM · barnbarn**

```bash
OWNER_LEVEL=$(printf '%s\n' "$OWNER_LABEL" | cut -d: -f4-)
```

Example · no terminal output · exit 0

cut retained the level and categories after the third colon. The next step checks the expected shape before reuse.

**VM · barnbarn**

```bash
case "$OWNER_LEVEL" in
  s0:c*,c*) ;;
  *) printf 'Unexpected label; stop and inspect\n'; exit 1 ;;
esac
```

Example · no terminal output · exit 0

The level matched the two-category pattern. An unexpected format would print a warning and stop this shell.

**VM · barnbarn**

```bash
podman run --rm --network none --user 10001:10001 \
  --cap-drop all --security-opt no-new-privileges \
  --security-opt "label=level:$OWNER_LEVEL" \
  -v "$HOME/container-lab/mcs-private:/probe:ro" \
  localhost/training-web:lab cat /probe/canary
```

Example output · exit 0

```text
fake tenant A record
```

The probe read the same canary after adopting the owner’s level. Read this alongside the failed different-category probe and the audit search.

Expected: the matching-label probe reads successfully. This control, together with the AVC and differing-label denial, is much stronger evidence than a lone error message.

## 4. Clean up

**VM · barnbarn**

```bash
podman rm -f mcs-other mcs-owner
```

Example output · exit 0

```text
time="2026-11-18T22:43:14Z" level=warning msg="StopSignal SIGINT failed to stop container mcs-owner in 10 seconds, resorting to SIGKILL"
time="2026-11-18T22:43:14Z" level=warning msg="StopSignal SIGINT failed to stop container mcs-other in 10 seconds, resorting to SIGKILL"
mcs-owner
mcs-other
```

Only the two named experimental readers were removed. The list of names identifies the cleanup targets.

**VM · barnbarn**

```bash
rm "$HOME/container-lab/mcs-private/canary"
```

Example · no terminal output · exit 0

This removes the disposable canary or its now-empty directory. No application content is involved.

**VM · barnbarn**

```bash
rmdir "$HOME/container-lab/mcs-private"
```

Example · no terminal output · exit 0

This removes the disposable canary or its now-empty directory. No application content is involved.

**VM · barnbarn**

```bash
unset OWNER_LABEL OWNER_LEVEL
```

Example · no terminal output · exit 0

The experiment’s saved label variables are cleared from this shell.

These commands remove only the two named disposable probes and the fake canary. There is no broad prune/reset command.

**Checkpoint:** record all three outcomes: owner allowed, other denied with relevant AVC, matching-label probe allowed.

<details>
<summary>What MCS is actually checking</summary>

MCS is a category constraint layered on top of SELinux type enforcement, not a replacement for it. Access depends on the installed policy's constraints, operation, and category relationship. Do not generalize the convenient two-category container pattern into a claim that every SELinux operation everywhere requires literal string equality.

Private labels give ordinary independent containers separate category pairs. Shared content labelled without private categories intentionally has different access characteristics. A type allowance still has to exist, and DAC still has to allow the operation. The experiment deliberately keeps DAC permissive for the fake file to make MCS observable.

Automatic allocation is preferable for ordinary services. Fixed `SecurityLabelLevel=` values are an advanced coordination task: inventory all allocations, prevent collisions, document which workloads share a trust domain, and reconcile persistent file labels. Arbitrary hard-coded categories across hosts are not tenant identity or a distributed authorization system.

This lab changes the configuration as the trusted container owner. An attacker confined to the running application is not automatically able to invoke the host's Podman CLI. Giving the application the Podman socket would destroy that distinction.

</details>

Reference: [Debian SELinux principles](https://www.debian.org/doc/manuals/debian-handbook/sect.selinux.en.html). Use the loaded Debian policy and this chapter’s AVC controls to establish the category constraints on your VM.

<details>
<summary>Predict the three reads</summary>

Make three rows in your notebook, one per reader. Copy the UID, file mode, process categories, file categories, and exit status into each row. Keeping the owner alive preserves the first category allocation while the second reader starts. The strongest clue is that the same bytes become readable again when the probe uses the owner’s level.

</details>
