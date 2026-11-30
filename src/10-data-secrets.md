# 10. Persistent data and secrets

**Goal:** add only the writable paths and credentials an application needs.

The baseline content remains read-only. Do not mount the host's home, SSH directory, registry authentication files, systemd configuration, or container-engine socket into the application. A read-only socket mount is still a usable socket: it is not a read-only API.

## Optional writable-data exercise

As **barnbarn**, create a separate disposable directory. With this course's default UID mapping, `podman unshare chown` can set ownership corresponding to container UID 10001:

**VM · barnbarn**

```bash
mkdir -p "$HOME/container-lab/data"
```

Example · no terminal output · exit 0

The directory now exists for the next step. mkdir -p also succeeds when an earlier run already created it.

**VM · barnbarn**

```bash
podman unshare chown 10001:10001 "$HOME/container-lab/data"
```

Example · no terminal output · exit 0

The ownership change ran inside Podman’s user namespace. UID and GID 10001 now refer to the payload’s mapped identities.

**VM · barnbarn**

```bash
podman unshare ls -ldn "$HOME/container-lab/data"
```

Example output · exit 0

```text
drwxr-xr-x. 2 10001 10001 6 Nov 18 22:43 /home/barnbarn/container-lab/data
```

The numeric owner and group in the namespace should both be 10001. This makes the next writable-volume test meaningful.

**VM · barnbarn**

```bash
podman run --rm --network none --user 10001:10001 \
  --cap-drop all --security-opt no-new-privileges --read-only \
  -v "$HOME/container-lab/data:/data:Z" \
  localhost/training-web:lab sh -c 'printf "fake record\n" > /data/record; cat /data/record'
```

Example output · exit 0

```text
fake record
```

The fake record was written and read back on the explicitly writable volume under the payload identity.

Expected: the write succeeds only in the deliberately granted path. This data can now be corrupted by a compromised application with that access. Do not put deployment scripts or administrator-executed files there.

Clean up this exercise while the directory is unused:

**VM · barnbarn**

```bash
podman unshare rm "$HOME/container-lab/data/record"
```

Example · no terminal output · exit 0

Cleanup runs in the mapping that owns this data, removing only the exercise file or its directory.

**VM · barnbarn**

```bash
podman unshare rmdir "$HOME/container-lab/data"
```

Example · no terminal output · exit 0

Cleanup runs in the mapping that owns this data, removing only the exercise file or its directory.

Avoid `:U` as a reflexive ownership fix: it can recursively change the host source's ownership. Understand your mapping and the path first. Mapped IDs after restore or migration may differ from the original host.

## A fake mounted secret

Use fake data for learning. As **barnbarn**:

**VM · barnbarn**

```bash
printf 'training-only-not-a-real-secret' | podman secret create training-token -
```

Example output · exit 0

```text
b825a670a4bfdea90a948c017
```

Podman returned the ID of the newly created training secret. The fake secret bytes were supplied on stdin.

**VM · barnbarn**

```bash
podman secret ls
```

Example output · exit 0

```text
ID                         NAME            DRIVER      CREATED                 UPDATED
b825a670a4bfdea90a948c017  training-token  file        Less than a second ago  Less than a second ago
```

The listing identifies the secret by metadata. The next probe checks readability without printing the mounted value.

**VM · barnbarn**

```bash
podman run --rm --network none --user 10001:10001 \
  --cap-drop all --security-opt no-new-privileges --read-only \
  --secret training-token,type=mount,uid=10001,gid=10001,mode=0400 \
  localhost/training-web:lab \
  python3 -c 'from pathlib import Path; print("readable:", bool(Path("/run/secrets/training-token").read_bytes()))'
```

Example output · exit 0

```text
readable: True
```

True means the payload could read nonempty bytes from its mounted secret. The probe prints only the boolean.

**Checkpoint:** explain why a mounted secret is cleaner than embedding it in an image, but remains readable to compromised code that needs it.

<details>
<summary>Worked solution: show who can read the mounted secret</summary>

1. Use the fake token only. While it exists, run `podman secret ls` in the **VM · barnbarn** shell. The list exposes its name and ID. The one-shot reader above attaches the bytes at launch with owner 10001 and mode 0400.
2. Compare with an otherwise equivalent reader without the secret mount:

```bash
podman run --rm --network none --read-only --user 10001:10001 \
  --cap-drop all --security-opt no-new-privileges localhost/training-web:lab \
  python3 -c 'from pathlib import Path; print(Path("/run/secrets/training-token").exists())'
```

3. Expect `False` for this image. The mounted reader above reported `readable: True`. Runtime mounting keeps the token out of the image layers. Any code executing with the authorized reader’s access can still read the mounted value. Remove the disposable token using the chapter’s cleanup command.

</details>

**VM · barnbarn**

```bash
podman secret rm training-token
```

Example output · exit 0

```text
b825a670a4bfdea90a948c017
```

The named training secret was removed from this account’s secret store after the one-shot reader exited.

A real Quadlet can use `Secret=training-token,type=mount,uid=10001,gid=10001,mode=0400` in `[Container]` after the secret is provisioned. The baseline intentionally needs no secret.



<details>
<summary>Secret storage, rotation, and least privilege</summary>

Podman's default file-backed secret storage is not a guarantee of encryption at rest. Protect the owning account and host; select and operate an appropriate secret backend if stronger storage requirements apply. Avoid real secret values in command-line arguments, shell history, image layers, source control, environment dumps, logs, or the validation record.

Use a credential limited to this workload's required operations. Rotate at its issuing service and recreate the container with the replacement secret. Verify the new credential works and the old one fails; also verify rollback behavior without re-enabling a revoked credential. A running container must not be assumed to observe a secret update automatically.

For backups, determine which secrets must be recoverable and which should be reissued. Keep backup credentials outside the compromised account and test restores into a separate environment. Labels, ownership mappings, database consistency, and keys all matter; a tar archive that can be unpacked is not yet a tested recovery plan.

</details>

Reference: [Podman secret creation and replacement semantics](https://docs.podman.io/en/latest/markdown/podman-secret-create.1.html).

<details>
<summary>Classify a file before mounting it</summary>

1. In the **VM · barnbarn** shell, run `ls -la "$HOME/container-lab/site"` and identify what the web server is intended to publish.
2. Classify the training index and health page as public files, writable application state as private data, and a token as a credential. Choose the read-only site mount, a separate private writable path, and a runtime secret mount respectively.
3. Use the fake-token controls above to test readability under UID 10001. Keep credentials outside the site tree even when its mount is read-only.


The index and healthz files are public inputs. The fake token is readable only by the process that needs it and belongs outside the document root. A file placed under /srv/site can become downloadable even when the directory is mounted read-only.

</details>
