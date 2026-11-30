# 20. Write an SELinux module for Python, Go and a Redis counter

In [chapter 19](19-executable-allowlist.md) you ran an existing policy. Here you will write one. Start with a sentence: **“A process in the Python domain may start the administrator’s labelled Python executable.”** Turn that sentence into policy, repeat it for Go, and then apply the pattern to a small application: a web page with a button that increments a counter in Redis.

The [final exercise](#9-confine-the-verybad-rust-web-service) applies these rules to a Rust service that reads files, accepts writes and launches the system date command.

You can start this lab after removing the chapter 19 module and containers. Chapter 20 creates its own module, labelled files and services.

**Prerequisites.** Use the enforcing disposable AlmaLinux VM, both chapter 4 images and the current course files in both accounts’ `~/code`. If the examples are missing, use [the source transfer procedure](16-vm-handoff.md#transfer-the-sources-manually). The VM needs Debian repository and Redis image registry access during preparation. Port 18082 on VM and workstation loopback must be free.

## Open two terminal tabs on your workstation

Both tabs connect to the **same VM**. Keep tab A logged in as `almalinux` for SELinux administration. Use tab B as `barnbarn` for rootless Podman. When a step names a tab, switch to that tab and continue in its existing shell.

**Tab A · workstation.** Open a terminal in the directory containing this course’s `justfile`. On the course workstation, run:

```bash
cd ~/code/pooo
just ssh
```

**Tab A · VM administrator.** Once the VM prompt appears, check the account:

```bash
id -un
```

Expect `almalinux`. Leave this tab open.

**Tab B · workstation.** Open a **new terminal tab** on your workstation. Connect a second time:

```bash
cd ~/code/pooo
just ssh
```

**Tab B · VM administrator.** At the new `almalinux` prompt, switch to the workload account:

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

In both tabs, `cd` puts your workstation shell in the project and `just ssh` opens the administrative login on the VM. `id -un` prints the current account name. In tab B, `sudo /usr/local/sbin/barnbarn-run` starts an administrator-authorized exercise shell as the workload account. The first `export` uses that account’s numeric UID to find its runtime directory. The second gives commands the address of its user bus. `systemctl --user status` uses that bus to contact barnbarn’s systemd manager. `--no-pager` prints the report directly to the terminal.

Keep tabs A and B open until step 8. Tab A will hold the path to your policy draft in `$draft`. You will open a third workstation tab for the browser tunnel in step 7. **Start step 1 in tab A.**

## 1. Give the module a place to live

**Tab A · VM administrator (almalinux)**

```bash
cd ~/code/examples/policy-counter
src=$PWD
draft=$(mktemp -d "$HOME/ch20-policy.XXXXXXXX")
getenforce
rpm -q libsepol container-selinux
sudo semodule -lfull | grep -w ch20_counter
```

<details>
<summary>Read the six setup commands</summary>

- `cd` opens almalinux’s copy of the example. `src=$PWD` saves the current directory so you can return to it later.
- `mktemp -d` creates a new private directory under your home and substitutes a unique suffix for the Xs. `draft=$(…)` stores the actual path.
- `getenforce` reads the current SELinux mode. `rpm -q` reports the installed versions of the policy library and the distribution’s container policy.
- `sudo semodule -lfull` lists installed modules and priorities. The pipe sends that list to `grep -w`, which shows only lines containing the full name `ch20_counter`. No match is expected on a fresh run.

</details>

Expect `Enforcing`. An empty module search means you can continue. If the search prints a row, use the recovery steps below.

<details>
<summary>A previous run left ch20_counter installed. How do I check and remove it?</summary>

**1. Tab A · almalinux. Identify the installed module.** Run:

```bash
sudo semodule -lfull | awk '$2 == "ch20_counter"'
```

The first column is the priority. This chapter installs `ch20_counter` at **400**. If you see another priority or more than one row, leave those installations in place and check with the VM administrator. For a single row at 400, export the installed policy into a fresh directory and compare it with the course source:

```bash
review=$(mktemp -d)
(cd "$review" && sudo semodule -X 400 --cil -E ch20_counter)
cat "$HOME"/code/examples/policy-counter/policy/*.cil > "$review/reference.cil"
sudo diff -u "$review/reference.cil" "$review/ch20_counter.cil"
```

In the first listing, `awk` keeps rows whose second column exactly matches the module name. In the comparison block, `review=$(mktemp -d)` creates a scratch directory. Parentheses run the export in a temporary shell, so tab A keeps its current directory. `&&` makes the export conditional on entering the directory successfully. `-X 400` selects the priority, `--cil` requests CIL text, and `-E` extracts the installed module. The next line joins the numbered reference fragments into one file. `diff -u` shows any changed lines with surrounding context.

An empty diff with exit status 0 means the installed text matches the course copy. If the texts differ, keep the export and inspect the differences before deleting an installation that may contain someone’s edits.

**2. Tab B · barnbarn. Find workloads from the previous run.** The following read-only loop works in a fresh shell even if you lost the container IDs:

```bash
for cid in $(podman ps -aq); do
    podman inspect --format '{{.Id}} {{.Name}} {{.ProcessLabel}}' "$cid"
done
```

In the loop, `podman ps -aq` lists IDs for all of barnbarn’s containers, including stopped ones. `for cid in …` takes one ID at a time. The format expression prints its ID, name and process label on one row. `done` ends the loop. An empty list simply produces no rows.

Look for `ch20_python_t`, `ch20_go_t` or `ch20_redis_t` in the third column. If you want to reset this run, follow [step 8](#8-remove-only-this-lab) now, starting in tab B. It covers partial installations, including a leftover Go probe, and removes the module last. Stopping Redis discards this exercise’s in-memory count. After cleanup, return here and continue with the first policy fragment.

</details>

We tested the CIL `deny` statement with libsepol 3.11 on AlmaLinux 10.3. Use the local compiler as the compatibility check.

CIL is the text language that the policy compiler reads. A **type** names a security identity; a process type is called a **domain**. A **type attribute** is a named set of types. Put the common container behavior in one fragment and add each workload to it later.

**Tab A · VM administrator (almalinux)** — create the first fragment in your own draft:

<div class="numbered-policy heredoc">

```bash
cat > "$draft/00-common.cil" <<'CIL'
{{#include ../examples/policy-counter/policy/00-common.cil}}
CIL
```

</div>

**What did that command do?** The first line is Bash. `cat > "$draft/00-common.cil"` writes a file in your draft directory. `<<'CIL'` tells Bash to copy the following lines literally until it sees `CIL` on a line by itself. That last line ends the input. At this point you have written text to disk. Step 4 installs it.

**How to read the file, in order.** In CIL, parentheses group a statement and its arguments. A line beginning with `;` is a comment for the reader. Blank lines separate ideas. The gutter counts only the CIL file, including its blank line. To see the same numbering in **tab A**, run `nl -ba "$draft/00-common.cil"`.

1. **Line 1, the first comment.** The author describes two groups the lab will need. One will contain the identities of running workloads. The other will contain the labels assigned to their program files.
2. **Line 2, `(typeattribute ch20_domains)`.** Create a name for the first group. Think of it as an empty list headed “our workload domains.” In step 2 you will put the Python domain on this list.
3. **Line 3, `(typeattribute ch20_programs)`.** Create the second empty group. Its members will be *file types*, such as the type for the approved Python executable. The list contains SELinux names. Step 5 connects those names to actual files.
4. **Line 4, `(typeattributeset domain (ch20_domains))`.** Read the outer name first: “Include the members of our group in the existing `domain` group.” This makes policy rules written for process domains apply to them. Later membership works too. When you add Python to `ch20_domains`, Python also belongs to `domain`.
5. **Line 5, `(typeattributeset container_domain (ch20_domains))`.** Include our workloads in the distribution’s group for container processes. Rules in the installed policy that refer to `container_domain` now cover our workloads.
6. **Line 6, `(typeattributeset svirt_sandbox_domain (ch20_domains))`.** Include them in the sandbox group used by the installed container policy. Recall the primer’s file-read rule whose source was `svirt_sandbox_domain`: membership lets that rule cover our reader too.
7. **Line 7, `(typeattributeset mcs_constrained_type (ch20_domains))`.** Put the workloads under the policy’s MCS category checks. Podman assigns the category pair at launch. This line makes the category restrictions apply when, for example, a process tries to read another container’s private data.
8. **Line 8, `(typeattributeset sandbox_net_domain (ch20_domains))`.** Include the workloads in the sandbox networking group. This makes its SELinux networking rules available to Python and Redis. Quadlet later supplies the network connection and publishes the web port.
9. **Line 9, `(typeattributeset file_type (ch20_programs))`.** Add our executable labels to the distribution’s group of filesystem types. A file will carry one of those labels only after the administrator assigns it.
10. **Line 10, the `allow` statement.** Read it as a sentence: “A container runtime may access a lab program file to launch it.” The first name, `container_runtime_domain`, is the **actor**. The second, `ch20_programs`, selects the **target**. `file` means a regular file. The permissions let the runtime inspect metadata (`getattr`), open the file (`open`), read bytes (`read`), map it into memory (`map`) and use it as executable content (`execute`). Step 2 supplies the distinct rule for what the running Python workload may start.
11. **Line 11 is blank.** It separates the setup above from the restrictions below.
12. **Line 12, the second comment.** The next three `deny` statements all begin with our workload group. That first argument determines *whose* permissions are restricted.
13. **Line 13, `(typeattribute ch20_all)`.** Declare another group name. We need a way to say “whichever type the target has.”
14. **Line 14, `(typeattributeset ch20_all (all))`.** Fill that group with every type in the compiled policy. In the following rules it is the **target** group. The **actor** stays limited to our workloads.
15. **Line 15, `deny … process (transition dyntransition)`.** Remove permission for a workload to enter another domain by starting a program (`transition`) or to switch its current domain directly (`dyntransition`). The runtime can still launch the workload into its initial domain because the runtime is a different actor.
16. **Line 16, `deny … file (relabelfrom relabelto)`.** Remove permission for a workload to change a regular file’s SELinux type. `relabelfrom` concerns the old label and `relabelto` the new one. A compromised service should have no authority to label its preferred program as approved.
17. **Line 17, `deny … ch20_programs …`.** Protect the approved files from the workloads. `write` changes bytes, `append` adds bytes at the end, `setattr` changes attributes such as mode, `unlink` removes a directory entry, `rename` moves or renames it, and `link` creates another hard link. Here the target is specifically the approved programs. The later read-only bind mount adds a second layer of protection.

## 2. Write the Python rule

**Tab A · VM administrator (almalinux)**

<div class="numbered-policy heredoc">

```bash
cat > "$draft/10-python.cil" <<'CIL'
{{#include ../examples/policy-counter/policy/10-python.cil}}
CIL
```

</div>

The Bash wrapper works just like the first one. This time it writes `10-python.cil`. Read the nine CIL lines as three decisions: name the identities, grant the intended launch, then close the other direct-launch paths.

1. `(type ch20_python_t)` declares the type you want a **running Python process** to carry. You will look for it in the process label.
2. `(type ch20_python_exec_t)` declares the type for the **Python executable on disk**. Later, `ls -Z` will show it on the administrator’s copy.
3. `(roletype system_r ch20_python_t)` permits the SELinux role `system_r` to use this process type. In a label such as `system_u:system_r:ch20_python_t:s0:…`, read the second field as the role and the third as the domain.
4. `(typeattributeset ch20_domains (ch20_python_t))` puts the running Python domain in the first group from the common fragment. All the common workload restrictions now cover it.
5. `(typeattributeset ch20_programs (ch20_python_exec_t))` puts the file type in the second group. That makes the common runtime-access rule and the protections against modifying the approved file apply to it.
6. `allow ch20_python_t ch20_python_exec_t …` grants the Python domain access to a regular file with the approved type. The first five permissions have the meanings you saw in the common fragment. Two new ones concern a direct program start: `entrypoint` permits that file to be the program used when entering this domain, and `execute_no_trans` permits a process already in the domain to start that file and stay in the same domain.
7. `(typeattribute ch20_except_python)` names the group of other types that the final restriction will cover.
8. `(typeattributeset ch20_except_python (not ch20_python_exec_t))` defines “other” precisely: every type except the approved Python executable type. The exception is a file label, not a pathname or a filename suffix.
9. `deny ch20_python_t ch20_except_python …` removes `entrypoint` and `execute_no_trans` for those other file types when the actor is the Python domain. An ordinary image copy of `id` falls in that group. A narrow `allow` on line 6 alone would leave permissions inherited from the container policy in place.

<details>
<summary>Worked solution: predict the result for an ordinary mode-0755 utility</summary>

Take `/usr/bin/id` from the unmodified image. Its ordinary file type belongs to `ch20_except_python`. A Python process attempting to start it in the same domain needs `execute_no_trans`. The final rule removes that permission. Predict an enforcing denial even though the file has Unix execute bits. Later you will compare the prediction with a real AVC.

These rules distinguish direct program starts. A permitted Python interpreter can interpret source and use permitted libraries. Executable mappings and access to application data require their own review. See [the loader discussion in chapter 19](19-executable-allowlist.md).

</details>

## 3. Adapt the rule to Go

The Go server implements its own health-check mode. Starting the server and running its health check both require the same labelled binary. It needs no extra shell or HTTP client executable.

**Tab A · VM administrator (almalinux)**

```bash
sed 's/ch20_python/ch20_go/g; s/ch20_except_python/ch20_except_go/g' \
    "$draft/10-python.cil" > "$draft/20-go.cil"
cat "$draft/20-go.cil"
cmp "$draft/20-go.cil" "$src/policy/20-go.cil"
```

<details>
<summary>Read the Go commands and the nine lines they generate</summary>

- `sed` reads the Python fragment and performs two substitutions. The first changes the process and executable type names. The second changes the exception group, whose name starts with `ch20_except_`. The `g` applies each substitution everywhere on a line. The trailing backslash continues the command on the next screen line. `>` writes its result to a separate Go file.
- `cat` displays the Go fragment in your terminal.
- `cmp` compares your generated file with the checked-in reference byte by byte. If it prints a difference, inspect the names before using the fragment.

**Read your generated Go fragment in order.**

<div class="numbered-policy">

```text
{{#include ../examples/policy-counter/policy/20-go.cil}}
```

</div>

1. `type ch20_go_t` names the running Go process.
2. `type ch20_go_exec_t` names the executable file type. The administrator will assign it to a copy of the binary in step 5.
3. `roletype system_r ch20_go_t` lets a process with the system role use this domain.
4. The `ch20_domains` membership applies the shared container and MCS rules to the Go process.
5. The `ch20_programs` membership protects the labelled Go file and lets the launcher access it.
6. The `allow` rule pairs the Go domain with the Go file type. Starting the server and invoking its health-check mode both use this file.
7. `typeattribute ch20_except_go` gives the exception group a name.
8. `(not ch20_go_exec_t)` puts every type except the approved Go executable type in that group.
9. The final `deny` removes `entrypoint` and `execute_no_trans` for the Go domain on files in that group. An ordinary image utility falls under this rule.

</details>

Trace three names in your new fragment: the subject `ch20_go_t`, the approved file type `ch20_go_exec_t`, and the exception set `ch20_except_go`. An empty `cmp` result with status 0 confirms the substitution matches the reference. Accidentally retaining the Python file type in the exception set would remove permission from the binary you meant to allow.

## 4. Give Redis its own domain and compile your module

The counter has two processes. The front end runs Python, so it can reuse the Python domain. The database runs `redis-server` under a new domain. Redis commands such as `GET` and `INCR` are messages to that running server. Redis authorizes them with its own ACL.

**Tab A · VM administrator (almalinux)**

```bash
sed 's/ch20_python/ch20_redis/g; s/ch20_except_python/ch20_except_redis/g' \
    "$draft/10-python.cil" > "$draft/30-redis.cil"
cmp "$draft/30-redis.cil" "$src/policy/30-redis.cil"
cat "$draft/00-common.cil" "$draft/10-python.cil" "$draft/20-go.cil" \
    "$draft/30-redis.cil" > "$draft/ch20_counter.cil"
sudo semodule -X 400 -i "$draft/ch20_counter.cil"
sesearch -A -s ch20_python_t -t ch20_python_exec_t -c file -p execute_no_trans
sesearch -A -s ch20_go_t -t ch20_python_exec_t -c file -p execute_no_trans
```

<details>
<summary>Read the Redis fragment, installation command and two policy queries</summary>

1. The first `sed` substitution changes the process and executable type names to Redis.
2. The second substitution renames the exception group. The redirection saves the complete Redis fragment in your draft.
3. `cmp` checks the generated Redis fragment. `cat` then reads four input files in the order shown. The redirection writes their contents to `ch20_counter.cil`; the individual drafts remain available.
4. `sudo semodule -X 400 -i` installs the combined module at priority 400. This is the first command that changes the VM’s policy.
5. In the first `sesearch`, `-A` asks for allow rules, `-s` names the source process type, `-t` the target file type, `-c file` the object class, and `-p` the permission. The question is “May a process already in the Python domain directly start this labelled Python file?”
6. The second query changes only the source to the Go domain. The target is **still Python**. An empty result is the intended answer for this cross-domain check.

**Read your generated Redis fragment in order.**

<div class="numbered-policy">

```text
{{#include ../examples/policy-counter/policy/30-redis.cil}}
```

</div>

1. `type ch20_redis_t` names the running Redis process.
2. `type ch20_redis_exec_t` names the executable file type. The administrator will assign it to a copy of the binary in step 5.
3. `roletype system_r ch20_redis_t` lets a process with the system role use this domain.
4. The `ch20_domains` membership applies the shared container and MCS rules to the Redis process.
5. The `ch20_programs` membership protects the labelled Redis file and lets the launcher access it.
6. The `allow` rule pairs the Redis domain with its server executable. It governs launching the server; Redis checks database operations once the server is running.
7. `typeattribute ch20_except_redis` gives the exception group a name.
8. `(not ch20_redis_exec_t)` puts every type except the approved Redis executable type in that group.
9. The final `deny` removes `entrypoint` and `execute_no_trans` for the Redis domain on files in that group. An ordinary image utility falls under this rule.

</details>

The four fragments form **one module**, named from the combined filename. Install it only from your reviewed administrator-owned draft. Expect an allow rule from the first query and no result from the second. Stop on a compiler error and inspect the reported declaration or unsupported statement. Runtime tests come next.

## 5. Label copies of the three actual programs

**Tab B · VM workload account (barnbarn)**

```bash
cd ~/code/examples/policy-counter
podman image inspect --format '{{.Id}}' localhost/training-web:lab localhost/training-go:lab
podman pull docker.io/library/redis:7.4-bookworm
podman image inspect --format '{{index .RepoDigests 0}}' docker.io/library/redis:7.4-bookworm
podman tag docker.io/library/redis:7.4-bookworm localhost/ch20-redis:lab
podman build --pull=never -t localhost/ch20-web:lab -f Containerfile .
```

<details>
<summary>Read the image preparation commands</summary>

1. `cd` selects the example directory so the build can find its Containerfile and application source.
2. `podman image inspect` looks up both chapter 4 images in barnbarn’s store. The format expression prints each image ID.
3. `podman pull` fetches the Redis image for this VM’s architecture. The tag identifies the release series and can move as updates arrive.
4. The second `inspect` picks the first entry in the image’s repository digest list. Save this reference to identify the registry content used in your run.
5. `podman tag` gives the Redis image the local name the database Quadlet expects. Both names refer to the same local image.
6. `podman build` creates the web image. `--pull=never` uses the local base image, `-t` sets the output tag, `-f` selects the recipe, and the final dot supplies the current directory as the build context. Package installation inside the build still needs repository access.

</details>

Record the Redis digest resolved on your VM. The web build adds the Python Redis client and the counter application. Reserve the `ch20-` names for this exercise; check any existing chapter tags, secrets or units before reusing them.

**Tab A · VM administrator (almalinux)**

```bash
cd "$src"
cat prepare-programs.sh
bash prepare-programs.sh
```

<details>
<summary>Read the administrator’s three commands and the helper they run</summary>

- `cd "$src"` returns to the reviewed examples in almalinux’s checkout. `cat` displays the script for review. `bash` executes it.
- Inside the helper, `sudo mkdir` creates the destination under administrator control. `id -u barnbarn` finds the workload account’s numeric UID so the helper can address its runtime directory.
- Each call to `copy_program` supplies a short name, an image and a path in that image. A disposable rootless container reads the executable with `/bin/cat`. The pipe carries those bytes to `sudo tee`, which writes the host copy. The redirection keeps binary data out of the terminal.
- `chmod 0755` makes the copy readable and executable for the lab UID. `chcon -t` chooses its program-specific SELinux type; `-l s0` selects the level for this shared executable. `ls -lZ` displays the mode, owner and context together. Check all three rows before launching a probe.

</details>

This helper creates a new root-owned directory, extracts the executables from the rootless images, sets each mode to 0755, and applies its distinct type with `chcon`. It fails if `/var/tmp/ch20-programs` already exists. The copies at level `s0` are shared **read-only program files**. Seed no secrets or private application data there. The Quadlets mount each one without a relabel suffix so Podman preserves the type you assigned.

## 6. Test Python first, then Go

**Tab B · VM workload account (barnbarn)** — run these blocks in the same Bash shell.

```bash
programs=/var/tmp/ch20-programs
opts=(--pull=never --network none --user 10001:10001 --read-only --read-only-tmpfs=false
      --cap-drop all --security-opt no-new-privileges --pids-limit 64 --memory 256m --cpus 0.5)
podman run --rm "${opts[@]}" localhost/ch20-web:lab /usr/bin/id -u
podman run --rm "${opts[@]}" --security-opt label=type:ch20_python_t \
    -v "$programs/python:/opt/python:ro" localhost/ch20-web:lab /opt/python -c \
    'import os; print(os.getuid(),open("/proc/self/attr/current").read().strip("\0"),flush=True); print(oct(os.stat("/usr/bin/id").st_mode & 0o777),flush=True); os.execl("/usr/bin/id","id","-u")'
```

<details>
<summary>Read the Python probe from the outside in</summary>

1. `programs=` saves the host directory. `opts=(…)` saves common Podman arguments in a Bash array. Later, `"${opts[@]}"` passes each as its own argument.
2. `--pull=never` uses a local image; `--network none` leaves the probe with loopback networking; `--user 10001:10001` selects the payload UID and GID. `--read-only` protects the root filesystem, and `--read-only-tmpfs=false` switches off Podman’s automatic writable temporary mounts for this test.
3. `--cap-drop all` drops Linux capabilities. `no-new-privileges` limits gaining privilege when starting another program. The remaining options cap tasks at 64, memory at 256 MiB, and CPU time at half a CPU on average.
4. The first `run --rm` starts `id -u` under the standard container domain and removes the probe at exit. This is your positive control for the executable and UID.
5. The second run selects `ch20_python_t` and mounts the labelled host Python file at `/opt/python` read-only. `-c` gives that Python interpreter a short program.
6. Inside Python, `getuid()` reads the process UID. Reading `/proc/self/attr/current` asks the kernel for this process’s SELinux context; `strip("\0")` removes its terminating null character. `stat` reads the target file’s metadata, `& 0o777` selects its permission bits, and `oct` displays them in octal. Flushing prints the evidence before the last operation.
7. `os.execl` asks the kernel to replace the running Python process with `/usr/bin/id -u`. This particular test makes the request in the current process. The expected denial leaves Python able to report the exception.

</details>

The baseline should print 10001. In the second run Python itself starts, prints its UID, domain and the utility’s mode, then receives `PermissionError`. These outcomes separate an allowed interpreter, a present executable and a blocked direct launch.

```bash
go_id=$(podman run -d "${opts[@]}" --security-opt label=type:ch20_go_t \
    -v "$programs/go:/opt/go:ro" localhost/training-go:lab /opt/go)
podman exec "$go_id" /opt/go healthcheck
printf 'Go healthcheck exit: %s\n' "$?"
podman exec "$go_id" /usr/bin/id
podman rm -f "$go_id"
```

<details>
<summary>Read the five Go commands</summary>

- `podman run -d` starts the server in the background. The bind mount supplies the approved executable at `/opt/go`; `label=type:ch20_go_t` selects the process domain. `$(…)` captures the container ID in `go_id`.
- `podman exec … /opt/go healthcheck` starts the same approved binary with a different argument inside the running container.
- `printf` prints `$?`, the status of the immediately preceding command. Zero means the health check succeeded.
- The next `exec` requests a different image file, `/usr/bin/id`. Read its error separately from the health result.
- `podman rm -f "$go_id"` stops and removes that test container. Complete any health-check retry before running this line.

</details>

Expect healthcheck exit 0 and a denial for `id`. If the HTTP listener was still starting, repeat the health probe before cleanup. A failed service start would invalidate the negative control.

## 7. Run the counter with Quadlet instead of Compose

[Chapter 8](08-quadlet.md) introduces the user generator with one container. For this two-service application, translate each Compose service into a `.container` file and each managed network into a `.network` file. The file name determines the generated systemd service name. An HTTP request follows this path:

```text
browser → SSH tunnel → VM loopback:18082 → Python:8080 → private network → Redis:6379
```

Only Python publishes a port. It connects to Redis through the DNS alias `ch20-db` on the internal network. Redis is attached only to that network. The two services run in distinct SELinux domains with separate MCS pairs and share no data directory. `Requires=` and `After=` start the database unit first. The web app returns HTTP 503 if the database cannot yet serve a request.

<details>
<summary>Read the two service definitions before installing them</summary>

**Front end — ch20-web.container**

```ini
{{#include ../examples/policy-counter/quadlet/ch20-web.container}}
```

**Database — ch20-db.container**

```ini
{{#include ../examples/policy-counter/quadlet/ch20-db.container}}
```

**Read the web unit from top to bottom.** The bracketed headings select which program understands the lines below them.

- **`[Unit]`.** `Description` gives the service a readable name. `Requires=ch20-db.service` pulls Redis into the start request. `After=` puts its startup before the web unit. Redis may still be getting ready to accept requests.
- **`[Container]`, image and identity.** `Image` names the local build and `Pull=never` requires it to exist locally. `ContainerName` gives the running container a predictable Podman name. `User=10001:10001` selects the Unix identity inside it. `SecurityLabelType` selects the SELinux process type from your module.
- **`Volume`.** Read the three fields as host source, container destination, mount options. Here the labelled Python copy appears as `/opt/ch20-python` and `ro` makes the mount read-only. Its administrator-assigned file type stays in place.
- **`Network` and `PublishPort`.** Each `Network=` attaches one network defined by a Quadlet file. The front network supports the published web endpoint; the back network connects Python to Redis. In `127.0.0.1:18082:8080`, the VM address comes first, then its listening port, then the container’s port.
- **`Secret`.** The first name selects a secret in barnbarn’s Podman store. `target=counter-password` supplies the filename under `/run/secrets`. The UID, GID and mode 0400 make it readable by the workload owner.
- **`Entrypoint` and `Exec`.** The first selects the labelled interpreter. The second supplies its arguments: `-B` suppresses Python bytecode-cache writes, and `/app/counter.py` names the application source.
- **`ReadOnly`, `ReadOnlyTmpfs` and `Tmpfs`.** The root filesystem is read-only. Automatic writable temporary mounts are disabled. This unit explicitly creates one writable memory-backed `/tmp`, limited to 16 MiB. `noexec` blocks direct launches there, `nosuid` suppresses set-ID privilege gains, and `nodev` prevents device-node use. Mode 1777 gives a shared temporary directory the sticky bit, which restricts who may remove or rename entries.
- **`DropCapability`, `NoNewPrivileges` and `PidsLimit`.** Drop all Linux capabilities, restrict new privileges across program execution, and limit the container to 64 tasks.
- **`PodmanArgs`.** Ignore volume declarations inherited from the image, cap memory and CPU, and suppress automatic forwarding of host proxy environment variables.
- **`[Service]`.** These are systemd settings. `Restart=on-failure` asks systemd to restart after a failure. `RestartSec=2` sets a two-second delay.

**Read the database unit by spotting what changes.** The repeated hardening lines have the same meanings. Read its local image and name, then follow `ch20_redis_t` to the Redis executable mounted at `/opt/ch20-redis`.

- The single `Network=` attaches only the back network. `NetworkAlias=ch20-db` gives the web service a DNS name to connect to there. There is no `PublishPort=` line.
- The database’s `Secret=` mounts a configuration file named `redis.conf`, readable by UID 10001. `WorkingDir=/tmp` sets its current directory to the bounded scratch mount.
- `Entrypoint=/opt/ch20-redis` launches the approved server. `Exec=/run/secrets/redis.conf` passes the config filename as an argument. The same UID and mode settings on the two containers’ secret files do not make the secrets shared: each unit mounts its own named secret.

The network sources use `[Network]` to describe a Podman network. `NetworkName=` supplies its runtime name. The back network also has `Internal=true`, which selects an internal network for database traffic.

Follow `SecurityLabelType=`, `Volume=` and `Entrypoint=` as one chain: choose the process domain, mount its approved file, and start that file. Both units run as UID/GID 10001 with private labels, read-only roots and bounded resources. Redis gets a temporary working directory. The lab deliberately keeps the count in memory and discards it when Redis restarts. For production, design persistence, recovery, authentication for human users, and the front end’s egress policy separately.

</details>

**Tab A · VM administrator.** Install the two container and two network definitions for the workload UID from the administrator's checkout.

```bash
cd ~/code/examples/policy-counter
units="/etc/containers/systemd/users/$(id -u barnbarn)"
sudo install -d -m 0755 "$units"
ls quadlet
sudo install -m 0644 quadlet/ch20-{web,db}.container quadlet/ch20-{front,back}.network "$units/"
```

**Tab B · workload account.** Create the secrets in the same store that runs the generated services.

```bash
cd ~/code/examples/policy-counter
bash create-secrets.sh
/usr/lib/systemd/system-generators/podman-system-generator --user --dryrun
systemctl --user daemon-reload
systemctl --user start ch20-web.service
systemctl --user is-active ch20-web.service ch20-db.service
podman inspect --format '{{.Name}} {{.ProcessLabel}}' ch20-web ch20-db
podman port ch20-web
podman port ch20-db
```

<details>
<summary>Read the installation and startup commands</summary>

1. `cd` returns tab B to the example. `bash create-secrets.sh` creates the client password and database config under separate secret names. In the Redis ACL, `~ch20:clicks` selects one key, and `+get +incr` permits reading and incrementing it. `user default off` disables the default login.
2. The administrator selects the per-UID Quadlet directory and creates it with mode 0755. `ls quadlet` shows the two container definitions and two network definitions you are about to install.
3. `install -m 0644` copies those four definitions into the generator’s search directory. Bash expands the brace lists into individual filenames.
4. The generator’s `--user --dryrun` shows the services it would generate for this user. `systemctl --user daemon-reload` actually reruns generation and reloads the definitions.
5. `start ch20-web.service` requests the web service and its dependencies. `is-active` prints one result per named service. Expect two lines reading `active`.
6. `podman inspect` prints the actual process label beside each container name. Compare the third context field with the corresponding unit’s requested type.
7. The two `podman port` commands ask which ports each container publishes on the VM. Look for `127.0.0.1:18082` on the web mapping and an empty result for the database.

</details>

The setup creates a random password in the rootless secret store and a separate Redis configuration containing its hash. The database’s default user is disabled. The application user can get and increment only `ch20:clicks`. Expect two active units, the `ch20_python_t` and `ch20_redis_t` domains, a loopback mapping for the web service, and no published mapping for Redis.

**Tab C · workstation.** Open a third terminal tab on your workstation. Set `ALMAHOST` in that tab as in [the introduction](introduction.md#connect-to-your-vm). This SSH connection forwards the browser port and stays open until you press Ctrl-C:

```bash
cd ~/code/pooo
ssh -N -o ExitOnForwardFailure=yes -o StrictHostKeyChecking=yes \
    -L 127.0.0.1:18082:127.0.0.1:18082 "almalinux@${ALMAHOST:?Set ALMAHOST first}"
```

`ssh -N` keeps a connection open solely for forwarding. `ExitOnForwardFailure=yes` reports failure to set up the forward; `StrictHostKeyChecking=yes` requires the verified VM host key. Read `-L` from left to right: listen on workstation loopback port 18082, then ask the SSH server on the VM selected by `ALMAHOST` to connect to **its own** loopback port 18082. The web browser uses the workstation end.

Open **http://127.0.0.1:18082/** in your workstation browser. On a fresh database you should see **0**. Click **Increase by one** to get **1**. Refresh: the count should still be **1**. Click again to get **2**. After the browser checks, press Ctrl-C in tab C to close the tunnel. Use tabs B and A for cleanup below.

<details>
<summary>Worked solution: explain what each click proves, and test two denials</summary>

1. The browser fetches the form with `GET /`. Python reads the key and displays zero when it is absent. A click sends `POST /increment` with the form token. Python checks the token, authenticates to Redis and sends one atomic `INCR`. It responds with a 303 redirect; the next GET displays the stored count. Refresh repeats the GET. The application source is `~/code/examples/policy-counter/counter.py`.
2. In the **Tab B · VM workload account (barnbarn)** shell, submit an invalid form and expect HTTP 403. Reload the original page and check that the count is unchanged.

```bash
curl -sS -o /dev/null -w '%{http_code}\n' -d token=wrong http://127.0.0.1:18082/increment
```

In the `curl` command, `-d` sends the form data as a POST. `-o /dev/null` discards the response body. `-w` prints the HTTP status, and `-sS` hides the progress display while keeping connection errors visible. This isolates the form-token check.

3. Using the permitted Python executable and the real client settings, try reading another key. Expect Redis’s `NoPermissionError`. This proves the client reached Redis and authenticated, then failed the key check.

```bash
podman exec ch20-web /opt/ch20-python -B -c \
  'import sys; sys.path.insert(0,"/app"); from counter import store; store.get("another-key")'
podman exec ch20-db /usr/bin/id
```

In the first probe, `podman exec` runs the approved interpreter in the existing web container. `sys.path.insert` lets Python import the application from `/app`. Importing `store` reuses the client configured with the workload’s credential. `get("another-key")` changes just the requested key. In the second probe, the database container is asked to *start a file*; this tests a different security decision.

4. The final command should receive a direct execution denial from the database container. To investigate the Python exercise’s separate SELinux denial, run `sudo ausearch --input-logs -m AVC -ts recent -i` as **VM administrator**. Match the domain, object, time and permission. The recorded Python event identified `ch20_python_t`, `container_file_t`, `/usr/bin/id` and `execute_no_trans`, with `permissive=0`. A Redis ACL error and an invalid form are application-layer decisions and need no SELinux policy change.

</details>

**If something fails.** A missing unit calls for the generator dry run and the installed Quadlet manual. For startup failures, inspect `systemctl --user status ch20-web ch20-db --no-pager` and the individual container logs as barnbarn. For HTTP 503, check both services, the private network, name resolution and the two matching secret objects. For executable permission errors compare the selected domain, mounted path, mode and file label with your CIL. Use the [chapter 6 audit exercise](06-mcs.md) to correlate an AVC before changing policy.

## 8. Remove only this lab

These commands work from new terminals as well. Reopen [tabs A and B](#open-two-terminal-tabs-on-your-workstation) if needed. For a recovery run, first confirm that the resources belong to this exercise using the checks in step 1.

**Tab B · barnbarn.** Stop the chapter services first, then the networks. Stopping Redis discards the in-memory count. A unit already removed returns `not-found` and can be skipped.

```bash
for unit in ch20-web.service ch20-db.service ch20-front-network.service ch20-back-network.service; do
    state=$(systemctl --user show "$unit" -p LoadState --value)
    if [[ $state != not-found ]]; then systemctl --user stop "$unit" || break; fi
done
```

The loop visits services before networks. `systemctl … show … -p LoadState --value` reads just the load-state value. The `if` skips a missing unit; otherwise `stop` runs. `|| break` leaves the loop if a stop fails, so you can investigate before deleting definitions.

If a stop reports an error, inspect that unit with `systemctl --user status UNIT`, substituting its name, before continuing. Check for leftover containers, including the Go test from step 6:

```bash
for cid in $(podman ps -aq); do
    podman inspect --format '{{.Id}} {{.Name}} {{.ProcessLabel}}' "$cid"
done
```

For each remaining row you recognize from this lab by its chapter 20 process type and name, paste its ID below. Skip this block if no chapter 20 container remains.

```bash
read -r -p 'Chapter 20 container ID to remove: ' cid
podman rm -f "$cid"
```

Here `read -r -p` prompts for a single ID and stores it in `cid`. `podman rm -f` stops and removes that container. Check the ID against the inventory row before you run the removal line.

**Tab A · VM administrator.** Remove the four unit sources from the per-UID directory.

```bash
units="/etc/containers/systemd/users/$(id -u barnbarn)"
sudo rm -f -- "$units"/ch20-{web,db}.container "$units"/ch20-{front,back}.network
```

**Tab B · workload account.** Reload the manager and remove the chapter networks, secrets and image tags.

```bash
systemctl --user daemon-reload
podman network rm --ignore ch20-front ch20-back
for name in ch20-password ch20-redis-conf; do
    if podman secret exists "$name"; then podman secret rm "$name"; fi
done
for tag in localhost/ch20-web:lab localhost/ch20-redis:lab; do
    if podman image exists "$tag"; then podman rmi --no-prune "$tag"; fi
done
```

The first line deletes the four named Quadlet source files; `-f` tolerates ones already absent, and `--` ends option parsing. Reloading the manager updates its generated units. `network rm --ignore` removes the two lab networks if present. The next loop checks for each named secret before deleting it. The final loop checks each chapter tag before removal; `--no-prune` preserves untagged parent images. Each `done` closes the corresponding loop.

If you pulled the upstream Redis tag solely for this exercise, you can also remove that reference with `podman rmi --no-prune docker.io/library/redis:7.4-bookworm`.

**Tab A · VM administrator (almalinux)**

```bash
fixture=/var/tmp/ch20-programs
if [[ -d $fixture && ! -L $fixture ]]; then sudo ls -laZ -- "$fixture"; fi
```

If the directory exists, check for the root-owned chapter copies named `python`, `go` and `redis`. Once confirmed, run the next block. An absent directory is normal after an earlier cleanup. If `rmdir` reports other contents, inspect them before removing the module.

```bash
if [[ -d $fixture && ! -L $fixture ]]; then
    sudo rm -f -- "$fixture"/{python,go,redis}
    sudo rmdir -- "$fixture"
fi
```

In both fixture checks, `-d` tests for a directory and `! -L` excludes a symbolic link. `ls -laZ` displays hidden entries, ownership, modes and labels. The removal block names only the three program copies. `rmdir` succeeds only when that directory is empty.

Finally list the module. If the row shows the confirmed chapter module at priority 400, remove that installation:

```bash
sudo semodule -lfull | awk '$2 == "ch20_counter"'
```

```bash
sudo semodule -X 400 -r ch20_counter
```

If the listing was empty, skip the removal command. Verify the final state:

```bash
sudo semodule -lfull | awk '$2 == "ch20_counter"'
getenforce
```

Read the last checks in order: the first listing identifies the module, `-X 400 -r` removes the copy at priority 400, and the repeated listing checks whether any copy remains. Finally `getenforce` confirms the VM’s current enforcement mode.

Expect an empty module search and `Enforcing`. Your draft remains in the directory printed by `echo "$draft"` for comparison with the source. [Recorded VM outcomes](16-vm-handoff.md#runtime-evidence) distinguish the tests run on the lab guest from the deployment design.

## 9. Confine the Verybad Rust web service

Start with the source. Verybad is a Rocket application that takes a filename or a command from an HTTP request. Suppose the server has already started and receives `GET /exec/date`. It needs to launch **the system’s date program** and read its output from a pipe. Starting a second copy of the server, running a shell, or writing a program to disk are separate operations. We can give each one a different SELinux decision.

This independent exercise uses the same two VM logins as the [opening instructions](#open-two-terminal-tabs-on-your-workstation). Finish step 8 first. The exercise builds the unmodified MIT-licensed [Verybad source at revision 61c045b](https://github.com/kushaldas/verybad/tree/61c045b9d95cac084b59f56a2477fa98239bd43f). Both VM accounts need the course’s `examples/verybad` directory. The [source transfer instructions](16-vm-handoff.md#transfer-the-sources-manually) include it. The build needs registry and Cargo access. The finished server runs in a network namespace with **only loopback** and no published port.

### What could go wrong with Unix permissions alone?

Imagine a request arrives at the **original** service. Linux sees a process running under one account. Unix permissions can tell whether that account may open a file or launch a program. They cannot tell whether a particular HTTP request has a good reason to do so.

| Where input reaches the service | What can go wrong | What boundary do we need? |
| --- | --- | --- |
| The original exec handler takes the program name and arguments from the request. | The service can start other installed programs that its account may execute and return their output to the caller. The child inherits the service’s authority. | Keep the handler unchanged. Give the running service SELinux permission to launch only the executable labeled for date. |
| A read handler opens a file and returns its contents. | A file readable by the service can become readable to an HTTP client. Even a read-only root filesystem permits this disclosure. | Distinguish public OS information, work files, and the program’s runtime dependencies from other regular files. |
| The POST handler uses `File::create`. | An existing file is truncated as soon as it is opened for writing. A service that owns two files may be able to overwrite both, even if one holds reference data. A writable mount shared with another service would put that data at risk too. | Give ordinary notes a writable type and reference data a read-only type. Use a private work directory and limit its size. |

The scope of each consequence depends on what the image contains, what is mounted, and the account’s permissions. The comparison below uses a harmless marker and a disposable note. It keeps SELinux **Enforcing** with Podman’s standard container policy for the first run, then repeats the operations with the service-specific policy. This lets you measure exactly what adding `vb20_t` changes.

### Make an inventory before writing the policy

| Request | Operations inside the original service | Decision for this lab |
| --- | --- | --- |
| `GET /` | Look up the working directory and return a description. | Allow. The working directory is `/work`. |
| `POST /note`, then `GET /note` | Create or truncate a regular file, write the request body, reopen it and read text. | Allow in a fresh private `/work`. A second POST may overwrite the first. |
| `GET /getos` | Open and read `/etc/os-release`. | Allow the image’s Debian release file. Keep the VM’s identity file outside the container. |
| `GET /.well-known/security.txt` | Open and read a second, fixed path. | Deny. Supply a real, world-readable test file so a missing file cannot explain the result. |
| `GET /exec/date` | The original handler splits the URL argument into a program and arguments, starts it, waits and reads stdout. | Allow Debian’s `/usr/bin/date` as the child executable. The caller may supply arguments to date. |
| Process startup | Launch the Rust server, load the ELF interpreter and shared libraries, use pipes, and listen for HTTP. | Allow the server as the initial executable. Allow its trusted code and libraries to be read and mapped. Only the date file type gets permission for a later direct launch. |

**Tab B · VM workload account.** Read the implementation that goes into the image:

```bash
cd ~/code/examples/verybad
cat src/main.rs
```

Follow `exec` in the Rust source. `split_whitespace()` separates the requested program from its arguments. `Command::new` asks Linux to start the named program directly, and `.arg(c)` forwards each remaining argument. The image sets `PATH=/usr/bin`, so the bare name `date` resolves to `/usr/bin/date`. The source contains no command allowlist. The read and write handlers also use the filenames they receive.

SELinux checks the **file being executed**. In the confined container, `/usr/bin/date` is a regular file labeled `vb20_date_t` by the administrator. Another path to that inode identifies the same program. A separate file containing identical bytes has its own label. The test below uses that distinction. Arguments such as `-u` still reach date, and the child runs with the same file-access restrictions as its parent. Anyone who can reach the service can still overwrite its ordinary runtime notes.

### Build the filesystem the rules will describe

The same image is used for both runs of Verybad. Keeping the application and executables identical lets you compare what the two SELinux policies permit.

This is the complete `examples/verybad/Dockerfile`. To follow the line numbers on the VM, run `nl -ba ~/code/examples/verybad/Dockerfile` in tab B.

<div class="numbered-policy">

```dockerfile
{{#include ../examples/verybad/Dockerfile}}
```

</div>

**Lines 1–5 — Build the original server.** Line 1 selects a Debian Trixie image with a Rust compiler. The digest pins that image, and `AS build` gives this stage a name for line 19. Lines 2–4 put the Cargo manifest, dependency lockfile and upstream source under `/src`. Line 5 checks the bytes of `src/main.rs` before compiling. A changed handler fails the build. That check matters here because an application-level command filter would give the experiment a different meaning. `--release` builds the optimized server and `--locked` requires Cargo to use the supplied dependency resolution.

**Lines 6–10 — Put two executable files in place for the comparison.** Inside the builder, `/image` is a staging directory. A file staged at `/image/usr/bin/date` will appear at `/usr/bin/date` in the finished container. Lines 6–7 introduce one shell step that spans several lines. `set -e` stops on a failing command and `-u` catches unset variables. Lines 8–9 use `install -D` to create the parent directories and copy the compiled server and Debian’s system date into place. Line 10 supplies the test control. The `cp -p` command creates a **separate file** with the same date bytes and Unix mode. The administrator can label one inode for execution while leaving the other with its ordinary image type.

**Lines 11–12 — Give each read test a real target.** Line 11 copies Debian’s release information with mode `0444` so the existing `/getos` handler has data to return. Line 12 creates a harmless marker for the existing security.txt handler. Reading that marker successfully before confinement proves the file exists. After confinement, a matching audit denial explains why the very same read fails.

**Lines 13–16 — Bring along what Linux needs to start the programs.** Verybad and date are dynamically linked. When Linux starts either binary, it loads an ELF interpreter, which maps the required shared libraries. Line 13 uses `ldd` on both programs to list those paths. Line 14 extracts the library and loader paths. Line 15 removes duplicates and copies the real files into `/image`, keeping their directory structure. Line 16 checks the result by running date with `/image` as its root. A missing loader could otherwise make a perfectly good date binary fail to start before you even test the policy.

**Lines 18–23 — Define what Podman starts.** `FROM scratch` starts the runtime stage with an empty filesystem. Line 19 copies in the staged tree, leaving the compiler and build tools behind. Line 20 makes a request for `date` resolve through `/usr/bin`, gives its output a consistent timezone and locale, and tells Rocket to use two workers and listen on the container’s loopback port 8000. Line 21 makes `/work` the current directory, so a request to save `note` writes to `/work/note`. Line 22 selects UID and GID 10001. Line 23 starts Verybad directly without a shell. Later, when the confined run uses an unpacked filesystem, `create.sh` supplies these runtime settings explicitly because the directory contains files while the defaults above are image metadata.

At this point the image contains both date executables. The executable restriction takes effect when the administrator installs the SELinux module, labels the files, and starts the server in the confined domain.

**Tab B · VM workload account.** Check for a previous run with `podman ps -a --filter name=ch20-verybad` and `podman images localhost/ch20-verybad`. If these are yours, use the cleanup below before starting over.

```bash
cd ~/code/examples/verybad
podman build -f Dockerfile -t localhost/ch20-verybad:lab .
```

The final `.` makes the current directory the build context, where Podman finds the files named by `COPY`. The tag `localhost/ch20-verybad:lab` is the local image name the next exercise uses.

**Where does the SELinux label go?** Directly on the container’s `/usr/bin/date`. The administrator first unpacks the image into a private directory on the VM. Inside that directory, `usr/bin/date` is a regular file with its own inode. Podman’s `--rootfs` option presents the directory as the container’s `/`. This lets us assign the label after the policy module is installed and before the service starts. A disposable check on this VM’s ordinary rootless overlay found that the mount presented one container label and rejected an individual `chcon` with “Operation not supported.” The private directory also keeps the VM’s system date and Podman’s shared image layers separate from the exercise. [Podman rootfs documentation](https://docs.podman.io/en/latest/markdown/podman-run.1.html#rootfs)

### See what the service can do before adding its SELinux rules

Use the same image and the same upstream handler for both runs. First see what the standard container domain permits when the handler requests either date executable or opens an ordinary file. The name `readonly-control` describes our intention for the file. Linux needs a permission or policy rule to enforce that intention.

**Tab B · VM workload account.** Start a disposable instance with the standard container domain. The only application data mount is an empty, bounded tmpfs at `/work`. Podman publishes no port.

```bash
podman run -d --name ch20-verybad-before --pull=never --network none \
    --userns=keep-id:uid=10001,gid=10001 --user 10001:10001 \
    --security-opt no-new-privileges --cap-drop ALL --read-only --read-only-tmpfs=false \
    --tmpfs /work:rw,noexec,nosuid,nodev,size=8m,mode=1777 \
    --umask 0077 --pids-limit 64 --memory 192m --cpus 0.5 --http-proxy=false \
    localhost/ch20-verybad:lab
podman logs ch20-verybad-before
```

**Tab A · VM administrator.** Find the PID of that exact container. Run curl in its network namespace so it can reach Rocket’s private loopback listener.

```bash
before_pid=$(cd / && sudo /usr/local/sbin/bb inspect -f '{{.State.Pid}}' ch20-verybad-before)
ps -o label,pid,comm -p "$before_pid"
base=http://127.0.0.1:8000
before() { sudo nsenter --target "$before_pid" --net curl --noproxy '*' --max-time 4 -sS "$@"; }
```

Look for `container_t` in the process label. Predict which of the following requests will reveal the marker, overwrite the note, or launch a child.

```bash
before -f "$base/exec/date"
before -f "$base/.well-known/security.txt"
before -f --data-binary reference "$base/readonly-control"
before -f --data-binary changed "$base/readonly-control"
before -f "$base/readonly-control"
before -f "$base/exec/date-control"
```

<details>
<summary>Worked solution — which requests crossed the intended boundary?</summary>

1. The date string confirms the approved executable and HTTP listener work.
2. The marker says `outside the application data set`. It came from the image’s `/etc/security.txt`. Its Unix permissions and ordinary container label permit the read, although the application only needs public OS information.
3. The first POST created a note containing `reference`. The second POST reopened that same file and truncated it. The final GET returns `changed`. This illustrates why a reference file needs its own protection even on a private volume.
4. The last request also returns a date. This establishes that `date-control` exists, has execute permission and can run through the unchanged HTTP handler. Repeat the same request after applying the custom policy.

</details>

**Tab B · VM workload account.** Once you have recorded the results, remove this container. Its tmpfs disappears with it. Keep the image for the confined run.

```bash
podman rm -f ch20-verybad-before
```

### Turn the inventory into SELinux rules

Here is the complete `examples/verybad/vb20.cil` file that the next step installs. Read the rules from top to bottom. To follow the same line numbers in **tab A** on the VM, run `nl -ba ~/code/examples/verybad/vb20.cil`.

<div class="numbered-policy">

```text
{{#include ../examples/verybad/vb20.cil}}
```

</div>

1. **Name the actor and objects, lines 1–16.** Line 2 names the running process. Line 3 allows the system role to use it. Lines 4–8 give it the existing container, MCS and networking policy memberships. Lines 9–13 distinguish the server binary, date binary, libraries, release data, and runtime data. Lines 14–16 collect those labels into a set and identify them as file types. Declaring a type creates a policy name. Applying it to an actual file is a later step.
2. **Distinguish startup from the next exec, lines 18–34.** Lines 19–23 let the launcher and workload read and map the trusted code. Line 24 grants `entrypoint` on the server when starting in `vb20_t`. Line 25 grants `execute_no_trans` on date when the server is *already* in that domain. Lines 26–31 remove inherited grants on every other target for each operation. This is why the loader can participate in ELF startup while the app cannot directly launch the loader. Lines 32–34 exclude runtime data and ordinary image files from executable mappings.
3. **Describe one read and one writable directory, lines 36–48.** Line 37 permits reading the release data. Lines 38–39 permit directory traversal and let the app add a name in its private work directory. Directory permission alone cannot create a writable file. Line 40 assigns new regular files the work type, and line 41 grants the corresponding file operations. Lines 42–44 remove inherited data reads and mappings for other regular-file types. Lines 45–48 remove file writes and directory mutations outside the work type.
4. **Keep those decisions in force, lines 50–60.** Lines 51–53 cover all target types and prevent the app from switching domain or creating executable anonymous memory. Lines 54–56 prevent relabeling, linking or rearranging the files and directories. Lines 57–60 remove creation of FIFOs, socket files and device nodes. The rules govern regular-file contents separately from the pipes and sockets the server needs for output and HTTP.

### Give the real files their types, then start the service

**Tab A · VM administrator**

```bash
cd ~/code/examples/verybad
bash prepare.sh
sesearch -A -s vb20_t -c file -p entrypoint
sesearch -A -s vb20_t -c file -p execute_no_trans
```

The helper exports the stopped course image as `barnbarn` and extracts it as the VM administrative login into a fresh directory. It installs the policy, makes the private root filesystem administrator-owned, and labels the server, date, OS identity and required libraries. It also mounts a separate, bounded tmpfs for notes. In the two policy queries, look for the server type under `entrypoint` and the date type under `execute_no_trans`.

**Tab A · VM administrator.** These are the paths on either side of the boundary. The second command below is the same label assignment made in `prepare.sh` and is safe to repeat before startup.

```bash
fs=/var/tmp/vb20-lab/rootfs
sudo chcon -t vb20_date_t "$fs/usr/bin/date"
ls -lZ "$fs/usr/bin/date" "$fs/usr/bin/date-control"
```

Only `date` should show `vb20_date_t`. The `$fs` prefix selects this disposable container’s root filesystem. Omitting it in the VM shell would select the VM’s own date binary.

**Tab B · VM workload account**

```bash
cd ~/code/examples/verybad
bash create.sh
```

Creating the container reserves a private MCS category pair. The helper sets UID/GID 10001, drops capabilities, uses the default seccomp profile, sets no-new-privileges, bounds memory, CPU and PIDs, and runs that root filesystem read-only. With `--rootfs`, Podman uses the directory contents directly, so the command explicitly sets the image’s working directory, environment and server entrypoint. It maps the workload account to UID 10001 so ordinary Unix ownership also permits writing its tmpfs.

**Tab A · VM administrator**

```bash
cd ~/code/examples/verybad
bash label-work.sh
```

Match the categories printed in tab B with those on `work`. This helper sets the private categories on the unpacked root filesystem while preserving the individual file types. It applies the work type and categories to the tmpfs and creates a same-owner test file with the read-only release type. The work mount uses the labels assigned by the administrator. Repeat this setup with fresh state when recreating the container.

**Tab B · VM workload account**

```bash
podman start ch20-verybad
podman logs ch20-verybad
```

Expect Rocket to listen on `127.0.0.1:8000` inside its private network namespace. **Tab A · VM administrator.** Define a client that enters only that network namespace. The VM’s curl binary stays outside the application filesystem.

```bash
pid=$(cd / && sudo /usr/local/sbin/bb inspect -f '{{.State.Pid}}' ch20-verybad)
ps -o label,pid,comm -p "$pid"
base=http://127.0.0.1:8000
req() { sudo nsenter --target "$pid" --net curl --noproxy '*' --max-time 4 -sS "$@"; }
```

### Predict the result, then collect the evidence

Repeat the marker read and reference-file overwrite from the standard container. Both should now be denied, while the date, OS identity and writes to ordinary notes should still work. Compare the two date requests through the unchanged handler, and find the kernel decision for each refused operation. For each SELinux denial record the source type, target type, object class, permission, and audit event number.

<details>
<summary>Worked solution — run each control and read the matching audit event</summary>

**Tab A · VM administrator.** Run these in the shell containing `req`. A successful first date also checks that the loader, libraries and response pipe work.

```bash
req -f "$base/exec/date"
req -f "$base/exec/date%20-u"
req -f "$base/getos"
req -f --data-binary first "$base/note"
req -f "$base/note"
req -f --data-binary second "$base/note"
req -f "$base/note"
sudo ls -lZ /var/tmp/vb20-lab/work/note
```

Expect a date for both exec requests. The URL-encoded space passes `-u` to the system date program. Then expect Debian’s release information and successive reads of `first` and `second`. The new file should have `vb20_work_t` and the process’s categories.

```bash
sudo stat -Lc '%d:%i %C %n' /var/tmp/vb20-lab/rootfs/usr/bin/date "/proc/$pid/root/usr/bin/date" /usr/bin/date
sudo ls -lZ "/proc/$pid/root/usr/bin/date-control" /var/tmp/vb20-lab/rootfs/usr/bin/date
sudo sha256sum "/proc/$pid/root/usr/bin/date-control" /var/tmp/vb20-lab/rootfs/usr/bin/date
req -o /dev/null -w '%{http_code}\n' "$base/exec/date-control"
req -o /dev/null -w '%{http_code}\n' "$base/.well-known/security.txt"
req -o /dev/null -w '%{http_code}\n' --data-binary changed "$base/readonly-control"
req -f "$base/readonly-control"
```

Read the `stat` output first. The private root and the running container should report the same device and inode number for date, with type `vb20_date_t`. The VM’s own `/usr/bin/date` should show a different inode and its normal system label. Next compare the test program with date. The two SHA-256 hashes and Unix execute bits should match. The approved copy carries `vb20_date_t`; the control has the ordinary image type. Expect HTTP 500 for each of the first three requests. In the original Rust code a failed launch or file operation reaches `expect` or `unwrap`. Rocket reports the handler panic as HTTP 500. Read the matching AVC to determine why the operation failed. The attempt to write takes place on a **writable** mount, on a file owned by the service with Unix mode 0600. The final read should still return `reference`. This is how to distinguish type enforcement from a read-only mount or a Unix ownership error.

For a second exec control, keep the HTTP request, executable bytes, owner and Unix execute bits identical. Temporarily give the private root filesystem’s **actual `/usr/bin/date`** the startup-only server type. This changes just the SELinux question. The subshell restores the original type on exit.

```bash
(
    set -e
    datefile=/var/tmp/vb20-lab/rootfs/usr/bin/date
    trap 'sudo chcon -t vb20_date_t "$datefile"' EXIT
    sudo chcon -t vb20_server_t "$datefile"
    req -o /dev/null -w '%{http_code}\n' "$base/exec/date"
)
req -f "$base/exec/date"
sudo ausearch --input /var/log/audit/audit.log -m AVC -ts recent -i | grep vb20_t
```

The changed label should produce HTTP 500 and restoring it should make the date work again. Match the request time and target filename against the audit records. If an interpreted search misses a record, inspect the raw log with `sudo grep 'avc:  denied' /var/log/audit/audit.log | grep vb20_t | tail -20`. The Rocket worker thread can appear as `rocket-worker-t`. Unrelated startup reads of proc files can appear in the same interval.

| Operation | Expected matching kernel evidence |
| --- | --- |
| Launch the separate `date-control` file | `vb20_t` → ordinary image file type, class `file`, denied `execute` on `date-control`. |
| Read the existing `security.txt` | `vb20_t` → ordinary image file type, class `file`, denied `read`. |
| Overwrite `readonly-control` | `vb20_t` → `vb20_release_t`, class `file`, denied `write`. |
| Launch the relabeled copy of date | `vb20_t` → `vb20_server_t`, class `file`, denied `execute_no_trans`. |

In the private-rootfs replay, events 4962, 4969, 4976 and 5001 matched these four rows in order. Record the event numbers and private categories from your own run. In an enforcing event, `permissive=0`. If a positive control fails, check the process label, file label, category pair and Unix ownership before interpreting the negative control. If you cannot match an event, record the HTTP observation and leave its cause unresolved.

</details>

### Clean up the Verybad exercise

**Tab B · workload account.** Inspect the named objects first. Stop and remove your lab container before releasing its category pair and removing its files.

```bash
podman ps -a --filter name=ch20-verybad
podman rm --force --ignore ch20-verybad
podman rmi localhost/ch20-verybad:lab
```

**Tab A · VM administrator.** Confirm that the named directory contains this lab’s `rootfs` and `work`. Unmounting `work` discards its temporary notes. Before removing the policy, compare the installed module against the course source. For a partial run, skip absent objects. Investigate a different module, a busy mount or unexpected files before proceeding.

```bash
cd ~/code/examples/verybad
sudo ls -laZ /var/tmp/vb20-lab
findmnt --mountpoint /var/tmp/vb20-lab/work
sudo semodule -lfull | awk '$2 == "vb20"'
review=$(mktemp -d)
(cd "$review" && sudo semodule -X 400 --cil -E vb20)
sudo cmp "$review/vb20.cil" vb20.cil
```

After confirming the priority-400 copy matches, run:

```bash
sudo umount /var/tmp/vb20-lab/work &&
    sudo rm -r --one-file-system -- /var/tmp/vb20-lab &&
    sudo semodule -X 400 -r vb20
sudo semodule -lfull | awk '$2 == "vb20"'
getenforce
```

Expect an empty module listing and `Enforcing`. The [VM handoff](16-vm-handoff.md) and `validation/VM-RESULTS.md` distinguish observed results from the controls you should repeat on your own system.
