# 19. Choose which programs a container may start with SELinux

Can the kernel allow Python to run `less` in one container and refuse it in another, even when both use the **same image, UID, pager binary and Unix mode 0755**? Yes. This lab makes the deciding difference the SELinux **process type**, also called the *domain*.

There are two labels to follow. The process has a domain such as `ch19_python_t`. An administrator gives a reviewed copy of an executable a file type such as `ch19_less_exec_t`. SELinux checks the pair when the process tries to start the file. Paths like `/opt/less` help us find the program; the policy makes its decision using types.

| Example | Process domain | Executable file types allowed for direct program starts |
| --- | --- | --- |
| Python web server | `ch19_python_t` | `ch19_python_exec_t` |
| Go web server | `ch19_go_t` | `ch19_go_exec_t` |
| Python with a pager | `ch19_pager_t` | `ch19_python_exec_t` and `ch19_less_exec_t` |

## Open two terminal tabs on your workstation

Both tabs connect to the **same VM**. Keep tab A logged in as `debian` for SELinux administration. Use tab B as `barnbarn` for rootless Podman. When a step names a tab, switch to that tab and continue in its existing shell.

**Tab A · workstation.** Open a terminal in the directory containing this course’s `justfile`. On the course workstation, run:

```bash
cd ~/code/pooo
just ssh
```

**Tab A · VM administrator.** Once the VM prompt appears, check the account:

```bash
id -un
```

Expect `debian`. Leave this tab open.

**Tab B · workstation.** Open a **new terminal tab** on your workstation. Connect a second time:

```bash
cd ~/code/pooo
just ssh
```

**Tab B · VM administrator.** At the new `debian` prompt, switch to the workload account:

```bash
sudo /usr/local/sbin/barnbarn-run
```

**Tab B · VM workload account.** At the `barnbarn` prompt, run:

```bash
id -un
export XDG_RUNTIME_DIR="/run/user/$(id -u)"
export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
systemctl --user status --no-pager
```

Expect `barnbarn` followed by a status report from its systemd user manager. If you get a bus connection error, use the [chapter 3 user-manager check](03-rootless.md#connect-the-shell-to-the-user-manager).

Keep these sessions open until cleanup. Tab A creates the fixture directory. In step 5 you will copy its path into tab B, where the container IDs are also saved.

## Prepare the policy and the executables

Use the disposable enforcing VM and both chapter 4 images. The chapter uses new process and file types. Installing a module updates the **VM-wide policy** and requires administrator privileges. Use the explicit Debian policy variant with Debian 13 libsepol2 and selinux-policy-default. Compilation and runtime evidence are separate checks. A compiler error on another version is a compatibility failure; stop there.

**1. Get the sources.** A current course deployment places the examples in `~/code/examples/exec-allowlist` for both accounts. For an older deployment use the [source transfer instructions](16-vm-handoff.md#transfer-the-sources-manually). Use the administrator’s own reviewed source tree when loading policy or running the preparation script.

**2. Build the pager image. Tab B · VM workload account (barnbarn)**

```bash
cd ~/code/examples/exec-allowlist
podman build --pull=never -f Containerfile.pager -t localhost/ch19-te-pager:lab .
podman run --rm --network none --user 10001:10001 --cap-drop all \
  --security-opt no-new-privileges --read-only localhost/ch19-te-pager:lab /usr/bin/id -u
```

Expect `10001`. The build installs Debian’s `less` inside the Python image and leaves the distribution’s execute bits in place. Use this **same pager image** in examples 1 and 3. The control above establishes that UID 10001 can start the image’s ordinary `id` program under the standard container domain.

**3. Review and install the module. Tab A · VM administrator (debian)**

```bash
cd ~/code/examples/exec-allowlist
/usr/sbin/getenforce
dpkg-query -W libsepol2 selinux-policy-default
sudo semodule -lfull | grep -w ch19_exec
cat debian-13/ch19_exec.cil
```

Expect `Enforcing`. An empty module search means you can continue. If the search prints a row, use the recovery steps below.

<details>
<summary>A previous run left ch19_exec installed. How do I check and remove it?</summary>

**1. Tab A · debian. Identify the installed module.** Run:

```bash
sudo semodule -lfull | awk '$2 == "ch19_exec"'
```

The first column is the priority. This chapter installs `ch19_exec` at **400**. If you see another priority or more than one row, leave those installations in place and check with the VM administrator. For a single row at 400, export the installed policy into a fresh directory and compare it with the course source:

```bash
review=$(sudo mktemp -d /etc/selinux/sunet-pooo/review-XXXXXXXX)
sudo chcon -t semanage_store_t "$review"
sudo sh -c 'cd "$1" && semodule -X 400 --cil -E ch19_exec' sh "$review"
sudo diff -u "$HOME/code/examples/exec-allowlist/debian-13/ch19_exec.cil" "$review/ch19_exec.cil"
```

An empty diff with exit status 0 means the installed text matches the course copy. If the texts differ, keep the export and inspect the differences before deleting an installation that may contain someone’s edits.

**2. Tab B · barnbarn. Find workloads from the previous run.** The following read-only loop works in a fresh shell even if you lost the container IDs:

```bash
for cid in $(podman ps -aq); do
    podman inspect --format '{{.Id}} {{.Name}} {{.ProcessLabel}}' "$cid"
done
```

Look for a process type of `ch19_python_t`, `ch19_go_t` or `ch19_pager_t`. For **each matching lab row**, paste its ID at the prompt below. If there are no matching rows, skip this command.

```bash
read -r -p 'Chapter 19 container ID to remove: ' cid
podman rm -f "$cid"
```

**3. Tab A · debian. Find the old fixture.** Run:

```bash
find /var/tmp -maxdepth 1 -type d -user debian -name 'ch19-te.????????' -print
```

If the search finds a directory, enter its full path and inspect its contents. Expect only the `python`, `go` and `less` copies, or a subset after an interrupted build. The completed files have types beginning with `ch19_`.

```bash
read -r -p 'Paste the chapter 19 fixture path: ' old_fixture
ls -laZ -- "$old_fixture"
```

Once you recognize that directory as yours, remove its test files. Repeat for other confirmed fixtures from your own runs. If the directory search was empty, go straight to step 4.

```bash
if [[ $old_fixture == /var/tmp/ch19-te.???????? && -d $old_fixture && -O $old_fixture && ! -L $old_fixture ]]; then
    rm -f -- "$old_fixture"/{python,go,less}
    rmdir -- "$old_fixture"
fi
```

**4. Tab A · debian. Remove the confirmed module and check the result.**

```bash
sudo semodule -X 400 -r ch19_exec
sudo semodule -lfull | awk '$2 == "ch19_exec"'
/usr/sbin/getenforce
```

Expect no module row and `Enforcing`. You can now continue with the install command below. Keep the pager image you prepared in step 2 for the new run.

</details>

Read the three lists of permitted types in the policy file, then install the module at the lab’s chosen priority.

```bash
sudo bash ../../scripts/install-course-policy.sh debian-13/ch19_exec.cil
sesearch -A -s ch19_pager_t -t ch19_less_exec_t -c file -p execute_no_trans
sesearch -A -s ch19_python_t -t ch19_less_exec_t -c file -p execute_no_trans
```

The pager query should find an allowance. The Python-only query should return no rule. A generated attribute name in the result represents a set of types. The running tests below check the effect.

<details>
<summary>Read the policy: the first program, its children and private categories</summary>

Each lab domain joins the installed container policy’s process attributes, including `mcs_constrained_type`. Podman still assigns a private category pair to each container. The same reviewed executable copies can be shared read-only at level `s0`; keep private application data on its own labelled mount.

Two file permissions matter. `entrypoint` checks which executable may start a process entering the lab domain. `execute_no_trans` checks a subsequent direct execution that stays in that domain. The module removes both permissions for every file type outside each profile’s list. Removing inherited allowances matters because the base container policy already permits executing ordinary image programs. The CIL compiler applies `deny` rules when it builds the combined policy. The module also removes transitions out of the three lab domains and their ability to modify the approved binaries. [SELinux Project CIL access-vector rules](https://github.com/SELinuxProject/selinux/blob/main/secilc/docs/cil_access_vector_rules.md)

```text
{{#include ../examples/exec-allowlist/debian-13/ch19_exec.cil}}
```

</details>

**4. Prepare three labelled copies. Tab A · VM administrator (debian)**

```bash
fixture=$(mktemp -d /var/tmp/ch19-te.XXXXXXXX)
bash prepare-te.sh "$fixture"
printf 'Fixture directory for the barnbarn terminal: %s\n' "$fixture"
```

The helper reads each program from the corresponding rootless image, writes a fresh administrator-owned file, sets mode 0755 and assigns its chapter-specific SELinux type. It touches only those copies. In the listing, check that all three have `-rwxr-xr-x` and different types. Keep this administrator shell open for cleanup.

**5. Set up the rootless launch commands. Tab B · VM workload account (barnbarn)**

```bash
read -r -p 'Paste the fixture directory printed by debian: ' fixture
ls -lZ "$fixture"
opts=(--pull=never --network none --user 10001:10001 --cap-drop all
      --security-opt no-new-privileges --read-only --read-only-tmpfs=false
      --pids-limit 64 --memory 256m --cpus 0.5
      --tmpfs /tmp:rw,noexec,nosuid,nodev,size=16m,mode=1777
      -v "$fixture/python:/opt/python:ro" -v "$fixture/go:/opt/go:ro"
      -v "$fixture/less:/opt/less:ro")
pager_image=localhost/ch19-te-pager:lab
```

All three files will be visible in each test. Seeing a pathname does not grant permission to execute it. Keep these three executable mounts read-only and preserve their administrator-assigned labels. Adding `:z` or `:Z` would replace the very type the exercise tests. The normal SELinux container labelling and default seccomp profile remain active.

## Example 1. Python works and its child cannot start less

**Tab B · barnbarn → container**

```bash
py=$(podman run -d "${opts[@]}" --security-opt label=type:ch19_python_t \
    "$pager_image" /opt/python -B -m http.server 8080 --bind 127.0.0.1 --directory /etc)
podman inspect --format '{{.ProcessLabel}}' "$py"
podman exec "$py" /opt/python -c \
    'from urllib.request import urlopen; print(urlopen("http://127.0.0.1:8080/debian_version",timeout=2).read())'
probe='import os, subprocess; print(os.getuid(), oct(os.stat("/opt/less").st_mode & 0o777), flush=True); subprocess.run(["/opt/less", "-FX", "/etc/debian_version"], check=True)'
podman exec "$py" /opt/python -c "$probe"
```

Find `ch19_python_t` in the process label. The HTTP request should read the Debian version from the server on isolated container loopback. If the listener is still starting, repeat that request. The last command starts an **allowed Python interpreter**, prints `10001 0o755`, then asks it to start the installed pager. Expect `PermissionError` for `/opt/less`. Leave the container running for comparison.

## Example 2. Go can launch its own health check

**Tab B · barnbarn → container**

```bash
go_id=$(podman run -d "${opts[@]}" --security-opt label=type:ch19_go_t \
    localhost/training-go:lab /opt/go)
podman inspect --format '{{.ProcessLabel}}' "$go_id"
podman exec "$go_id" /opt/go healthcheck
printf 'Go healthcheck exit: %s\n' "$?"
podman exec "$go_id" /usr/bin/id -u
```

Expect `ch19_go_t` and healthcheck exit 0. The health check runs the approved Go executable a second time and makes a real HTTP request. The ordinary image utility `/usr/bin/id` should receive `Permission denied`. Choosing a different command with `podman exec` still requires an allowed entrypoint into the domain.

## Example 3. Allow the same Python process to launch less

**Tab B · barnbarn → container**

```bash
pager=$(podman run -d "${opts[@]}" --security-opt label=type:ch19_pager_t \
    "$pager_image" /opt/python -B -m http.server 8080 --bind 127.0.0.1 --directory /etc)
podman inspect --format '{{.ProcessLabel}}' "$pager"
podman exec "$pager" /opt/python -c "$probe"
podman exec "$pager" /opt/less -FX /etc/debian_version
podman exec "$pager" /usr/bin/id -u
```

This time Python should print `10001 0o755` and the pager should display the Debian version. The direct pager invocation should also work. The last command should still fail. Both Python containers were given the same pager image, mounts, binary, arguments and UID. Their private category pairs differ, as usual, but the shared executable is labelled `s0`. The type-enforcement rules give the two domains different answers for the **same file**.

**Checkpoint.** Find the record for the failed Python child launch and explain which Linux security check refused it.

<details>
<summary>Worked solution: prove the denial was SELinux type enforcement</summary>

1. As **Tab B · VM workload account (barnbarn)**, repeat `podman exec "$py" /opt/python -c "$probe"` and note the time. The printed UID and mode establish that the file exists and DAC permits execution. Repeat it with `"$pager"` to verify the same command succeeds.
2. In the **VM administrator** shell, search the audit logs soon afterward.

```bash
sudo ausearch --input-logs -m AVC -ts recent -i
sudo grep -F 'ch19_less_exec_t' /var/log/audit/audit.log | tail -10
```

3. In the course run, the active audit file contained event serial **1418**. Its enforcing denial named `comm="python"`, `path="/opt/less"`, source type `ch19_python_t`, target type `ch19_less_exec_t`, class `file`, permission `execute_no_trans` and `permissive=0`. Copy the serial, time and contexts from **your** event. If the record is missing, report the two runtime outcomes and leave audit attribution unresolved.
4. The permission tells you what failed: the Python process tried to replace a child process image with the pager while staying in the Python-only domain. The pager domain has an allowance for that operation. An AVC naming a different domain, file or permission needs a separate explanation.

</details>

<details>
<summary>Can the dynamic loader run an unapproved binary?</summary>

When Debian starts an approved dynamically linked program such as Python, the kernel loads the ELF interpreter named in that binary. The interpreter, commonly called `ld.so`, maps the libraries Python needs. That startup path can work even when the domain cannot start the loader directly as a program. The Go binary in this course is statically linked.

If a policy **also allows the loader itself as a directly launched program**, the loader may be able to load another compatible executable whose file permissions and executable mappings are allowed. An allowlist that checks only the initial program name would miss that distinction. The resulting code still runs with the workload’s domain, categories and other restrictions.

In this lab the loader retains its ordinary image type. None of the three profiles selects that type for `entrypoint` or `execute_no_trans`. The expected result for a direct loader launch is therefore denial. The recorded VM exercise tested the pager and `id`; it did not test a loader invocation. Also notice that the CIL grants `map` and `execute` on all three labelled program types to all three domains. The direct-launch denial for the pager establishes no prohibition on executable mappings of its bytes. A stronger native-code policy would have to account for the loader, trusted libraries, executable mappings, and writable or otherwise untrusted code sources. An approved Python interpreter can still interpret source. [Linux kernel SELinux execution and mapping checks](https://github.com/torvalds/linux/blob/master/security/selinux/hooks.c)

</details>

**Scope.** This policy selects files for direct execution by their SELinux type. It trusts the administrator to label the correct bytes and keep them immutable to the workload. Python can still interpret source and load libraries, and approved programs retain their permitted reads and network operations. Choosing approved executables is one layer of containment. Site permissions, private MCS categories, mount restrictions and VM trust boundaries still matter.

## Clean up and verify removal

**Tab B · VM workload account (barnbarn)**

```bash
podman rm -f "$py" "$go_id" "$pager"
podman rmi --no-prune localhost/ch19-te-pager:lab
```

**Tab A · VM administrator (debian)** — use the original shell that set `fixture`. Delete the labelled copies before removing their type definitions.

```bash
rm -- "$fixture/python" "$fixture/go" "$fixture/less"
rmdir -- "$fixture"
sudo semodule -X 400 -r ch19_exec
sudo semodule -lfull | grep -w ch19_exec
/usr/sbin/getenforce
```

Expect an empty module search and `Enforcing`. After an interrupted run, remove only the containers and fixture files created during that run. The earlier Unix-mode exercise used `restrict-exec.sh` to change execute bits. The SELinux experiments in this chapter use the separate pager Containerfile and do not invoke that script.

In [chapter 20](20-write-policy.md), write a module from scratch and use Quadlet to run a Python front end and a private Redis counter.
