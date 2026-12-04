# 21. Sign in to Flask through Tunnelbana and a SAML IdP

Can Django start the Python process it needs to serve a login and still receive *Permission denied* when it tries to start `/usr/bin/id`? Can Tunnelbana complete the same login with permission to start just one executable? You will make both predictions, sign in through a browser, and find the kernel decisions that explain the results.

Three containers run on the x86_64 Debian 13 VM you selected with `DEBIANHOST` in [the introduction](introduction.md#connect-to-your-vm). You will use the published Tunnelbana and Django images directly. Only the small Flask application needs an image build.

| In order of a browser visit | Role in this login | Address |
| --- | --- | --- |
| Flask | The **relying party** (RP). It wants a verified identity before showing the account page. | `https://rp.pooo.test:18445` |
| Tunnelbana | An OpenID Connect provider for Flask and a SAML **service provider** (SP) for Django. It connects the two protocols. | `https://proxy.pooo.test:18443` |
| Django | The SAML **identity provider** (IdP). The learner enters a password here. | `https://idp.pooo.test:18444` |

## 1. Prepare the VM and inspect the images

**VM administrator:** the default SUNET pull policy permits Docker Library only.
Before this lab, review and run `sudo python3 ~/code/scripts/allow-course-images.py`.
It adds only the Tunnelbana, Django IdP and uv repository scopes while retaining
default rejection. Registry TLS remains enabled; this does not verify image
signatures. `just identity` performs the same explicit setup.


**Workstation.** Start in the course directory. If this is the first connection, verify the SSH host key as described in [chapter 16](16-vm-handoff.md). Prepare the two VM accounts and check that the baseline services work.

```bash
cd ~/code/pooo
just deploy
just verify
just ssh
```

**VM administrator.** Check which host and policy you are about to use, then enter the workload account.

```bash
id -un
uname -m
/usr/sbin/getenforce
sudo /usr/local/sbin/barnbarn-run
```

Expect `debian`, `x86_64` and `Enforcing` before the switch. **Workload account.** In this shell, pull the two images. Inspect their startup commands before deciding which files should be executable.

```bash
cd ~/code/examples/tunnelbana
id -un
podman info --format '{{.Host.Security.Rootless}}'
proxy=docker.sunet.se/tunnelbana:0.5.1
idp=docker.io/kushaldas/django-idp:0.2.0
podman pull "$proxy"
podman pull "$idp"
podman image inspect --format '{{.Architecture}} {{json .Config.Entrypoint}} {{json .Config.Cmd}}' "$proxy" "$idp"
```

Expect `barnbarn`, `true`, and two `amd64` images. Tunnelbana starts the compiled `tunnelbana` program with a TOML configuration file. Django starts `/app/entrypoint.sh`. Read that script and the supervisor it starts. These disposable inspection commands require no keys or database.

```bash
inspect_image=(--rm --pull=never --network none --read-only --user 10001:10001
               --cap-drop=all --security-opt no-new-privileges --no-healthcheck)
podman run "${inspect_image[@]}" --entrypoint /bin/cat "$idp" /app/entrypoint.sh /app/config/serve.py
podman run "${inspect_image[@]}" --entrypoint /usr/bin/readlink "$idp" -f /app/.venv/bin/python
```

The script calls Django management commands to check signing keys, migrate SQLite and collect static files. Then `config.serve` starts the password-recovery worker and Gunicorn, the Python web server. All of that application code can run with the image’s virtual-environment Python. The second command follows the symlinks to its actual machine-code executable, `/usr/bin/python3.13`.

Now test an operation that **ordinary container policy permits**. Use the same UID, images and command that you will use for the denial test.

```bash
for image in "$proxy" "$idp"; do
  podman run "${inspect_image[@]}" --entrypoint /usr/bin/id "$image" -u
done
```

Both runs print `10001`. This proves that `id` exists, is executable by the service UID, and runs with capabilities dropped and a read-only root. Neither application needs it for login.

## 2. Decide which program each service can start

SELinux checks a **process domain** (the process type), a **file type**, and the requested permission. The distinction between two permissions matters here. When the container runtime starts a program in a service domain, SELinux checks whether its file can be an **`entrypoint`** for that domain. When an already-running process replaces itself or a child with another executable in the same domain, SELinux checks **`execute_no_trans`**. Forking a worker that continues running the same program does not require a new executable.

| Service domain | Approved initial executable | Later executable launches required |
| --- | --- | --- |
| `ch21_tunnelbana_t` | The image’s `/usr/local/bin/tunnelbana` | None. The proxy handles SAML, OIDC and TLS in the server process. |
| `ch21_idp_t` | The IdP image’s Python, labelled `ch21_idp_exec_t` | That same Python. Setup, the supervisor and its child processes use it. |
| `ch21_rp_t` | The RP image’s Python, labelled `ch21_rp_exec_t` | None. Python loads Gunicorn as a module and Gunicorn forks its worker. |

The IdP and RP interpreters have different bytes and different labels. The RP runtime uses the pinned `python:3.13-slim` base and its interpreter lives at `/usr/local/bin/python3.13`. A filename such as `python` is insufficient to identify either approved file.

Here is the proxy module installed by the lab. Read the `allow` on `ch21_tunnelbana_exec_t` first. It gives the runtime access to the approved file and lets the proxy domain enter through it. Then read the two `deny` rules for `entrypoint` and `execute_no_trans`. The first removes entry permission for every other file type. The second removes subsequent direct execution for every file type, including the proxy’s own. This matters because the container-policy attributes at the top also supply inherited permissions.

```lisp
{{#include ../examples/tunnelbana/debian-13/ch21_tunnelbana.cil}}
```

The Python module makes a different decision for each service. Find `execute_no_trans` in the IdP’s `allow`, then follow `ch21_except_idp_python` to see which targets lose that permission. For the RP, find the rule that removes it for all targets. Both domains retain the standard container MCS constraints. The final rules prevent domain changes, relabelling, and modification of the approved interpreters. A CIL `deny` removes matching permissions from the combined policy when it is compiled. [SELinux CIL access-vector rules](https://github.com/SELinuxProject/selinux/blob/main/secilc/docs/cil_access_vector_rules.md#deny)

```lisp
{{#include ../examples/tunnelbana/debian-13/ch21_python.cil}}
```

## 3. Give SELinux three identifiable executable files

Normally many executables inside an image share the same container file type. Granting that type entry permission would also admit utilities such as `id`. The lab gives SELinux three individually labelled files to distinguish. The image still supplies the application, modules, libraries and filesystem layout.

The following steps describe what `just identity` runs in section 5. On the VM, **debian** runs `install-policy.sh` from its own course copy.

1. The administrator pulls the published images into **debian’s rootless store**. For the RP it pulls the exact Python base digest from the RP Containerfile. For each image, `podman create --network none` creates a stopped container. `podman cp` copies the actual executable out of that filesystem. No application needs to run during extraction.
2. The installer loads the two reviewed CIL modules at priority 400 with `sudo semodule -X 400 -i`. This declares the new types on the VM. On a repeat run it exports each installed module and compares it with the course source.
3. Under `/var/lib/ch21-tunnelbana`, it installs root-owned copies with mode `0555`. For example, it applies `chcon -t ch21_idp_exec_t -l s0` to the staged IdP interpreter before moving it into place. Only these three files receive the executable types. The host’s own Python and its system binaries keep their original labels.
4. The administrator also installs the four Quadlet sources in the root-owned directory for barnbarn’s UID. **barnbarn** pulls the service images into its own store and builds the RP. Before starting any unit, its installer compares the SHA-256 of each executable in the workload images with the administrator’s copy. A mismatch stops deployment. This checks the bytes of the three selected files.

**Workload account.** To see what the installer copies, extract the IdP interpreter into a temporary directory of your own. Compare the SHA-256 of your copy with the file in the image. This runs the checksum utility under ordinary container policy, before involving the IdP service domain.

```bash
(
  set -e
  idp=docker.io/kushaldas/django-idp:0.2.0
  stage=$(mktemp -d)
  container=$(podman create --pull=never --network none "$idp")
  trap 'podman rm "$container" >/dev/null; rm -rf -- "$stage"' EXIT
  podman cp "$container:/usr/bin/python3.13" "$stage/idp-python"
  sha256sum "$stage/idp-python"
  podman run --rm --pull=never --network none --read-only --cap-drop=all \
    --user 10001:10001 --security-opt no-new-privileges \
    --entrypoint /usr/bin/sha256sum "$idp" /usr/bin/python3.13
)
```

The two paths differ. Expect identical hashes. The real installer performs extraction as debian, then uses administrator privileges to assign the special label to its root-owned copy. A label on one file persists independently of the image layers in Podman’s store.

A Quadlet then **bind-mounts** each approved copy read-only over the corresponding path in the container. The process sees the same executable bytes and the kernel sees the administrator-assigned type. Notice the two different mount options in the units below. An executable uses `:ro` to preserve its special type. A directory of service keys uses `:ro,Z` so Podman gives it the service’s private MCS categories. Using `:Z` on the executable would replace the type the allowlist depends on.

## 4. Connect the policy to the actual applications

Start with the **IdP**. Its upstream shell entrypoint and Gunicorn wrapper would introduce executable files outside the allowlist. The IdP Quadlet starts the virtualenv Python directly and gives it this read-only startup file. Follow `sys.executable` through the code. The Django management commands run first. The final call starts the image’s original supervisor with a Python command for Gunicorn, so the supervisor also starts its recovery worker.

```python
{{#include ../examples/tunnelbana/start-idp.py}}
```

Here is the IdP Quadlet. Follow `SecurityLabelType=` to the process domain, `Volume=...idp-python` to the real Linux executable (ELF file) and `Entrypoint=` to the virtualenv symlink that resolves to that file. The UID mapping lets the service write its SQLite database and collected static files on the private data mount. The data directory and temporary filesystem are mounted `noexec`.

```ini
{{#include ../examples/tunnelbana/quadlet/ch21-idp.container}}
```

Next, **Tunnelbana** reads TLS and signing keys, listens on port 18443 and logs to standard output. It needs no writable application directory. Its Quadlet selects the proxy domain and the approved tunnelbana executable. The image’s shell-based health command is disabled. The installer checks the HTTPS listener from outside the service.

```ini
{{#include ../examples/tunnelbana/quadlet/ch21-proxy.container}}
```

The TOML joins the two halves of the login. The OIDC frontend registers one Flask client and its exact callback. The SAML backend specifies Django’s entity ID, sign-in URL and signing certificate. It signs authentication requests and requests a persistent NameID. During deployment the installer fetches the proxy’s SP metadata over verified TLS, checks its entity and assertion consumer service (ACS), and supplies it to Django.

```toml
{{#include ../examples/tunnelbana/proxy.toml}}
```

Finally, the **Flask RP** needs its client credential, TLS key, the lab CA and a network route to Tunnelbana. Its Containerfile installs the locked dependencies with uv. At runtime the approved virtualenv interpreter starts Gunicorn with `-m gunicorn`.

```dockerfile
{{#include ../examples/tunnelbana/rp/Containerfile}}
```

The RP Quadlet mounts the corresponding Python ELF and selects the RP domain. The three units run as UID/GID 10001 with read-only roots, dropped capabilities, no-new-privileges, default seccomp and resource limits. Each publishes its own HTTPS port on VM loopback.

```ini
{{#include ../examples/tunnelbana/quadlet/ch21-rp.container}}
```

They share an internal network. Its DNS alias lets the RP reach the proxy as `proxy.pooo.test`, matching the hostname in its certificate. For a browser on the workstation, the lab launcher resolves that same name to loopback and forwards the connection over SSH.

```ini
{{#include ../examples/tunnelbana/quadlet/ch21-login.network}}
```

## 5. Deploy and inspect the running labels

**Workstation.** Open a new terminal in the course directory and run the installation described above.

```bash
cd ~/code/pooo
just identity
```

Expect three running containers, `ch21-idp`, `ch21-proxy` and `ch21-rp`. The installer creates a disposable lab CA, separate TLS certificates, signing keys, a client secret and a learner account. A repeat deployment keeps the account, keys and IdP database. The VM needs registry and package access during installation.

**Workload account.** In a fresh `just ssh` session run `sudo /usr/local/sbin/barnbarn-run`. Compare the process types, executable types and key-directory categories.

```bash
ls -lZ /var/lib/ch21-tunnelbana/{tunnelbana,idp-python,rp-python}
for role in proxy idp rp; do
  podman inspect --format '{{.Name}} {{.ProcessLabel}}' "ch21-$role"
  ls -Zd "$HOME/ch21-login/keys/$role"
done
podman top ch21-idp args
podman top ch21-rp args
```

For example, `idp-python` should have type `ch21_idp_exec_t` at level `s0`. The process has type `ch21_idp_t` and a private pair such as `s0:c486,c739`. Its key directory has type `container_file_t` and the same pair. Each of the other services gets its own pair. The process listings show that the Django supervisor, recovery worker and Gunicorn started, and that the RP has a Gunicorn worker.

## 6. Prove the executable boundary

**Workload account.** Predict the outcome before running each command. First ask the runtime to start the same `id` program that printed `10001` under ordinary container policy. Record the time so you can locate the audit events.

```bash
date -Is
for role in proxy idp rp; do
  podman exec "ch21-$role" /usr/bin/id -u
done
```

Expect three `Permission denied` errors. In each case the runtime tried to start a new process in the service domain through an ordinary image executable. This exercises **`entrypoint`**. To repeat the original pager comparison, run `/usr/bin/less --version` as the entrypoint of the disposable Tunnelbana image in section 1, then run `podman exec ch21-proxy /usr/bin/less --version`. Expect a version banner followed by a denial.

Now start **the approved interpreter** in each Python service. Have it launch a second copy of itself, then try the ordinary utility.

```bash
for role in idp rp; do
  podman exec "ch21-$role" /app/.venv/bin/python -c \
    'import subprocess,sys; subprocess.run([sys.executable, "-c", "print(42)"], check=True)'
done
for role in idp rp; do
  podman exec "ch21-$role" /app/.venv/bin/python -c \
    'import subprocess; subprocess.run(["/usr/bin/id", "-u"], check=True)'
done
```

The IdP can print `42`. The RP starts the first Python but receives `PermissionError` when it tries to launch the second. Both services receive `PermissionError` when Python tries to launch `id`. This time the caller was already inside the service domain, so the decisive permission is **`execute_no_trans`**.

**VM administrator.** Open another `just ssh` session. Read the effective grants and the recent denials.

```bash
for domain in ch21_tunnelbana_t ch21_idp_t ch21_rp_t; do
  echo "$domain"
  sesearch -A -s "$domain" -c file -p entrypoint
  sesearch -A -s "$domain" -c file -p execute_no_trans
done
sudo ausearch --input-logs -m AVC -ts recent -i | grep -E '^type=AVC .*ch21_(tunnelbana|idp|rp)_t'
```

Read the target type and permissions in each query result. Each domain should have one entrypoint type. Only the IdP query should return a grant for `execute_no_trans`. Compare that rule with the second-Python experiment.

For an audit record, take the number after the colon in `msg=audit(...:NUMBER)` and run `sudo ausearch --input-logs -a NUMBER -i`. Match the time, pathname and source categories to your test. In an `id` denial, look for the service domain in `scontext`, `container_file_t` in `tcontext`, `tclass=file`, the denied permission in braces, and `permissive=0`. In the RP’s second-Python denial the **target** is instead `ch21_rp_exec_t`. On the x86_64 VM the following two events came from the same RP. These are the fields to compare when your event numbers and categories change.

| Audit event | Caller and operation | Source and target | Decision |
| --- | --- | --- | --- |
| 5489 | `crun` starting `/usr/bin/id` through `podman exec` | `ch21_rp_t:s0:c319,c886` → `container_file_t:s0:c319,c886` | `file { entrypoint }` denied, `permissive=0` |
| 5493 | Running Python starting `/usr/local/bin/python3.13` | `ch21_rp_t:s0:c319,c886` → `ch21_rp_exec_t:s0` | `file { execute_no_trans }` denied, `permissive=0` |

In the first row the categories match and the executable has the wrong **type**. In the second row the target is the approved interpreter and the requested **permission** differs from the one used at startup.

## 7. Complete a browser login under those restrictions

**VM administrator.** Read the generated password for the disposable `learner` account when you are ready to sign in. Keep it out of transcripts.

```bash
sudo /usr/local/sbin/barnbarn-run cat /home/barnbarn/ch21-login/keys/learner.password
```

**Workstation.** The Linux browser launcher needs NSS `certutil` (Debian package `libnss3-tools`) and Google Chrome, or a Chromium executable selected with `CH21_CHROME`. From the course root run:

```bash
just identity-browser
```

1. At `rp.pooo.test`, click **Sign in**. Flask redirects the browser to Tunnelbana’s OIDC authorization endpoint with its client ID, callback, state and nonce.
2. Tunnelbana sends a SAML authentication request to Django. At **`idp.pooo.test`**, enter the learner credential. Django checks the password and returns a signed SAML assertion through the browser to `/Saml2/acs` on the proxy.
3. Tunnelbana verifies the assertion and correlates it with the pending request. It sends the browser back to Flask’s `/authorize` callback with an authorization code and state.
4. Flask-OIDC uses Authlib to check state, exchange the code using the client credential and validate the ID token. The RP checks that the UserInfo subject matches the verified subject. Look for **Signed in**, `learner@pooo.test` and a subject identifier.
5. Click **Sign out**. This clears the RP session. Django maintains its own login session. Close the browser to release the workstation ports before running the automated checks.

The launcher imports the lab CA into a temporary browser trust database. The services’ private TLS and signing keys stay on the VM. Here is the RP code responsible for the anonymous 401, the subject check and the account page. The single worker holds tokens in its session cache. The browser receives a Secure, HttpOnly session cookie.

```python
{{#include ../examples/tunnelbana/rp/app.py}}
```

**Workstation.** Install the browser once with uv and run the acceptance test from the course root. If Chromium reports missing system libraries, use Playwright’s `install-deps chromium` on this workstation.

```bash
uv run --project examples/tunnelbana/tests --frozen playwright install chromium
just identity-test
```

The first checks run on the VM. They expand the loaded SELinux rules into concrete target types, check the running process domains, compare `id` in each original image with `id` in its confined service, and exercise Python child execution. The four Playwright tests then use fresh browser contexts over SSH. They check the public metadata and JWKS, a complete sign-in and RP logout, rejection of a wrong password, and rejection of an unsolicited callback. Expect each execution check to pass, followed by `4 passed`.

## 8. Diagnose a failure and retire the lab

**Workload account.** From `just ssh` and `sudo /usr/local/sbin/barnbarn-run`, locate the first failed service.

```bash
systemctl --user is-active ch21-idp ch21-proxy ch21-rp
ss -ltn | grep -E ':(18443|18444|18445) '
for role in idp proxy rp; do podman logs --tail 10 "ch21-$role"; done
```

If a process fails at startup, compare the actual executable type with the domain’s `entrypoint` grant in section 6. If a Django setup command or worker fails later, check `execute_no_trans`. For a file read or write, check the mount mode, UID mapping and MCS pair separately. A missing unit points to its Quadlet source or generator. A TLS error points to the hostname, certificate lifetime or lab CA. For an ACS error, check SAML metadata and the VM clock. If SSH cannot bind a workstation port, close the earlier browser or test tunnel.

To pause the exercise, run `sudo /usr/local/sbin/mgr stop ch21-rp ch21-idp ch21-proxy` as debian. Run `just identity` from the workstation to resume. To retire it, first identify the containers and sources in the **VM administrator** shell.

```bash
cd "/etc/containers/systemd/users/$(id -u barnbarn)"
ls ch21-{idp,proxy,rp}.container ch21-login.network
sudo /usr/local/sbin/bb ps -a --filter name=ch21-
sudo /usr/local/sbin/mgr stop ch21-rp ch21-idp ch21-proxy ch21-login-network
sudo rm -- ch21-{idp,proxy,rp}.container ch21-login.network
sudo /usr/local/sbin/mgr daemon-reload
if sudo /usr/local/sbin/bb network exists ch21-login; then sudo /usr/local/sbin/bb network rm ch21-login; fi
sudo /usr/local/sbin/bb ps -a --filter name=ch21-
```

**VM administrator.** After the services stop, compare both installed modules with their sources. This subshell stops at a mismatch. On a match it removes the three labelled copies before removing their type declarations.

```bash
(
  set -e
  cd ~/code/examples/tunnelbana
  review=$(sudo mktemp -d /etc/selinux/sunet-pooo/review-XXXXXXXX)
  sudo chcon -t semanage_store_t "$review"
  for module in ch21_tunnelbana ch21_python; do
    sudo sh -c 'cd "$1" && semodule -X 400 --cil -E "$2"' sh "$review" "$module"
    sudo cmp "$review/$module.cil" "debian-13/$module.cil"
  done
  sudo rm -- /var/lib/ch21-tunnelbana/{tunnelbana,idp-python,rp-python}
  sudo rmdir /var/lib/ch21-tunnelbana
  sudo semodule -X 400 -r ch21_python -r ch21_tunnelbana
  sudo rm -- "$review"/{ch21_python,ch21_tunnelbana}.cil
  sudo rmdir "$review"
)
sudo semodule -lfull | awk '$2 == "ch21_tunnelbana" || $2 == "ch21_python"'
/usr/sbin/getenforce
```

Expect an empty module listing and `Enforcing`. The workload account’s `~/ch21-login` directory contains its database, private keys and learner credential. Keep it to repeat the exercise with the same identities. For a fresh enrollment, move it aside as barnbarn after stopping the services. The lab TLS certificates last 180 days.

The execution checks cover **direct starts of executable files**. An allowed Python interpreter can still run Python code and load libraries, and a compromised service can still use the credentials and network connections it needs for login. The IdP retains write access to its account database. Tunnelbana retains its signing authority. All three services share the kernel and the barnbarn manager. Separate VMs are appropriate when those authorities need independent kernel or administrator trust.
