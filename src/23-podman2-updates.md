# 23. Verify, update and roll back a labelled executable

When a registry tag moves, how can you tell which Caddy binary the running process sees? Use the service from [chapter 22](22-podman2-by-hand.md). You will first test its execution policy, then publish two compatible images under one tag in a disposable loopback registry. Run these steps as `debian` on the same dedicated VM. They recreate only the course Caddy service.

## Test the entrypoint rule

**VM administrator.** Predict whether the ordinary image can start BusyBox, whether the running service can start another invocation of Caddy, and whether that service can start BusyBox. Use the same image and a harmless command for both BusyBox checks.

```bash
cd /
image=$(sudo /usr/local/sbin/bb inspect -f '{{.Image}}' course-caddy)
sudo /usr/local/sbin/bb run --rm --pull=never --network none --user 10001:10001 --read-only \
  --cap-drop all --memory 128m --pids-limit 64 --cpus 0.5 \
  --security-opt no-new-privileges --entrypoint /bin/busybox "$image" true
sudo /usr/local/sbin/bb exec course-caddy /usr/bin/caddy version
sudo /usr/local/sbin/bb exec course-caddy /bin/busybox true
sudo ausearch --input-logs -m AVC -ts recent -i | grep -F sunet_podman2_caddy_t | tail -3
```

<details>
<summary>Match the failed operation to the enforcing decision</summary>

Expect exit zero from the ordinary image and a version string from the confined Caddy executable. The last execution should fail with permission denied. Match its timestamp and path to the audit event. On the course VM the event contained these fields.

```text
avc: denied { entrypoint }  comm="crun" path="/bin/busybox"
scontext=system_u:system_r:sunet_podman2_caddy_t:s0:c820,c821
tcontext=system_u:object_r:container_file_t:s0:c820,c821 tclass=file permissive=0
```

The source domain tried to enter through a file carrying the ordinary image type. The categories match. The restricted domain grants file entrypoint on `sunet_podman2_caddy_caddy_exec_t` alone. Podman exec asks the runtime to start a process, so the denied permission here is `entrypoint`. A program spawning a child inside its existing domain also needs the relevant execute permissions. If the event is missing, check `sudo auditctl -s`, the timestamp and the image's path. A shell error alone cannot establish which control intervened.

</details>

## Inspect one serving release

**VM administrator.** Read the source that systemd loaded, the durable file it bind-mounts, and the runtime evidence.

```bash
cd ~/code
uid=$(id -u barnbarn)
sudo cat "/etc/containers/systemd/users/$uid/course-caddy.container"
sudo ls -Zd /var/lib/sunet-podman2/data/course-caddy-{conf,config,data}
bash examples/podman2/show-release.sh
```

The host executable is under `releases/<module>/<executable-type>/usr/bin/caddy`. Its name stays fixed. Its root owner, mode 0555, executable type and read-only bind restrict who can change or use it. Its image-ID extended attribute identifies the source image selected during extraction. Compare that value with the running container's image ID. The live guard also checks that the file visible through the container's mount is the same inode as the current source. A bind mount can keep an old inode alive after a rename.

<details>
<summary>Repeat these measurements after each release</summary>

```bash
{{#include ../examples/podman2/show-release.sh}}
```

Look for the application's domain and MCS pair on the process and private directories. The executable has level `s0`, allowing instances that share this reviewed module to mount it. Writable state carries its assigned categories. A passing live guard and HTTP response test different properties.

</details>

## Publish a compatible update under the same tag

**VM administrator.** Use the loopback registry only on this single-operator lab VM. It accepts pushes from local processes and stores this exercise's blobs in a bounded tmpfs. The image policy exception covers only `127.0.0.1:15090/course/caddy`; cleanup removes it. Ensure port 15090, container name `course-image-registry`, and the named registry configuration file are unused. The trust exception applies only to that loopback address and port. The production catalog normally uses the site's authenticated registry.

```bash
cd /
ss -ltn 'sport = :15090'
sudo /usr/local/sbin/bb ps -a --filter name=course-image-registry
sudo test ! -e /etc/containers/registries.conf.d/81-course-loopback.conf &&
  sudo install -m 0644 "$HOME/code/examples/podman2/course-registry.conf" \
    /etc/containers/registries.conf.d/81-course-loopback.conf
sudo python3 "$HOME/code/examples/podman2/registry-policy.py" add
sudo /usr/local/sbin/bb run -d --name course-image-registry \
  --user 10001:10001 --read-only --read-only-tmpfs=false --image-volume=ignore \
  --cap-drop all --security-opt no-new-privileges --memory 256m --pids-limit 64 --cpus 0.5 \
  --tmpfs /var/lib/registry:rw,noexec,nosuid,nodev,size=256m,mode=1777 \
  --publish 127.0.0.1:15090:5000 docker.io/library/registry:2
bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:15090/v2/
image=$(sudo /usr/local/sbin/bb inspect -f '{{.Image}}' course-caddy)
sudo /usr/local/sbin/bb tag "$image" localhost/course-caddy:a
sudo /usr/local/sbin/bb push localhost/course-caddy:a docker://127.0.0.1:15090/course/caddy:lab
```

Point this guest's single-record catalog at the exercise tag. Preserve the CIL, MCS pair, startup contract and mount paths. Stage each complete catalog in the same directory before renaming it. The shell function below mirrors the apply command used by Puppet.

```bash
cd ~/code/examples/podman2
tmp=$(mktemp)
/usr/bin/python3 catalog.py --course-registry > "$tmp" &&
  sudo install -m 0600 "$tmp" /etc/sunet-podman2/catalog.next &&
  sudo mv -T /etc/sunet-podman2/catalog.next /etc/sunet-podman2/catalog
rm -f "$tmp"
cd /
apply() { sudo sh -c 'umask 022; exec /usr/local/libexec/sunet-podman2/converge.py apply'; }
apply
bash "$HOME/code/examples/podman2/show-release.sh"
```

Build B with the same entrypoint and a small trailing marker on the Caddy ELF. The administrator sends the build script from the course checkout to a shell running as the workload UID. The extracted program stays in a disposable build directory.

```bash
cd ~/code/examples/podman2
sudo /usr/local/sbin/barnbarn-run bash -s < build-update.sh
```

<details>
<summary>Inspect exactly what changes in image B</summary>

```bash
{{#include ../examples/podman2/build-update.sh}}
```


Only the exercise copy gets the marker. The released policy and its list of executable types are the same for both builds.

</details>

**VM administrator.** Predict which of the pathname, executable type, inode, container ID and image ID will change when B starts. Then roll back by publishing A to the very same tag. This block can run from a fresh administrator shell.

```bash
(
  set -e
  cd /
  for revision in b a; do
    sudo /usr/local/sbin/bb push "localhost/course-caddy:$revision" \
      docker://127.0.0.1:15090/course/caddy:lab
    sudo sh -c 'umask 022; exec /usr/local/libexec/sunet-podman2/converge.py apply'
    bash "$HOME/code/examples/podman2/show-release.sh"
  done
)
```

<details>
<summary>Explain the three measurements and diagnose a rejected candidate</summary>

A, B and the restored A should each answer `ok`. The pathname and SELinux type are stable. A change of image stages a new executable inode and recreates the container. The extended attribute follows A, B and A again. Inode numbers can be reused later. Compare adjacent releases and use the live guard to check the current mount. The stable path and the retained registry content allow a rollback without a host directory for each historical image.

If qualification rejects B, read the named profile diagnostic. Inspect the candidate as the workload UID with the released helper. The administrator supplies the profile via stdin because its checkout can be private.

```bash
cd ~/code/examples/podman2
sudo /usr/local/sbin/barnbarn-run /usr/local/libexec/sunet-podman2/image.py \
  /dev/stdin --image localhost/course-caddy:b < caddy/debian-13/profile.yaml
```

The helper diffs the reviewed contract against the local image. Investigate changes to startup, the canonical executable, aliases and interpreters. The converger qualifies every consumer of a shared tag before moving the serving tag. An incompatible candidate can leave a healthy serving image in place. For a unit held after a runtime or confinement failure, inspect the journal, labels and catalog, repair the cause, then run `sudo sh -c 'umask 022; exec /usr/local/libexec/sunet-podman2/converge.py recover course-caddy'`. Recovery targets an existing held unit.

</details>

## Retire the exercise

**VM administrator.** On this single-record course guest, verify that the only record belongs to this lab before retiring it. The guard in the following block refuses to empty a catalog containing another record. Reapplying the empty catalog stops the service and removes the generated source. Its bound data is retained.

```bash
cd /
sudo sh -ec '
  umask 022
  cd /etc/sunet-podman2
  python3 -c "import json; from pathlib import Path; rows=[json.loads(s) for s in Path(\"catalog\").read_text().splitlines() if s.strip()]; assert [r[\"name\"] for r in rows] == [\"course-caddy\"]"
  install -m 0600 /dev/null catalog.next
  mv -T catalog.next catalog
  exec /usr/local/libexec/sunet-podman2/converge.py apply
'
sudo /usr/local/sbin/mgr show course-caddy -p LoadState
sudo ls -Zd /var/lib/sunet-podman2/data/course-caddy-{conf,config,data}
sudo /usr/local/sbin/bb rm -f -v course-image-registry
sudo python3 "$HOME/code/examples/podman2/registry-policy.py" remove
sudo rm -f /etc/containers/registries.conf.d/81-course-loopback.conf
```

Expect `LoadState=not-found` and the three private data directories. Keep the isolated VM for another run, or discard it when finished. The experiment establishes which program the runtime admitted and which bytes the running mount referenced. Caddy still processes requests and can write its authorised state. All containers on the guest still share its kernel.
