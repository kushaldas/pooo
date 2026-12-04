# 4. Build and run the training application

**Goal:** learn the image/container distinction and get a known working service before hardening it.

Complete chapters 2 and 3 first. As **debian**, run
`sudo /usr/local/sbin/barnbarn-run` to open the **barnbarn** shell for this chapter. The lab deployment copies the course files to `/home/barnbarn/code`. If you are setting up the VM by hand, copy the project there so that `/home/barnbarn/code/examples/web/Dockerfile` exists and is readable by `barnbarn`.

Python serves files under /srv/site. The index supplies the greeting and the plain file healthz supplies the probe response. Keep this directory free of secrets, symlinks and private files. A directory without an index can be listed. Its Python standard-library server is for this lab, not a production HTTP stack.

## Build an identifiable image

The first pull uses a moving tag only to discover a base image. Record the digest and build against that immutable reference:

**VM · barnbarn**

```bash
podman pull docker.io/library/debian:13
```

Example output · exit 0

```text
Trying to pull docker.io/library/debian:13...
Getting image source signatures
Copying blob sha256:23b69c48ce5c2a6fb0681d959fa700427ad2a7cf7e6be5d25249170a1853d7ad
Copying config sha256:fed135679c98b17d66a68b7569f030c17cb6a27b5186073abc2bc045da1d2e9b
Writing manifest to image destination
fed135679c98b17d66a68b7569f030c17cb6a27b5186073abc2bc045da1d2e9b
```

The pull resolves the Debian 13 tag into this account’s image store. Record the resolved digest before building.

**VM · barnbarn**

```bash
BASE_IMAGE=$(podman image inspect docker.io/library/debian:13 --format '{{index .RepoDigests 0}}')
```

Example · no terminal output · exit 0

The assignment saves the repository digest in BASE_IMAGE. Command substitution captures stdout, so print the variable in the next step.

**VM · barnbarn**

```bash
printf '%s\n' "$BASE_IMAGE"
```

Example output · exit 0

```text
docker.io/library/debian@sha256:9c6e381421d0f48d1b8133e573f33c185ee16cbf505eda9c4a8a4791b25ea8a6
```

The part after @ identifies the fetched content. Reusing this reference pins the base even if the registry tag later moves.

Set `BASE_IMAGE` to the **actual** `docker.io/library/debian@sha256:...` printed above. Do not use a literal ellipsis. Then:

**VM · barnbarn**

```bash
: "${BASE_IMAGE:?Set BASE_IMAGE to the digest reference from inspect}"
```

Example · no terminal output · exit 0

The shell checked that BASE_IMAGE was set and nonempty. A missing value would stop the build instructions here.

In the same shell where you set `BASE_IMAGE`, change to the project directory and check that you can see the Dockerfile.

**VM · barnbarn**

```bash
cd /home/barnbarn/code && ls examples/web/Dockerfile
```

Expected output is `examples/web/Dockerfile`. If the check fails, verify the project copy before continuing. Run the build from this directory. The path after `-f` selects the Dockerfile, and the final `examples/web` gives Podman the directory of files to use as the build context.

**VM · barnbarn**

```bash
podman build -f examples/web/Dockerfile --build-arg BASE_IMAGE="$BASE_IMAGE" \
  -t localhost/training-web:lab examples/web
```

Example output (excerpt) · exit 0

```text
STEP 1/7: FROM docker.io/library/debian@sha256:9c6e381421d0f48d1b8133e573f33c185ee16cbf505eda9c4a8a4791b25ea8a6
COMMIT localhost/training-web:lab
Successfully tagged localhost/training-web:lab
2e45d21bb85bea5c9b74e693ed4dcd7b418c3394626b1890d704747de060bfe4
```

The build applies the named Dockerfile to the given directory and tags the result in the workload account. Cached steps can make later builds much shorter.

**VM · barnbarn**

```bash
podman image inspect localhost/training-web:lab --format '{{.Id}}'
```

Example output · exit 0

```text
2e45d21bb85bea5c9b74e693ed4dcd7b418c3394626b1890d704747de060bfe4
```

This ID identifies the resulting Python image in local storage. Rebuilding after an input change can produce a different ID.

The Dockerfile installs Python and sets a non-root default user:

```dockerfile
{{#include ../examples/web/Dockerfile}}
```

The `apt-get install` step still resolves packages at build time. Pinning the base alone does not make the entire build reproducible. Record the built image ID and installed package inventory; use a controlled build pipeline and repository snapshots when reproducibility is required.

## Prepare the public content

**VM · barnbarn.** Create the files before mounting their directory. These are
disposable lab fixtures; keep private files out of this tree.

```bash
mkdir -p "$HOME/container-lab/site"
printf 'Hello from a contained training service\n' > "$HOME/container-lab/site/index.html"
printf 'ok\n' > "$HOME/container-lab/site/healthz"
chmod 0755 "$HOME/container-lab/site"
chmod 0644 "$HOME/container-lab/site/index.html" "$HOME/container-lab/site/healthz"
```

The payload UID 10001 needs directory traversal and file-read permission. The
later private SELinux label adds another access check; it does not replace DAC.

## Run, inspect, and stop

**VM · barnbarn**

```bash
podman run -d --name training-web \
  --user 10001:10001 \
  --publish 127.0.0.1:8080:8080 \
  --volume "$HOME/container-lab/site:/srv/site:ro,Z" \
  localhost/training-web:lab
```

Example output · exit 0

```text
f8f2f58b7426e3ad36878017b6cdc1f5797baedc4fa224009282ad95e94bcabe
```

The ID names this detached Python container. The publish flag binds VM loopback port 8080 to container port 8080. The next request checks whether the server has started answering.

**VM · barnbarn**

```bash
bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:8080/
```

Example output · exit 0

```text
curl: (56) Recv failure: Connection reset by peer
Hello from a contained training service
```

The returned body came through the published loopback port. The helper retries during startup, so a transient connection error may precede the successful response.

**VM · barnbarn**

```bash
bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:8080/healthz
```

Example output · exit 0

```text
ok
```

The returned body came through the published loopback port. The helper retries during startup, so a transient connection error may precede the successful response.

**VM · barnbarn**

```bash
podman ps
```

Example output · exit 0

```text
CONTAINER ID  IMAGE                       COMMAND               CREATED       STATUS       PORTS                     NAMES
f8f2f58b7426  localhost/training-web:lab  python3 -B -m htt...  1 second ago  Up 1 second  127.0.0.1:8080->8080/tcp  training-web
```

Read the row for training-web. Its status describes the running instance and PORTS shows the host-to-container mapping.

**VM · barnbarn**

```bash
podman logs training-web
```

Example output · exit 0

```text
192.168.122.29 - - [18/Nov/2026 22:43:01] "GET / HTTP/1.1" 200 -
192.168.122.29 - - [18/Nov/2026 22:43:01] "GET /healthz HTTP/1.1" 200 -
```

This is the container log visible to the workload account. If it prints nothing, check the administrator’s unit journal and test HTTP directly.

**VM · barnbarn**

```bash
podman inspect training-web
```

Example output (excerpt) · exit 0

```text
          "ImageName": "localhost/training-web:lab",
          "ProcessLabel": "system_u:system_r:container_t:s0:c170,c559",
               "User": "10001:10001",
               "ReadonlyRootfs": false,
```

These fields come from the created container. Compare its image, user and runtime settings with the flags or unit source used to launch it.

## Compare host and container identities

The Python container is now running. Stay in the **VM · barnbarn** shell:

```bash
id -un
id -u
podman exec training-web id -u
uname -r
podman exec training-web uname -r
cat /etc/os-release
podman exec training-web cat /etc/os-release
```

Expect `barnbarn`, its actual host UID, and then payload UID `10001`. Chapter 3
explains how the payload UID maps to a different host UID. The two kernel
releases must match: the container shares this VM's kernel. Both release files
identify Debian 13, but they belong to separate filesystems and APT databases.
A container image update does not update the VM's kernel.

## Trace the running service

**VM · barnbarn.** Check the data flow you drew in chapter 1:

```bash
podman port training-web
podman inspect training-web --format '{{json .Mounts}}'
ls -l "$HOME/container-lab/site/index.html"
```

Expect port 8080 to be published on `127.0.0.1:8080`. Find the mount whose
destination is `/srv/site`; its source should be the dedicated site directory
and `RW` should be `false`. The host account can edit the page, while the
container receives a read-only mount.

For a workstation browser, establish this tunnel from a workstation terminal with `DEBIANHOST` set as in [the introduction](introduction.md#connect-to-your-vm).

**Workstation**

```bash
ssh -o StrictHostKeyChecking=yes -N -L 127.0.0.1:18080:127.0.0.1:8080 "debian@${DEBIANHOST:?Set DEBIANHOST first}"
```

Example · no terminal output · exit 0

SSH holds the local forwarding socket while the session is open. A request to workstation port 18080 reaches port 8080 on VM loopback. End the tunnel with Ctrl-C.

In a second workstation terminal, leave the tunnel open and request the page.

**Workstation**

```bash
curl -fsS --max-time 2 http://127.0.0.1:18080/
```

Example output · exit 0

```text
Hello from a contained training service
```

The Python greeting arrived over the SSH forward. The client connected to a workstation loopback port; SSH carried the request to VM loopback.

Close the tunnel after the request.



**Checkpoint:** changing an image tag does not change an already running container. Explain what must be recreated.

<details>
<summary>Worked solution: identify what a tag change leaves running</summary>

1. While the chapter’s container is still running, use these **VM · barnbarn** commands. If you already removed it, use the earlier inspection output or repeat this check during the next launch.

```bash
podman container inspect training-web --format '{{.Image}}'
podman image inspect localhost/training-web:lab --format '{{.Id}}'
```

2. The first ID names the image used at container creation. The second resolves the tag now. Moving the tag can change the second answer while the first stays fixed.
3. To use the replacement image, stop and remove the old container and repeat the chapter’s launch command with the updated tag. Under Quadlet, restart the owning service. Compare the two IDs again, then fetch the page to check the replacement.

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

Expected: the greeting and `ok`; no listener on `0.0.0.0:8080`. The `Z` suffix will be explained next. The explicit bind address matters: `8080:8080` by itself can expose the service on more host interfaces.



<details>
<summary>Why use our own tiny service?</summary>

A complex web image can introduce unrelated writable caches, entrypoint privilege changes, required capabilities, and health-check dependencies. This service has a small runtime contract: Python, read access to a public directory, a listener on an unprivileged port, and stdout/stderr logging. That makes the restrictions observable.

Images are templates; containers are running or stopped instances with configuration and potentially writable layers. Removing a container does not remove its image or a bind-mounted host directory. The example uses an explicit numeric user without needing a matching entry in the image's passwd database. Applications that require a named home directory or user lookup must define those deliberately.

A digest identifies bytes, not trustworthiness. Verify provenance and signatures under an organization-specific trust policy before relying on a production image. A fully qualified registry name prevents ambiguous short-name selection, but does not make the registry or publisher trustworthy by itself.

</details>

## Build the Go companion

The Go compiler runs in a Debian image build stage. The final image receives
only the compiled application; no Go toolchain is installed on the VM.
The source uses only the Go standard library.

**VM · barnbarn**, from the transferred course:

```bash
cd ~/code
podman pull docker.io/library/debian:13
BASE_IMAGE=docker.io/library/debian@$(podman image inspect docker.io/library/debian:13 --format '{{.Digest}}')
podman build -f examples/go/Dockerfile --build-arg BASE_IMAGE="$BASE_IMAGE" \
  -t localhost/training-go:lab examples/go
podman image inspect localhost/training-go:lab --format '{{.Id}}'
```

Record the base digest, build log and resulting image ID. Both stages use the
selected Debian base; APT installs the compiler only in the builder. Both apps
listen on container port 8080. Their separate namespaces allow chapter 18 to
publish them on different host loopback ports.

```dockerfile
{{#include ../examples/go/Dockerfile}}
```

<details>
<summary>Follow a request through the Go program</summary>

1. In the listing below, find the handler registered for `GET /healthz`, then the handler for the site files.
2. Once the Go service is deployed in chapter 18, compare the routes in the **VM · barnbarn** shell:

```bash
curl -fsS --max-time 5 http://127.0.0.1:8081/healthz
set -o pipefail
curl -fsS --max-time 5 http://127.0.0.1:8081/ | cmp - "$HOME/container-lab/go-site/index.html"
```

3. Expect `ok` from the handler and exit 0 from the content comparison. Only the second request depends on the specific bytes in the mounted index.


The mux sends a health request to a small function. Other GET requests go to the static file handler. Compare the two probes in chapter 18. Go can answer its health route even when its content is missing. A request for the expected page tests that extra dependency.

```go
{{#include ../examples/go/main.go}}
```

</details>

The Python image specifies SIGINT as its stop signal because the standard-library server handles a keyboard interrupt. The initial PID 1 run with SIGTERM took the full Podman stop timeout on this VM. The bounded request helper is separate from shutdown handling: it tests whether a newly started server can actually serve its page.
