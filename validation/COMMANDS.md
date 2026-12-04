# VM and workstation command ledger

Historical AlmaLinux Vagrant/aarch64 transcript. Do not run these commands as a Debian walkthrough. Current instructions are in `src/`; Debian observations are in [DEBIAN-RESULTS.md](DEBIAN-RESULTS.md).

Observed during the 18 November 2026 lab replay. Output is excerpted for reading. Commands requiring a shared shell retain their setup order within each chapter.

## Introduction

**VM · administrator**

```bash
cat /etc/os-release | head -n 3
```

Observed output · exit 0

```text
NAME="AlmaLinux"
VERSION="10.3 (Mauve Lion)"
RELEASE_TYPE=stable
```

The release file identifies the guest OS. Debian appears later inside the application images; this result describes the VM.

**VM · administrator**

```bash
getenforce
```

Observed output · exit 0

```text
Enforcing
```

Enforcing means the kernel applies SELinux policy to access attempts. This is the starting condition for the denial exercises.

## SELinux primer

**VM · administrator**

```bash
getenforce
```

Observed output · exit 0

```text
Enforcing
```

Enforcing means the kernel applies SELinux policy to access attempts. This is the starting condition for the denial exercises.

**VM · administrator**

```bash
sestatus
```

Observed output (excerpt) · exit 0

```text
SELinux status:                 enabled
SELinuxfs mount:                /sys/fs/selinux
SELinux root directory:         /etc/selinux
Loaded policy name:             targeted
Current mode:                   enforcing
…
Memory protection checking:     actual (secure)
Max kernel policy version:      33
```

Compare the loaded policy with the current and configured modes. Here the targeted policy is active and both modes say enforcing.

**VM · administrator**

```bash
id
```

Observed output · exit 0

```text
uid=1000(vagrant) gid=1000(vagrant) groups=1000(vagrant) context=unconfined_u:unconfined_r:unconfined_t:s0-s0:c0.c1023
```

The uid and groups describe the Linux login. The context at the end describes the same shell to SELinux.

**VM · administrator**

```bash
id -Z
```

Observed output · exit 0

```text
unconfined_u:unconfined_r:unconfined_t:s0-s0:c0.c1023
```

Read the fields left to right. The SELinux user is unconfined_u, the role is unconfined_r, and the shell’s domain is unconfined_t.

**VM · administrator**

```bash
ps -p 1 -o pid,comm,label
```

Observed output · exit 0

```text
PID COMMAND         LABEL
      1 systemd         system_u:system_r:init_t:s0
```

PID 1 is systemd. Its domain is init_t, so the service manager already has a different security identity from your login shell.

**VM · administrator**

```bash
sudo semanage login -l
```

Observed output (excerpt) · exit 0

```text
Login Name           SELinux User         MLS/MCS Range        Service
__default__          unconfined_u         s0-s0:c0.c1023       *
root                 unconfined_u         s0-s0:c0.c1023       *
```

The __default__ row supplies the SELinux identity for logins without a more specific mapping. The final field says which login service the mapping covers.

**VM · administrator**

```bash
ls -Zd /etc /var/tmp
```

Observed output · exit 0

```text
system_u:object_r:etc_t:s0 /etc
system_u:object_r:tmp_t:s0 /var/tmp
```

The third field inside each label is the type. /etc has etc_t, while /var/tmp has tmp_t. The -d option shows the directory itself.

**VM · administrator**

```bash
ls -Z /etc/passwd
```

Observed output · exit 0

```text
system_u:object_r:passwd_file_t:s0 /etc/passwd
```

The type is passwd_file_t. A file under /etc can have a more specific type than its parent directory.

**VM · administrator**

```bash
seinfo -t container_t -x
```

Observed output · exit 0

```text
Types: 1
   type container_t alias svirt_lxc_net_t,
    container_domain,
    mcs_constrained_type,
```

Types: 1 means the policy knows this type. The attributes following container_t let a single policy rule refer to a group of types; mcs_constrained_type matters in chapter 6.

**VM · administrator**

```bash
sesearch --allow -s container_t -t container_file_t -c file -p read
```

Observed output · exit 0

```text
allow svirt_sandbox_domain container_file_t:file { append create execmod execute execute_no_trans getattr ioctl link lock map open read relabelfrom relabelto rename setattr unlink watch watch_reads write };
```

Find read inside the braces. The source is expressed through the svirt_sandbox_domain attribute. This is a candidate type allowance; the actual read also depends on the process categories, path traversal and DAC.

**VM · administrator**

```bash
getsebool -a | grep '^container_'
```

Observed output (excerpt) · exit 0

```text
container_can_execstack --> off
container_connect_any --> off
container_manage_cgroup --> off
container_manage_public_content --> off
container_modify_selinux_labels --> off
…
container_use_xserver_devices --> off
container_user_exec_content --> on
```

Each line pairs a policy boolean with its current setting. For example, container_manage_cgroup being off means its conditional rules are inactive.

**VM · administrator**

```bash
sudo semanage permissive -l
```

Observed output (excerpt) · exit 0

```text
Builtin Permissive Types
dhcpc_hook_t
systemd_hibernate_resume_t
systemd_zram_generator_t
go_fdo_server_t
…
virtsecretd_t
bootupd_t
```

The VM listed built-in permissive types. The full list contained no container_t entry, so this check found no domain-level exception for the workload.

**VM · administrator**

```bash
sudo semodule -l | grep '^container'
```

Observed output · exit 0

```text
container
```

The matching module name shows that the container policy component is loaded.

**VM · administrator**

```bash
labdir=$(mktemp -d /var/tmp/selinux-primer-XXXXXXXX)
```

Observed · no terminal output · exit 0

mktemp created a private practice directory. The assignment captured its unique path in labdir, so keep this shell open for the following steps.

**VM · administrator**

```bash
page="$labdir/index.html"
```

Observed · no terminal output · exit 0

page now expands to the practice filename. Assigning the variable does not create the file.

**VM · administrator**

```bash
printf 'SELinux practice page\n' > "$page"
```

Observed · no terminal output · exit 0

Shell redirection placed the text in the practice file. The next command reads its initial mode and SELinux type.

**VM · administrator**

```bash
ls -lZ "$page"
```

Observed output · exit 0

```text
-rw-r--r--. 1 vagrant vagrant unconfined_u:object_r:user_tmp_t:s0 22 Nov 18 22:42 /var/tmp/selinux-primer-LtgrkBLt/index.html
```

The owner is vagrant and the mode is -rw-r--r--. Inside the SELinux label, user_tmp_t is the initial file type. Keep that type in mind for the relabel step.

**VM · administrator**

```bash
sudo semanage fcontext -a -t httpd_sys_content_t "$labdir/index[.]html"
```

Observed · no terminal output · exit 0

The local policy database now has an exact path rule. The brackets make the dot in index.html literal in this regular expression.

**VM · administrator**

```bash
matchpathcon "$page"
```

Observed output · exit 0

```text
/var/tmp/selinux-primer-LtgrkBLt/index.html	system_u:object_r:httpd_sys_content_t:s0
```

This is the expected context from the path database. Compare its httpd_sys_content_t type with the type ls showed on disk.

**VM · administrator**

```bash
sudo restorecon -v "$page"
```

Observed output · exit 0

```text
Relabeled /var/tmp/selinux-primer-LtgrkBLt/index.html from unconfined_u:object_r:user_tmp_t:s0 to unconfined_u:object_r:httpd_sys_content_t:s0
```

The verbose message gives the before and after labels. restorecon applied the expected type to this single file.

**VM · administrator**

```bash
matchpathcon -V "$page"
```

Observed output · exit 0

```text
/var/tmp/selinux-primer-LtgrkBLt/index.html verified.
```

Verified means the file now satisfies the expected labelling check. This is the successful control for the deliberate mismatch.

**VM · administrator**

```bash
sudo chcon -t tmp_t "$page"
```

Observed · no terminal output · exit 0

chcon assigned tmp_t directly to the file. The persistent path rule still calls for httpd_sys_content_t.

**VM · administrator**

```bash
ls -lZ "$page"
```

Observed output · exit 0

```text
-rw-r--r--. 1 vagrant vagrant unconfined_u:object_r:tmp_t:s0 22 Nov 18 22:42 /var/tmp/selinux-primer-LtgrkBLt/index.html
```

The live label now includes tmp_t. The owner and filename stayed the same across the change.

**VM · administrator**

```bash
matchpathcon -V "$page"
```

Observed output · exit 1

```text
/var/tmp/selinux-primer-LtgrkBLt/index.html has context unconfined_u:object_r:tmp_t:s0, should be system_u:object_r:httpd_sys_content_t:s0
```

The mismatch is intentional. Read the actual type before “should be” and the expected type after it. Exit 1 makes the discrepancy testable from a script.

**VM · administrator**

```bash
sudo restorecon -n -v "$page"
```

Observed output · exit 0

```text
Would relabel /var/tmp/selinux-primer-LtgrkBLt/index.html from unconfined_u:object_r:tmp_t:s0 to unconfined_u:object_r:httpd_sys_content_t:s0
```

“Would relabel” previews the repair. The -n option leaves the disk label in place.

**VM · administrator**

```bash
sudo restorecon -v "$page"
```

Observed output · exit 0

```text
Relabeled /var/tmp/selinux-primer-LtgrkBLt/index.html from unconfined_u:object_r:tmp_t:s0 to unconfined_u:object_r:httpd_sys_content_t:s0
```

The verbose relabel line records the repair from tmp_t back to httpd_sys_content_t.

**VM · administrator**

```bash
matchpathcon -V "$page"
```

Observed output · exit 0

```text
/var/tmp/selinux-primer-LtgrkBLt/index.html verified.
```

Verified means the file now satisfies the expected labelling check. This is the successful control for the deliberate mismatch.

**VM · administrator**

```bash
sudo semanage fcontext -d "$labdir/index[.]html"
```

Observed · no terminal output · exit 0

The exact temporary override has been removed from the local file-context database.

**VM · administrator**

```bash
sudo restorecon -v "$page"
```

Observed output · exit 0

```text
Warning no default label for /var/tmp/selinux-primer-LtgrkBLt/index.html
```

With the override gone, the tool reports the default available for this generated path. A warning here can accompany a successful exit.

**VM · administrator**

```bash
rm -- "$page"
```

Observed · no terminal output · exit 0

The practice file has been unlinked. The -- ends option parsing before the pathname.

**VM · administrator**

```bash
rmdir -- "$labdir"
```

Observed · no terminal output · exit 0

rmdir succeeds only when the directory is empty, so this also checks that the fixture left no other files there.

**VM · administrator**

```bash
sudo auditctl -s
```

Observed output (excerpt) · exit 0

```text
enabled 1
failure 1
pid 3656
rate_limit 0
backlog_limit 8192
…
backlog_wait_time_actual 0
loginuid_immutable 0 unlocked
```

Check enabled and lost. Enabled reports the kernel audit state; lost counts dropped audit records.

**VM · administrator**

```bash
sudo systemctl is-active auditd
```

Observed output · exit 0

```text
active
```

Active confirms that the audit daemon is running. You still need a matching event to attribute a particular denial.

**VM · administrator**

```bash
sudo ausearch --input-logs -m AVC,USER_AVC -ts recent -i
```

Observed output · exit 1

```text
<no matches>
```

An empty result means the audit search found no matching record in this window. A failed read alone cannot supply its missing subject, target and permission fields.

**VM · administrator**

```bash
sudo semanage port -l | grep '^http_port_t'
```

Observed output · exit 0

```text
http_port_t                    tcp      80, 81, 443, 488, 8008, 8009, 8443, 9000
http_port_t                    udp      80, 443
```

These rows map protocols and port numbers to the SELinux port type. A listed port may have no listener; check sockets separately.

**VM · labweb**

```bash
podman inspect training-web training-go --format '{{.Name}} {{.ProcessLabel}} {{.MountLabel}}'
```

Observed output · exit 0

```text
training-web system_u:system_r:container_t:s0:c379,c565 system_u:object_r:container_file_t:s0:c379,c565
training-go system_u:system_r:container_t:s0:c534,c853 system_u:object_r:container_file_t:s0:c534,c853
```

Compare the type and final category pair on each process with its mount label. Each app has its own pair, assigned at creation.

**VM · labweb**

```bash
ls -Zd ~/container-lab/{site,go-site}
```

Observed output · exit 0

```text
system_u:object_r:container_file_t:s0:c534,c853 /home/labweb/container-lab/go-site
system_u:object_r:container_file_t:s0:c379,c565 /home/labweb/container-lab/site
```

Match each directory’s final category pair to its app in the preceding output. This verifies the host-side labels on the two document roots.

**VM · labweb → container**

```bash
podman exec training-web cat /proc/self/attr/current
```

Observed output · exit 0

```text
system_u:system_r:container_t:s0:c379,c565
```

The kernel reports the context of the process reading this file inside the container. Find container_t and compare its categories with the host-side inspection.

**VM · administrator**

```bash
ls -Z /usr/sbin/sshd
```

Observed output · exit 0

```text
system_u:object_r:sshd_exec_t:s0 /usr/sbin/sshd
```

sshd_exec_t identifies the type of the SSH daemon executable on disk.

**VM · administrator**

```bash
matchpathcon /usr/sbin/sshd
```

Observed output · exit 0

```text
/usr/sbin/sshd	system_u:object_r:sshd_exec_t:s0
```

The default path rule also specifies sshd_exec_t. Compare it with the live label from ls.

**VM · administrator**

```bash
sesearch --type_transition -s init_t -t sshd_exec_t -c process
```

Observed output · exit 0

```text
type_transition init_t sshd_exec_t:process sshd_t;
```

Read the rule as a transition. A process in init_t executing a file of type sshd_exec_t can enter the sshd_t process domain.

**VM · administrator**

```bash
seinfo -r system_r
```

Observed output · exit 0

```text
Roles: 1
   system_r
```

Roles: 1 means system_r exists in the installed policy. It is the role seen in PID 1’s context.

**VM · administrator**

```bash
sudo semanage user -l
```

Observed output (excerpt) · exit 0

```text
Labeling   MLS/       MLS/
SELinux User    Prefix     MCS Level  MCS Range                      SELinux Roles
guest_u         user       s0         s0                             guest_r
root            user       s0         s0-s0:c0.c1023                 system_r staff_r sysadm_r unconfined_r
staff_u         user       s0         s0-s0:c0.c1023                 system_r staff_r sysadm_r unconfined_r
…
user_u          user       s0         s0                             user_r
xguest_u        user       s0         s0                             xguest_r
```

Each row links an SELinux user to a range and permitted roles. semanage login in the earlier step supplies the Linux-login side of this relationship.

**VM · administrator**

```bash
sudo semanage boolean -l | grep '^container_manage_cgroup'
```

Observed output · exit 0

```text
container_manage_cgroup        (off  ,  off)  Allow container to manage cgroup
```

The two values in parentheses show the current setting and its persistent default. The description names the permission family controlled by this switch.

**VM · administrator**

```bash
sudo semanage module -l | grep '^container '
```

Observed output · exit 0

```text
container                 200       pp
```

The module listing gives its name, priority and format. Priority matters when multiple instances of a policy module exist.

**VM · administrator**

```bash
namei -l /etc/passwd
```

Observed output · exit 0

```text
f: /etc/passwd
dr-xr-xr-x root root /
drwxr-xr-x root root etc
-rw-r--r-- root root passwd
```

Read down the rows in path order. A process must traverse both directories before the file’s own mode bits matter.

**VM · administrator**

```bash
findmnt -T /etc/passwd -no TARGET,FSTYPE
```

Observed output · exit 0

```text
/ xfs
```

The first field is the mount point covering the file; the second identifies the filesystem providing it.

## Chapter 1

**VM · labweb → container**

```bash
podman exec training-web id -u
```

Observed output · exit 0

```text
10001
```

10001 is the running application UID inside the container. Compare it with the workload account’s host UID in chapter 3.

**VM · labweb → container**

```bash
podman exec training-web uname -r
```

Observed output · exit 0

```text
6.12.0-55.40.1.el10_0.aarch64
```

Record the kernel release seen by this container process. The next command asks the guest OS the same question.

**VM · labweb**

```bash
uname -r
```

Observed output · exit 0

```text
6.12.0-55.40.1.el10_0.aarch64
```

The matching releases illustrate the shared kernel boundary between this guest and its containers.

## Chapter 2

**VM · administrator**

```bash
cat /etc/os-release
```

Observed output (excerpt) · exit 0

```text
NAME="AlmaLinux"
VERSION="10.3 (Mauve Lion)"
RELEASE_TYPE=stable
ID="almalinux"
ID_LIKE="rhel centos fedora"
…
REDHAT_SUPPORT_PRODUCT_VERSION="10.3"
SUPPORT_END=2035-06-01
```

The release file identifies the guest OS. Debian appears later inside the application images; this result describes the VM.

**VM · administrator**

```bash
uname -r
```

Observed output · exit 0

```text
6.12.0-55.40.1.el10_0.aarch64
```

This is the running kernel release. Compare it with installed kernel RPMs before reasoning about a kernel warning.

**VM · administrator**

```bash
uname -m
```

Observed output · exit 0

```text
aarch64
```

aarch64 identifies the guest CPU architecture. The Go installer selects the Linux arm64 build for it.

**VM · administrator**

```bash
sudo dnf check-upgrade --refresh
```

Observed output · exit 0

```text
AlmaLinux 10 - AppStream                        4.8 kB/s | 3.8 kB     00:00
AlmaLinux 10 - BaseOS                           5.0 kB/s | 3.8 kB     00:00
AlmaLinux 10 - CRB                              5.0 kB/s | 3.8 kB     00:00
AlmaLinux 10 - Extras                           4.3 kB/s | 3.3 kB     00:00
Security: kernel-core-6.12.0-264.16.1.el10_3.aarch64 is an installed security update
Security: kernel-core-6.12.0-55.40.1.el10_0.aarch64 is the currently running version
```

Exit 0 means DNF found no upgrade to install. The two Security lines explain a separate condition: the newer security kernel is already installed, but the VM is running the older kernel.

**VM · administrator**

```bash
sudo dnf install podman container-selinux policycoreutils-python-utils \
  setools-console audit firewalld curl python3
```

Observed output (excerpt) · exit 0

```text
Package podman-7:6.1.1-1.el10_3.alma.1.aarch64 is already installed.
Package setools-console-4.7.1-1.1.el10_3.aarch64 is already installed.
Nothing to do.
Complete!
```

The transaction reports whether the lab packages were already installed or needed changes. Read its final transaction result.

**VM · administrator**

```bash
getenforce
```

Observed output · exit 0

```text
Enforcing
```

Enforcing means the kernel applies SELinux policy to access attempts. This is the starting condition for the denial exercises.

**VM · administrator**

```bash
sestatus
```

Observed output (excerpt) · exit 0

```text
SELinux status:                 enabled
SELinuxfs mount:                /sys/fs/selinux
SELinux root directory:         /etc/selinux
Loaded policy name:             targeted
Current mode:                   enforcing
…
Memory protection checking:     actual (secure)
Max kernel policy version:      33
```

Compare the loaded policy with the current and configured modes. Here the targeted policy is active and both modes say enforcing.

**VM · administrator**

```bash
rpm -q podman container-selinux selinux-policy-targeted systemd crun conmon
```

Observed output · exit 0

```text
podman-6.1.1-1.el10_3.alma.1.aarch64
container-selinux-2.250.0-1.el10.noarch
selinux-policy-targeted-42.1.27-2.el10_3.2.noarch
systemd-257-33.el10.alma.2.aarch64
crun-1.30.1-2.el10_2.aarch64
conmon-2.2.1-4.el10.aarch64
```

Each line identifies an installed RPM build. Multiple kernel-core lines can coexist; uname identifies the one in use.

**VM · administrator**

```bash
findmnt -no FSTYPE /sys/fs/cgroup
```

Observed output · exit 0

```text
cgroup2
```

cgroup2 means the unified cgroup hierarchy is mounted here. The resource lab reads controller values from that hierarchy.

**VM · administrator**

```bash
sudo systemctl is-active firewalld
```

Observed output · exit 0

```text
active
```

Active means firewalld is currently running. The zone query below identifies where its rules apply.

**VM · administrator**

```bash
sudo systemctl status auditd --no-pager
```

Observed output (excerpt) · exit 0

```text
● auditd.service - Security Audit Logging Service
     Loaded: loaded (/usr/lib/systemd/system/auditd.service; enabled; preset: enabled)
     Active: active (running) since Wed 2026-11-18 22:04:50 UTC; 38min ago
 Invocation: 0920d843892946df8f4406746f1a32a8
       Docs: man:auditd(8)
…
Nov 18 22:05:35 localhost.localdomain auditd[3656]: Terminating plugins
Nov 18 22:05:35 localhost.localdomain sedispatch[6189]: sedispatch is exiting on stdin EOF
```

Read Active and the main process line for auditd. This checks the service that collects the audit records queried in the primer.

**VM · administrator**

```bash
sudo firewall-cmd --get-active-zones
```

Observed output · exit 0

```text
public (default)
  interfaces: enp0s1 enp0s2
```

Interfaces appear beneath their active zone. Use the observed interface-to-zone mapping when reviewing ingress.

**VM · administrator**

```bash
sudo ss -lntup
```

Observed output (excerpt) · exit 0

```text
Netid State  Recv-Q Send-Q Local Address:Port Peer Address:PortProcess
tcp   LISTEN 0      128        127.0.0.1:8080      0.0.0.0:*    users:(("pasta",pid=37486,fd=153))
tcp   LISTEN 0      128          0.0.0.0:22        0.0.0.0:*    users:(("sshd",pid=21935,fd=7))
tcp   LISTEN 0      128             [::]:22           [::]:*    users:(("sshd",pid=21935,fd=8))
```

Read the local address and port together. A loopback bind restricts local ingress; a wildcard address listens across interfaces of that address family.

**VM · labweb**

```bash
bash scripts/collect-host-info.sh > host-inventory.txt 2>&1
```

Observed · no terminal output · exit 0

Standard output and errors went to host-inventory.txt. Review this local inventory before sharing it.

## Chapter 3

**VM · administrator**

```bash
id -u labweb >/dev/null 2>&1 || sudo useradd --create-home --shell /bin/bash labweb
```

Observed · no terminal output · exit 0

The initial lookup succeeded for the existing lab account on this VM. On a fresh guest the fallback creates it with its own home.

**VM · administrator**

```bash
id labweb
```

Observed output · exit 0

```text
uid=1001(labweb) gid=1001(labweb) groups=1001(labweb)
```

The UID and GID identify labweb on the host. Check its supplementary groups for unexpected administrative membership.

**VM · administrator**

```bash
sudo grep '^labweb:' /etc/subuid /etc/subgid
```

Observed output · exit 0

```text
/etc/subuid:labweb:589824:65536
/etc/subgid:labweb:589824:65536
```

The fields give the account, first subordinate ID and range length. Rootless user namespaces map additional container identities into these ranges.

**VM · administrator**

```bash
sudo loginctl enable-linger labweb
```

Observed · no terminal output · exit 0

Linger lets the user manager remain available after the last interactive logout.

**VM · labweb**

```bash
id
```

Observed output · exit 0

```text
uid=1001(labweb) gid=1001(labweb) groups=1001(labweb) context=unconfined_u:unconfined_r:unconfined_t:s0-s0:c0.c1023
```

This shell belongs to labweb. Rootless Podman commands here use that account’s image and container storage.

**VM · labweb**

```bash
systemctl --user status --no-pager
```

Observed output (excerpt) · exit 0

```text
● localhost.localdomain
    State: degraded
    Units: 113 loaded (incl. loaded aliases)
     Jobs: 0 queued
   Failed: 1 units
…
             └─podman-pause-182ba87f.scope
               └─22967 catatonit -P
```

The user manager reported degraded and one failed unit at this point in the exercise. Exit 0 means the status query ran successfully. The later HTTP and service checks test the application directly.

**VM · labweb**

```bash
podman info --debug
```

Observed output (excerpt) · exit 0

```text
  networkBackend: netavark
  rootlessNetworkCmd: pasta
    rootless: true
    selinuxEnabled: true
```

Look for rootless, selinuxEnabled, networkBackend and rootlessNetworkCmd. They describe this account’s engine configuration on this VM.

**VM · labweb**

```bash
podman unshare cat /proc/self/uid_map
```

Observed output · exit 0

```text
0       1001          1
         1     589824      65536
```

Inside UID 0 maps to host UID 1001. Inside UIDs starting at 1 map to host IDs starting at 589824. Apply the offset: container UID 10001 is host UID 599824 on this VM.

**VM · labweb**

```bash
podman unshare cat /proc/self/gid_map
```

Observed output · exit 0

```text
0       1001          1
         1     589824      65536
```

Read the same columns for groups. Container GID 0 maps to host GID 1001, and container GID 10001 maps to host GID 599824. File group ownership uses this second mapping.

**VM · labweb**

```bash
mkdir -p "$HOME/container-lab/site"
```

Observed · no terminal output · exit 0

The directory now exists for the next step. mkdir -p also succeeds when an earlier run already created it.

**VM · labweb**

```bash
chmod 755 "$HOME/container-lab/site"
```

Observed · no terminal output · exit 0

Mode 0755 lets other identities traverse and read this directory while reserving changes to its owner.

**VM · labweb**

```bash
printf 'Hello from a contained training service\n' > "$HOME/container-lab/site/index.html"
```

Observed · no terminal output · exit 0

The shell wrote these bytes into the named host file. Later requests or canary reads give you a direct comparison with that content.

**VM · labweb**

```bash
printf 'ok\n' > "$HOME/container-lab/site/healthz"
```

Observed · no terminal output · exit 0

The shell wrote these bytes into the named host file. Later requests or canary reads give you a direct comparison with that content.

**VM · labweb**

```bash
chmod 644 "$HOME/container-lab/site/"{index.html,healthz}
```

Observed · no terminal output · exit 0

Mode 0644 allows ordinary file reads while reserving writes to the owner. SELinux and mount flags still apply.

## Chapter 4

**VM · labweb**

```bash
podman pull docker.io/library/debian:13
```

Observed output · exit 0

```text
Trying to pull docker.io/library/debian:13...
Getting image source signatures
Copying blob sha256:23b69c48ce5c2a6fb0681d959fa700427ad2a7cf7e6be5d25249170a1853d7ad
Copying config sha256:fed135679c98b17d66a68b7569f030c17cb6a27b5186073abc2bc045da1d2e9b
Writing manifest to image destination
fed135679c98b17d66a68b7569f030c17cb6a27b5186073abc2bc045da1d2e9b
```

The pull resolves the Debian 13 tag into this account’s image store. Record the resolved digest before building.

**VM · labweb**

```bash
BASE_IMAGE=$(podman image inspect docker.io/library/debian:13 --format '{{index .RepoDigests 0}}')
```

Observed · no terminal output · exit 0

The assignment saves the repository digest in BASE_IMAGE. Command substitution captures stdout, so print the variable in the next step.

**VM · labweb**

```bash
printf '%s\n' "$BASE_IMAGE"
```

Observed output · exit 0

```text
docker.io/library/debian@sha256:9c6e381421d0f48d1b8133e573f33c185ee16cbf505eda9c4a8a4791b25ea8a6
```

The part after @ identifies the fetched content. Reusing this reference pins the base even if the registry tag later moves.

**VM · labweb**

```bash
: "${BASE_IMAGE:?Set BASE_IMAGE to the digest reference from inspect}"
```

Observed · no terminal output · exit 0

The shell checked that BASE_IMAGE was set and nonempty. A missing value would stop the build instructions here.

**VM · labweb**

```bash
podman build -f examples/web/Dockerfile --build-arg BASE_IMAGE="$BASE_IMAGE" \
  -t localhost/training-web:lab examples/web
```

Observed output (excerpt) · exit 0

```text
STEP 1/7: FROM docker.io/library/debian@sha256:9c6e381421d0f48d1b8133e573f33c185ee16cbf505eda9c4a8a4791b25ea8a6
COMMIT localhost/training-web:lab
Successfully tagged localhost/training-web:lab
Successfully tagged localhost/training-web:candidate
Successfully tagged localhost/training-web:previous
2e45d21bb85bea5c9b74e693ed4dcd7b418c3394626b1890d704747de060bfe4
```

The build applies the named Dockerfile to the given directory and tags the result in the workload account. Cached steps can make later builds much shorter.

**VM · labweb**

```bash
podman image inspect localhost/training-web:lab --format '{{.Id}}'
```

Observed output · exit 0

```text
2e45d21bb85bea5c9b74e693ed4dcd7b418c3394626b1890d704747de060bfe4
```

This ID identifies the resulting Python image in local storage. Rebuilding after an input change can produce a different ID.

**VM · labweb**

```bash
podman run -d --name training-web \
  --user 10001:10001 \
  --publish 127.0.0.1:8080:8080 \
  --volume "$HOME/container-lab/site:/srv/site:ro,Z" \
  localhost/training-web:lab
```

Observed output · exit 0

```text
f8f2f58b7426e3ad36878017b6cdc1f5797baedc4fa224009282ad95e94bcabe
```

The ID names this detached Python container. The publish flag binds VM loopback port 8080 to container port 8080. The next request checks whether the server has started answering.

**VM · labweb**

```bash
bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:8080/
```

Observed output · exit 0

```text
curl: (56) Recv failure: Connection reset by peer
Hello from a contained training service
```

The returned body came through the published loopback port. The helper retries during startup, so a transient connection error may precede the successful response.

**VM · labweb**

```bash
bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:8080/healthz
```

Observed output · exit 0

```text
ok
```

The returned body came through the published loopback port. The helper retries during startup, so a transient connection error may precede the successful response.

**VM · labweb**

```bash
podman ps
```

Observed output · exit 0

```text
CONTAINER ID  IMAGE                       COMMAND               CREATED       STATUS       PORTS                     NAMES
f8f2f58b7426  localhost/training-web:lab  python3 -B -m htt...  1 second ago  Up 1 second  127.0.0.1:8080->8080/tcp  training-web
```

Read the row for training-web. Its status describes the running instance and PORTS shows the host-to-container mapping.

**VM · labweb**

```bash
podman logs training-web
```

Observed output · exit 0

```text
192.168.64.7 - - [18/Nov/2026 22:43:01] "GET / HTTP/1.1" 200 -
192.168.64.7 - - [18/Nov/2026 22:43:01] "GET /healthz HTTP/1.1" 200 -
```

This is the container log visible to the workload account. If it prints nothing, check the administrator’s unit journal and test HTTP directly.

**VM · labweb**

```bash
podman inspect training-web
```

Observed output (excerpt) · exit 0

```text
          "ImageName": "localhost/training-web:lab",
          "ProcessLabel": "system_u:system_r:container_t:s0:c170,c559",
               "User": "10001:10001",
               "ReadonlyRootfs": false,
```

These fields come from the created container. Compare its image, user and runtime settings with the flags or unit source used to launch it.

**VM · labweb**

```bash
podman stop training-web
```

Observed output · exit 0

```text
training-web
```

Podman finished stopping this named container. Its image and bind-mounted content remain available for the next exercise.

**VM · labweb**

```bash
podman rm training-web
```

Observed output · exit 0

```text
training-web
```

The stopped container was removed, freeing its name for the next run.

**Workstation**

```bash
ssh -i .local/vagrant_insecure_key -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -N -L 127.0.0.1:18080:127.0.0.1:8080 vagrant@192.168.64.7
```

Observed · no terminal output · exit 0

SSH holds the local forwarding socket while the session is open. A request to workstation port 18080 reaches port 8080 on VM loopback. End the tunnel with Ctrl-C.

**VM · administrator**

```bash
cd ~/code
```

Observed · no terminal output · exit 0

The shell now works in the VM build account’s code directory. Later relative source paths start here.

**VM · administrator**

```bash
bash scripts/install-go.sh
```

Observed output · exit 0

```text
go version go1.27.4 linux/arm64
```

The installer reports the Go version selected for this guest. It reuses an already installed release when available.

**VM · administrator**

```bash
bash -lc 'command -v go && go version'
```

Observed output · exit 0

```text
/home/vagrant/.local/bin/go
go version go1.27.4 linux/arm64
```

The first line shows where a fresh login shell finds go. The version line identifies the compiler, OS and architecture.

**VM · administrator**

```bash
CGO_ENABLED=0 ~/.local/bin/go build -trimpath -o examples/go/web examples/go/main.go
```

Observed · no terminal output · exit 0

The compiler wrote the executable to examples/go/web. CGO_ENABLED=0 builds this standard-library program without a cgo dependency.

**VM · administrator**

```bash
sudo install -o labweb -g labweb -m 0755 examples/go/web /home/labweb/code/examples/go/web
```

Observed · no terminal output · exit 0

install copied the executable into labweb’s build context with executable permissions and workload-account ownership.

**VM · labweb**

```bash
podman build -f examples/go/Dockerfile --build-arg BASE_IMAGE="$BASE_IMAGE" -t localhost/training-go:lab examples/go
```

Observed output (excerpt) · exit 0

```text
STEP 1/5: FROM docker.io/library/debian@sha256:9c6e381421d0f48d1b8133e573f33c185ee16cbf505eda9c4a8a4791b25ea8a6
COMMIT localhost/training-go:lab
Successfully tagged localhost/training-go:lab
Successfully tagged localhost/training-go:candidate
Successfully tagged localhost/training-go:previous
0caea76dbd209cc7e2ba13f156422e8ef40e3f6bc07471c6b0636f43fa81a1d4
```

The build applies the named Dockerfile to the given directory and tags the result in the workload account. Cached steps can make later builds much shorter.

**Workstation**

```bash
curl -fsS --max-time 2 http://127.0.0.1:18080/
```

Observed output · exit 0

```text
Hello from a contained training service
```

The Python greeting arrived over the SSH forward. The client connected to a workstation loopback port; SSH carried the request to VM loopback.

## Chapter 5

**VM · labweb**

```bash
podman run -d --name training-web --user 10001:10001 \
  -p 127.0.0.1:8080:8080 \
  -v "$HOME/container-lab/site:/srv/site:ro,Z" localhost/training-web:lab
```

Observed output · exit 0

```text
3042751c9ecd97a20d8dd4a48290ca90d4ce2d01fcd99a2c6b5e1bc14ebe52d9
```

The long value is the new container ID. Detached startup returns before the application or probe has necessarily completed its work.

**VM · labweb**

```bash
podman inspect training-web --format '{{.ProcessLabel}} {{.MountLabel}}'
```

Observed output · exit 0

```text
system_u:system_r:container_t:s0:c14,c372 system_u:object_r:container_file_t:s0:c14,c372
```

The first context belongs to the process and the second describes the mount label. Compare the domain and object type, then the final category pair.

**VM · labweb**

```bash
ls -Zd "$HOME/container-lab/site"
```

Observed output · exit 0

```text
system_u:object_r:container_file_t:s0:c14,c372 /home/labweb/container-lab/site
```

Find container_file_t and the final category pair on this host object. Compare those categories with the intended reader’s process label.

**VM · labweb**

```bash
ls -Z "$HOME/container-lab/site/index.html"
```

Observed output · exit 0

```text
system_u:object_r:container_file_t:s0:c14,c372 /home/labweb/container-lab/site/index.html
```

Find container_file_t and the final category pair on this host object. Compare those categories with the intended reader’s process label.

**VM · labweb → container**

```bash
podman exec training-web cat /proc/self/attr/current
```

Observed output · exit 0

```text
system_u:system_r:container_t:s0:c14,c372
```

The kernel reports the context of the process reading this file inside the container. Find container_t and compare its categories with the host-side inspection.

**VM · labweb**

```bash
podman stop training-web
```

Observed output · exit 0

```text
training-web
```

Podman finished stopping this named container. Its image and bind-mounted content remain available for the next exercise.

**VM · labweb**

```bash
podman rm training-web
```

Observed output · exit 0

```text
training-web
```

The stopped container was removed, freeing its name for the next run.

## Chapter 6

**VM · labweb**

```bash
mkdir -p "$HOME/container-lab/mcs-private"
```

Observed · no terminal output · exit 0

The directory now exists for the next step. mkdir -p also succeeds when an earlier run already created it.

**VM · labweb**

```bash
chmod 755 "$HOME/container-lab/mcs-private"
```

Observed · no terminal output · exit 0

Mode 0755 lets other identities traverse and read this directory while reserving changes to its owner.

**VM · labweb**

```bash
printf 'fake tenant A record\n' > "$HOME/container-lab/mcs-private/canary"
```

Observed · no terminal output · exit 0

The shell wrote these bytes into the named host file. Later requests or canary reads give you a direct comparison with that content.

**VM · labweb**

```bash
chmod 644 "$HOME/container-lab/mcs-private/canary"
```

Observed · no terminal output · exit 0

Mode 0644 allows ordinary file reads while reserving writes to the owner. SELinux and mount flags still apply.

**VM · labweb**

```bash
podman run -d --name mcs-owner --network none --user 10001:10001 \
  --cap-drop all --security-opt no-new-privileges \
  -v "$HOME/container-lab/mcs-private:/probe:ro,Z" \
  localhost/training-web:lab sleep infinity
```

Observed output · exit 0

```text
900ca63989054d7436fe5990837a6ef8c5bb1c5e1c506356e5c7e948c96dbc1d
```

The ID belongs to the owner probe. Its private :Z mount gives the canary the owner’s categories. Leave this process running so its categories stay allocated.

**VM · labweb → container**

```bash
podman exec mcs-owner cat /probe/canary
```

Observed output · exit 0

```text
fake tenant A record
```

The owner read the known canary bytes. This positive control establishes that the mount, path and ordinary read permissions work.

**VM · labweb**

```bash
podman inspect mcs-owner --format '{{.ProcessLabel}}'
```

Observed output · exit 0

```text
system_u:system_r:container_t:s0:c780,c955
```

Record this process’s category pair. The useful comparison is with the other live reader and the unchanged file label.

**VM · labweb**

```bash
ls -lZ "$HOME/container-lab/mcs-private/canary"
```

Observed output · exit 0

```text
-rw-r--r--. 1 labweb labweb system_u:object_r:container_file_t:s0:c780,c955 21 Nov 18 22:43 /home/labweb/container-lab/mcs-private/canary
```

Find container_file_t and the final category pair on this host object. Compare those categories with the intended reader’s process label.

**VM · labweb**

```bash
podman run -d --name mcs-other --network none --user 10001:10001 \
  --cap-drop all --security-opt no-new-privileges \
  -v "$HOME/container-lab/mcs-private:/probe:ro" \
  localhost/training-web:lab sleep infinity
```

Observed output · exit 0

```text
2ab2872c57bd30f218e1d93dbcc32702bee6c91a56963a1aa9e730c5276b56c2
```

This is a second process with the same image, UID and mount source. Its read-only mount omits Z so that starting it preserves the owner’s label on the canary.

**VM · labweb**

```bash
podman inspect mcs-other --format '{{.ProcessLabel}}'
```

Observed output · exit 0

```text
system_u:system_r:container_t:s0:c724,c938
```

Record this process’s category pair. The useful comparison is with the other live reader and the unchanged file label.

**VM · labweb → container**

```bash
podman exec mcs-other cat /probe/canary
```

Observed output · exit 1

```text
cat: /probe/canary: Permission denied
```

Exit 1 and Permission denied are the expected negative result. The owner read the same bytes as UID 10001, and the canary remained mode 0644. Compare the two process labels above.

**VM · administrator**

```bash
sudo ausearch --input-logs -m AVC,USER_AVC -ts recent -i
```

Observed output · exit 1

```text
<no matches>
```

An empty result means the audit search found no matching record in this window. A failed read alone cannot supply its missing subject, target and permission fields.

**VM · labweb**

```bash
OWNER_LABEL=$(podman inspect mcs-owner --format '{{.ProcessLabel}}')
```

Observed · no terminal output · exit 0

The shell captured the live owner’s complete process context. Keeping that container running preserves its allocated level for this test.

**VM · labweb**

```bash
OWNER_LEVEL=$(printf '%s\n' "$OWNER_LABEL" | cut -d: -f4-)
```

Observed · no terminal output · exit 0

cut retained the level and categories after the third colon. The next step checks the expected shape before reuse.

**VM · labweb**

```bash
case "$OWNER_LEVEL" in
  s0:c*,c*) ;;
  *) printf 'Unexpected label; stop and inspect\n'; exit 1 ;;
esac
```

Observed · no terminal output · exit 0

The level matched the two-category pattern. An unexpected format would print a warning and stop this shell.

**VM · labweb**

```bash
podman run --rm --network none --user 10001:10001 \
  --cap-drop all --security-opt no-new-privileges \
  --security-opt "label=level:$OWNER_LEVEL" \
  -v "$HOME/container-lab/mcs-private:/probe:ro" \
  localhost/training-web:lab cat /probe/canary
```

Observed output · exit 0

```text
fake tenant A record
```

The probe read the same canary after adopting the owner’s level. Read this alongside the failed different-category probe and the audit search.

**VM · labweb**

```bash
podman rm -f mcs-other mcs-owner
```

Observed output · exit 0

```text
time="2026-11-18T22:43:14Z" level=warning msg="StopSignal SIGINT failed to stop container mcs-owner in 10 seconds, resorting to SIGKILL"
time="2026-11-18T22:43:14Z" level=warning msg="StopSignal SIGINT failed to stop container mcs-other in 10 seconds, resorting to SIGKILL"
mcs-owner
mcs-other
```

Only the two named experimental readers were removed. The list of names identifies the cleanup targets.

**VM · labweb**

```bash
rm "$HOME/container-lab/mcs-private/canary"
```

Observed · no terminal output · exit 0

This removes the disposable canary or its now-empty directory. No application content is involved.

**VM · labweb**

```bash
rmdir "$HOME/container-lab/mcs-private"
```

Observed · no terminal output · exit 0

This removes the disposable canary or its now-empty directory. No application content is involved.

**VM · labweb**

```bash
unset OWNER_LABEL OWNER_LEVEL
```

Observed · no terminal output · exit 0

The experiment’s saved label variables are cleared from this shell.

## Chapter 7

**VM · labweb**

```bash
podman run -d --name training-web --user 10001:10001 \
  --publish 127.0.0.1:8080:8080 \
  --volume "$HOME/container-lab/site:/srv/site:ro,Z" \
  --read-only --read-only-tmpfs=false \
  --tmpfs /tmp:rw,noexec,nosuid,nodev,size=16m,mode=1777 \
  --cap-drop all --security-opt no-new-privileges \
  --pids-limit 64 --memory 256m --cpus 0.5 \
  --http-proxy=false --log-driver journald \
  localhost/training-web:lab
```

Observed output · exit 0

```text
3a0ac113fc2184be4309a7586066d140eed3cf008fc04bca7013b6a67ef3ebec
```

The long value is the new container ID. Detached startup returns before the application or probe has necessarily completed its work.

**VM · labweb**

```bash
bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:8080/healthz
```

Observed output · exit 0

```text
curl: (56) Recv failure: Connection reset by peer
ok
```

The returned body came through the published loopback port. The helper retries during startup, so a transient connection error may precede the successful response.

**VM · labweb → container**

```bash
podman exec training-web sh -c 'id; grep -E "^(CapEff|NoNewPrivs|Seccomp):" /proc/1/status'
```

Observed output · exit 0

```text
uid=10001(10001) gid=10001(10001) groups=10001(10001)
CapEff:	0000000000000000
NoNewPrivs:	1
Seccomp:	2
```

UID and GID are both 10001. The all-zero CapEff mask means there are no effective capabilities, NoNewPrivs 1 prevents privilege gain across exec, and Seccomp 2 means filter mode.

**VM · labweb → container**

```bash
podman exec training-web sh -c 'touch /app/should-fail'
```

Observed output · exit 1

```text
touch: cannot touch '/app/should-fail': Read-only file system
```

The write was refused. The error text identifies a read-only filesystem; compare it with the permission-denied read in the MCS exercise.

**VM · labweb → container**

```bash
podman exec training-web sh -c 'touch /srv/site/should-fail'
```

Observed output · exit 1

```text
touch: cannot touch '/srv/site/should-fail': Read-only file system
```

The write was refused. The error text identifies a read-only filesystem; compare it with the permission-denied read in the MCS exercise.

**VM · labweb → container**

```bash
podman exec training-web sh -c 'touch /tmp/should-work && rm /tmp/should-work'
```

Observed · no terminal output · exit 0

The payload created and removed the scratch file. This positive control demonstrates that the process can still write to the designated temporary mount.

**VM · labweb → container**

```bash
podman exec training-web cat /proc/1/mountinfo
```

Observed output (excerpt) · exit 0

```text
643 721 253:3 /home/labweb/container-lab/site /srv/site ro,relatime - xfs /dev/vda3 rw,seclabel,attr2,inode64,logbufs=8,logbsize=32k,noquota
676 721 0:73 / /tmp rw,nosuid,nodev,noexec,relatime - tmpfs tmpfs rw,context="system_u:object_r:container_file_t:s0:c469,c609",size=16384k,uid=1001,gid=1001,inode64
```

Find /srv/site and /tmp in their respective mount rows. The mount options show which path is read-only and which accepts writes.

**VM · labweb**

```bash
podman inspect training-web
```

Observed output (excerpt) · exit 0

```text
          "ImageName": "localhost/training-web:lab",
          "ProcessLabel": "system_u:system_r:container_t:s0:c469,c609",
               "User": "10001:10001",
               "ReadonlyRootfs": true,
```

These fields come from the created container. Compare its image, user and runtime settings with the flags or unit source used to launch it.

**VM · labweb**

```bash
podman stop training-web
```

Observed output · exit 0

```text
training-web
```

Podman finished stopping this named container. Its image and bind-mounted content remain available for the next exercise.

**VM · labweb**

```bash
podman rm training-web
```

Observed output · exit 0

```text
training-web
```

The stopped container was removed, freeing its name for the next run.

## Chapter 8

**VM · labweb**

```bash
mkdir -p "$HOME/.config/containers/systemd"
```

Observed · no terminal output · exit 0

This creates the search directory used by the workload account’s Quadlet generator.

**VM · labweb**

```bash
install -m 0644 examples/quadlet/training-web.container \
  "$HOME/.config/containers/systemd/training-web.container"
```

Observed · no terminal output · exit 0

The source unit files are now in the user generator’s search path with mode 0644. The manager reads the new definitions after reload.

**VM · labweb**

```bash
/usr/lib/systemd/system-generators/podman-system-generator --user --dryrun
```

Observed output (excerpt) · exit 0

```text
quadlet-generator[40284]: Loading source unit file /home/labweb/.config/containers/systemd/training-go.container
quadlet-generator[40284]: Loading source unit file /home/labweb/.config/containers/systemd/training-web.container
---training-web.service---
```

The installed generator shows the unit it can produce from these files. Inspect its service name and generated launch command before starting it.

**VM · labweb**

```bash
systemctl --user daemon-reload
```

Observed · no terminal output · exit 0

The user manager reran its generators and reloaded unit definitions. Starting or restarting a service is a separate step.

**VM · labweb**

```bash
systemctl --user cat training-web.service
```

Observed output (excerpt) · exit 0

```text
# /run/user/1001/systemd/generator/training-web.service
SourcePath=/home/labweb/.config/containers/systemd/training-web.container
ExecStart=/usr/bin/podman run --name training-web --replace --rm --log-driver journald --cgroups=split --pids-limit 64 --pull never --tmpfs /tmp:rw,noexec,nosuid,nodev,size=16m,mode=1777 --read-only-tmpfs= …
```

The generated unit identifies its source and contains the actual Podman launch command. Persistent edits belong in the .container source.

**VM · labweb**

```bash
systemctl --user start training-web.service
```

Observed · no terminal output · exit 0

The user manager accepted the start request. The HTTP request below tests when the application can actually answer.

**VM · labweb**

```bash
systemctl --user status training-web.service --no-pager
```

Observed output (excerpt) · exit 0

```text
● training-web.service - Training web application with layered containment
     Loaded: loaded (/home/labweb/.config/containers/systemd/training-web.container; generated)
     Active: active (running) since Wed 2026-11-18 22:43:17 UTC; 24ms ago
 Invocation: 8958c2a7227d445b8b59744af60571de
   Main PID: 40334 (conmon)
…
               ├─40324 /usr/bin/pasta --config-net -t 127.0.0.1/8080-8080:8080-8080 --dns-forward 169.254.1.1 -u none -T none -U none --no-map-gw --quiet --map-guest-addr 169.254.1.2 --netns /run/user/1001 …
               └─40334 /usr/bin/conmon --api-version 1 -c 21a98e31c9df8d412c3a2b94d607d79f8d328de109b504932e0b6b308033a34b -u 21a98e31c9df8d412c3a2b94d607d79f8d328de109b504932e0b6b308033a34b -r /usr/bin/cr …
```

Active describes systemd’s view of the service. Check the HTTP response and container probe for the application’s view.

**VM · labweb**

```bash
journalctl --user -u training-web.service -n 50 --no-pager
```

Observed output · exit 1

```text
Hint: You are currently not seeing messages from the system.
      Users in groups 'adm', 'systemd-journal', 'wheel' can see all messages.
      Pass -q to turn off this notice.
No journal files were opened due to insufficient permissions.
```

The workload account’s journal query on this VM could not open the journal. Read the unit as VM administrator using the UID and unit filters shown in this chapter.

**VM · labweb**

```bash
bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:8080/healthz
```

Observed output · exit 0

```text
curl: (56) Recv failure: Connection reset by peer
ok
```

The returned body came through the published loopback port. The helper retries during startup, so a transient connection error may precede the successful response.

**VM · labweb**

```bash
podman healthcheck run training-web
```

Observed · no terminal output · exit 0

The probe ran inside this container. Exit 0 means this invocation succeeded; the next inspection can show the recorded health state.

**VM · labweb**

```bash
podman inspect training-web --format '{{.State.Health.Status}}'
```

Observed output · exit 0

```text
healthy
```

This is Podman’s recorded health state for the container after the probe.

**VM · administrator**

```bash
sudo journalctl "_UID=$(id -u labweb)" _SYSTEMD_USER_UNIT=training-web.service -n 20 --no-pager
```

Observed output (excerpt) · exit 0

```text
Nov 18 22:38:57 localhost.localdomain training-web[37510]: 127.0.0.1 - - [18/Nov/2026 22:38:57] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:38:58 localhost.localdomain training-web[37510]: 192.168.64.7 - - [18/Nov/2026 22:38:58] "GET / HTTP/1.1" 200 -
Nov 18 22:38:58 localhost.localdomain training-web[37510]: 192.168.64.7 - - [18/Nov/2026 22:38:58] "GET / HTTP/1.1" 200 -
Nov 18 22:39:02 localhost.localdomain training-web[37510]: 192.168.64.7 - - [18/Nov/2026 22:39:02] "GET / HTTP/1.1" 200 -
Nov 18 22:39:28 localhost.localdomain training-web[37510]: 127.0.0.1 - - [18/Nov/2026 22:39:28] "GET /healthz HTTP/1.1" 200 -
…
Nov 18 22:43:18 localhost.localdomain training-web[40334]: 192.168.64.7 - - [18/Nov/2026 22:43:18] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:43:18 localhost.localdomain training-web[40334]: 127.0.0.1 - - [18/Nov/2026 22:43:18] "GET /healthz HTTP/1.1" 200 -
```

These entries match the workload UID and the named user unit in the host journal. Timestamps let you correlate unit lifecycle and HTTP requests.

## Chapter 9

**VM · labweb**

```bash
podman port training-web
```

Observed output · exit 0

```text
8080/tcp -> 127.0.0.1:8080
```

8080/tcp is the Python listener inside the container. The address on the right binds it to port 8080 on the VM’s IPv4 loopback interface.

**VM · labweb**

```bash
podman info --debug
```

Observed output (excerpt) · exit 0

```text
  networkBackend: netavark
  rootlessNetworkCmd: pasta
    rootless: true
    selinuxEnabled: true
```

Look for rootless, selinuxEnabled, networkBackend and rootlessNetworkCmd. They describe this account’s engine configuration on this VM.

**VM · labweb**

```bash
podman network ls
```

Observed output · exit 0

```text
NETWORK ID    NAME        DRIVER
2f259bab93aa  podman      bridge
```

These are networks in labweb’s Podman store. Inspect the specific app’s mode to find its actual connection.

**VM · labweb**

```bash
podman inspect training-web
```

Observed output (excerpt) · exit 0

```text
          "ImageName": "localhost/training-web:lab",
          "ProcessLabel": "system_u:system_r:container_t:s0:c393,c764",
               "User": "10001:10001",
               "ReadonlyRootfs": true,
```

These fields come from the created container. Compare its image, user and runtime settings with the flags or unit source used to launch it.

**VM · labweb**

```bash
ss -lnt
```

Observed output (excerpt) · exit 0

```text
State  Recv-Q Send-Q Local Address:Port Peer Address:Port
LISTEN 0      128        127.0.0.1:8080      0.0.0.0:*
```

The local-address column identifies the listener. Look for the Python port on 127.0.0.1.

**VM · labweb → container**

```bash
podman exec training-web python3 -c \
  'import socket; s=socket.create_connection(("127.0.0.1", 8080), timeout=3); s.close()'
```

Observed · no terminal output · exit 0

A successful connect and close confirms the container can reach its own HTTP listener. This particular probe stays on container loopback.

## Chapter 10

**VM · labweb**

```bash
mkdir -p "$HOME/container-lab/data"
```

Observed · no terminal output · exit 0

The directory now exists for the next step. mkdir -p also succeeds when an earlier run already created it.

**VM · labweb**

```bash
podman unshare chown 10001:10001 "$HOME/container-lab/data"
```

Observed · no terminal output · exit 0

The ownership change ran inside Podman’s user namespace. UID and GID 10001 now refer to the payload’s mapped identities.

**VM · labweb**

```bash
podman unshare ls -ldn "$HOME/container-lab/data"
```

Observed output · exit 0

```text
drwxr-xr-x. 2 10001 10001 6 Nov 18 22:43 /home/labweb/container-lab/data
```

The numeric owner and group in the namespace should both be 10001. This makes the next writable-volume test meaningful.

**VM · labweb**

```bash
podman run --rm --network none --user 10001:10001 \
  --cap-drop all --security-opt no-new-privileges --read-only \
  -v "$HOME/container-lab/data:/data:Z" \
  localhost/training-web:lab sh -c 'printf "fake record\n" > /data/record; cat /data/record'
```

Observed output · exit 0

```text
fake record
```

The fake record was written and read back on the explicitly writable volume under the payload identity.

**VM · labweb**

```bash
podman unshare rm "$HOME/container-lab/data/record"
```

Observed · no terminal output · exit 0

Cleanup runs in the mapping that owns this data, removing only the exercise file or its directory.

**VM · labweb**

```bash
podman unshare rmdir "$HOME/container-lab/data"
```

Observed · no terminal output · exit 0

Cleanup runs in the mapping that owns this data, removing only the exercise file or its directory.

**VM · labweb**

```bash
printf 'training-only-not-a-real-secret' | podman secret create training-token -
```

Observed output · exit 0

```text
b825a670a4bfdea90a948c017
```

Podman returned the ID of the newly created training secret. The fake secret bytes were supplied on stdin.

**VM · labweb**

```bash
podman secret ls
```

Observed output · exit 0

```text
ID                         NAME            DRIVER      CREATED                 UPDATED
b825a670a4bfdea90a948c017  training-token  file        Less than a second ago  Less than a second ago
```

The listing identifies the secret by metadata. The next probe checks readability without printing the mounted value.

**VM · labweb**

```bash
podman run --rm --network none --user 10001:10001 \
  --cap-drop all --security-opt no-new-privileges --read-only \
  --secret training-token,type=mount,uid=10001,gid=10001,mode=0400 \
  localhost/training-web:lab \
  python3 -c 'from pathlib import Path; print("readable:", bool(Path("/run/secrets/training-token").read_bytes()))'
```

Observed output · exit 0

```text
readable: True
```

True means the payload could read nonempty bytes from its mounted secret. The probe prints only the boolean.

**VM · labweb**

```bash
podman secret rm training-token
```

Observed output · exit 0

```text
b825a670a4bfdea90a948c017
```

The named training secret was removed from this account’s secret store after the one-shot reader exited.

## Chapter 11

**VM · labweb**

```bash
podman stats --no-stream training-web
```

Observed output · exit 0

```text
ID            NAME          CPU %       MEM USAGE / LIMIT  MEM %       NET IO       BLOCK IO    PIDS        CPU TIME    AVG CPU %
21a98e31c9df  training-web  4.08%       10.55MB / 268.4MB  3.93%       542B / 856B  0B / 0B     1           125.437ms   4.08%
```

This is a point-in-time resource sample. Compare current usage with the limit shown, then read the cgroup files for the effective ceilings.

**VM · labweb**

```bash
podman inspect training-web
```

Observed output (excerpt) · exit 0

```text
          "ImageName": "localhost/training-web:lab",
          "ProcessLabel": "system_u:system_r:container_t:s0:c393,c764",
               "User": "10001:10001",
               "ReadonlyRootfs": true,
```

These fields come from the created container. Compare its image, user and runtime settings with the flags or unit source used to launch it.

**VM · labweb → container**

```bash
podman exec training-web cat /sys/fs/cgroup/memory.max
```

Observed output · exit 0

```text
268435456
```

268435456 bytes is 256 MiB. This is the memory ceiling visible from the payload cgroup.

**VM · labweb → container**

```bash
podman exec training-web cat /sys/fs/cgroup/pids.max
```

Observed output · exit 0

```text
64
```

64 is the cgroup task ceiling. Both processes and threads count against the PID controller.

**VM · labweb → container**

```bash
podman exec training-web cat /sys/fs/cgroup/cpu.max
```

Observed output · exit 0

```text
50000 100000
```

The quota and period are in microseconds. 50000 per 100000 gives this cgroup half a CPU on average over each period.

## Chapter 12

**VM · labweb**

```bash
podman inspect training-web --format '{{.ProcessLabel}} {{.MountLabel}}'
```

Observed output · exit 0

```text
system_u:system_r:container_t:s0:c393,c764 system_u:object_r:container_file_t:s0:c393,c764
```

The first context belongs to the process and the second describes the mount label. Compare the domain and object type, then the final category pair.

**VM · labweb**

```bash
ls -ldZ "$HOME/container-lab/site"
```

Observed output · exit 0

```text
drwxr-xr-x. 2 labweb labweb system_u:object_r:container_file_t:s0:c393,c764 39 Nov 18 22:31 /home/labweb/container-lab/site
```

Find container_file_t and the final category pair on this host object. Compare those categories with the intended reader’s process label.

**VM · labweb**

```bash
ls -lZ "$HOME/container-lab/site/index.html"
```

Observed output · exit 0

```text
-rw-r--r--. 1 labweb labweb system_u:object_r:container_file_t:s0:c393,c764 40 Nov 18 22:42 /home/labweb/container-lab/site/index.html
```

Find container_file_t and the final category pair on this host object. Compare those categories with the intended reader’s process label.

**VM · labweb → container**

```bash
podman exec training-web cat /proc/self/attr/current
```

Observed output · exit 0

```text
system_u:system_r:container_t:s0:c393,c764
```

The kernel reports the context of the process reading this file inside the container. Find container_t and compare its categories with the host-side inspection.

**VM · labweb**

```bash
journalctl --user -u training-web.service -n 100 --no-pager
```

Observed output · exit 1

```text
Hint: You are currently not seeing messages from the system.
      Users in groups 'adm', 'systemd-journal', 'wheel' can see all messages.
      Pass -q to turn off this notice.
No journal files were opened due to insufficient permissions.
```

The workload account’s journal query on this VM could not open the journal. Read the unit as VM administrator using the UID and unit filters shown in this chapter.

**VM · administrator**

```bash
sudo ausearch --input-logs -m AVC,USER_AVC -ts recent -i
```

Observed output · exit 1

```text
<no matches>
```

An empty result means the audit search found no matching record in this window. A failed read alone cannot supply its missing subject, target and permission fields.

**VM · administrator**

```bash
sudo semanage permissive -l
```

Observed output (excerpt) · exit 0

```text
Builtin Permissive Types
dhcpc_hook_t
systemd_hibernate_resume_t
systemd_zram_generator_t
go_fdo_server_t
…
virtsecretd_t
bootupd_t
```

The headings distinguish local permissive overrides from policy-supplied permissive types. Check specifically for the workload domain when investigating an unexpected success.

**VM · administrator**

```bash
getsebool -a | grep '^container_'
```

Observed output (excerpt) · exit 0

```text
container_can_execstack --> off
container_connect_any --> off
container_manage_cgroup --> off
container_manage_public_content --> off
container_modify_selinux_labels --> off
…
container_use_xserver_devices --> off
container_user_exec_content --> on
```

Each line pairs a policy boolean with its current setting. For example, container_manage_cgroup being off means its conditional rules are inactive.

**VM · administrator**

```bash
sudo semodule -l
```

Observed output (excerpt) · exit 0

```text
container
```

The module list inventories policy loaded on the host. The container module is the relevant component for these confined processes.

**VM · administrator**

```bash
sudo journalctl "_UID=$(id -u labweb)" _SYSTEMD_USER_UNIT=training-web.service -n 20 --no-pager
```

Observed output (excerpt) · exit 0

```text
Nov 18 22:38:57 localhost.localdomain training-web[37510]: 127.0.0.1 - - [18/Nov/2026 22:38:57] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:38:58 localhost.localdomain training-web[37510]: 192.168.64.7 - - [18/Nov/2026 22:38:58] "GET / HTTP/1.1" 200 -
Nov 18 22:38:58 localhost.localdomain training-web[37510]: 192.168.64.7 - - [18/Nov/2026 22:38:58] "GET / HTTP/1.1" 200 -
Nov 18 22:39:02 localhost.localdomain training-web[37510]: 192.168.64.7 - - [18/Nov/2026 22:39:02] "GET / HTTP/1.1" 200 -
Nov 18 22:39:28 localhost.localdomain training-web[37510]: 127.0.0.1 - - [18/Nov/2026 22:39:28] "GET /healthz HTTP/1.1" 200 -
…
Nov 18 22:43:18 localhost.localdomain training-web[40334]: 192.168.64.7 - - [18/Nov/2026 22:43:18] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:43:18 localhost.localdomain training-web[40334]: 127.0.0.1 - - [18/Nov/2026 22:43:18] "GET /healthz HTTP/1.1" 200 -
```

These entries match the workload UID and the named user unit in the host journal. Timestamps let you correlate unit lifecycle and HTTP requests.

## Chapter 13

**VM · administrator**

```bash
id labweb
```

Observed output · exit 0

```text
uid=1001(labweb) gid=1001(labweb) groups=1001(labweb)
```

The UID and GID identify labweb on the host. Check its supplementary groups for unexpected administrative membership.

**VM · administrator**

```bash
sudo -l -U labweb
```

Observed output · exit 0

```text
User labweb is not allowed to run sudo on localhost.
```

The policy query completed successfully and reported that labweb is not allowed to run sudo. This verifies an account restriction even though the administrator’s lookup exited 0.

**VM · administrator**

```bash
sudo ss -lntup
```

Observed output (excerpt) · exit 0

```text
Netid State  Recv-Q Send-Q Local Address:Port Peer Address:PortProcess
tcp   LISTEN 0      128        127.0.0.1:8080      0.0.0.0:*    users:(("pasta",pid=40324,fd=153))
tcp   LISTEN 0      128          0.0.0.0:22        0.0.0.0:*    users:(("sshd",pid=21935,fd=7))
tcp   LISTEN 0      128             [::]:22           [::]:*    users:(("sshd",pid=21935,fd=8))
```

Read the local address and port together. A loopback bind restricts local ingress; a wildcard address listens across interfaces of that address family.

**VM · administrator**

```bash
sudo semanage permissive -l
```

Observed output (excerpt) · exit 0

```text
Builtin Permissive Types
dhcpc_hook_t
systemd_hibernate_resume_t
systemd_zram_generator_t
go_fdo_server_t
…
virtsecretd_t
bootupd_t
```

The headings distinguish local permissive overrides from policy-supplied permissive types. Check specifically for the workload domain when investigating an unexpected success.

**VM · administrator**

```bash
sudo nft list ruleset
```

Observed output (excerpt) · exit 0

```text
table inet firewalld { # progname firewalld
	flags owner,persist
	chain mangle_PREROUTING {
		type filter hook prerouting priority mangle + 10; policy accept;
		jump mangle_PREROUTING_POLICIES
…
	}
}
```

The nftables inventory shows rules loaded on the guest. The active firewalld zone and the observed socket bind are additional evidence for the ingress path.

**VM · labweb**

```bash
systemctl --user is-enabled podman.socket
```

Observed output · exit 1

```text
disabled
```

Disabled describes the socket unit’s startup configuration. systemctl returns a nonzero status for this expected answer.

**VM · labweb**

```bash
systemctl --user is-active podman.socket
```

Observed output · exit 3

```text
inactive
```

Inactive describes the socket right now. Compare this with the previous command, which asked about startup configuration.

**VM · labweb**

```bash
podman inspect training-web
```

Observed output (excerpt) · exit 0

```text
          "ImageName": "localhost/training-web:lab",
          "ProcessLabel": "system_u:system_r:container_t:s0:c393,c764",
               "User": "10001:10001",
               "ReadonlyRootfs": true,
```

These fields come from the created container. Compare its image, user and runtime settings with the flags or unit source used to launch it.

## Chapter 14

**VM · labweb**

```bash
journalctl --user -u training-web.service --since today --no-pager
```

Observed output · exit 1

```text
Hint: You are currently not seeing messages from the system.
      Users in groups 'adm', 'systemd-journal', 'wheel' can see all messages.
      Pass -q to turn off this notice.
No journal files were opened due to insufficient permissions.
```

The workload account’s journal query on this VM could not open the journal. Read the unit as VM administrator using the UID and unit filters shown in this chapter.

**VM · labweb**

```bash
podman logs --tail 50 training-web
```

Observed · no terminal output · exit 0

This is the container log visible to the workload account. If it prints nothing, check the administrator’s unit journal and test HTTP directly.

**VM · labweb**

```bash
podman healthcheck run training-web
```

Observed · no terminal output · exit 0

The probe ran inside this container. Exit 0 means this invocation succeeded; the next inspection can show the recorded health state.

**VM · labweb**

```bash
systemctl --user stop training-web.service
```

Observed · no terminal output · exit 0

The service was stopped through its owning user manager. The later request tests what that means for clients.

**VM · labweb**

```bash
mkdir -p "$HOME/container-lab/backups"
```

Observed · no terminal output · exit 0

The directory now exists for the next step. mkdir -p also succeeds when an earlier run already created it.

**VM · labweb**

```bash
chmod 700 "$HOME/container-lab/backups"
```

Observed · no terminal output · exit 0

Mode 0700 reserves directory traversal and access to the backup owner.

**VM · labweb**

```bash
tar -C "$HOME/container-lab/site" -czf "$HOME/container-lab/backups/site-lab.tgz" .
```

Observed · no terminal output · exit 0

tar wrote the site tree to the gzip archive outside the document root. The dot selects the tree beneath the chosen base directory.

**VM · labweb**

```bash
mkdir -p "$HOME/container-lab/restore-check"
```

Observed · no terminal output · exit 0

The directory now exists for the next step. mkdir -p also succeeds when an earlier run already created it.

**VM · labweb**

```bash
tar -C "$HOME/container-lab/restore-check" -xzf "$HOME/container-lab/backups/site-lab.tgz"
```

Observed · no terminal output · exit 0

The archive was unpacked into a separate restore directory. The live document root remains available for a byte comparison.

**VM · labweb**

```bash
cmp "$HOME/container-lab/site/index.html" "$HOME/container-lab/restore-check/index.html"
```

Observed · no terminal output · exit 0

cmp prints nothing for identical files. Exit 0 verifies that the restored index matches the original bytes.

**VM · labweb**

```bash
systemctl --user start training-web.service
```

Observed · no terminal output · exit 0

The user manager accepted the start request. The HTTP request below tests when the application can actually answer.

**VM · labweb**

```bash
bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:8080/
```

Observed output · exit 0

```text
curl: (7) Failed to connect to 127.0.0.1 port 8080 after 2 ms: Could not connect to server
Hello from a contained training service
```

The returned body came through the published loopback port. The helper retries during startup, so a transient connection error may precede the successful response.

**VM · administrator**

```bash
sudo journalctl "_UID=$(id -u labweb)" _SYSTEMD_USER_UNIT=training-web.service -n 20 --no-pager
```

Observed output (excerpt) · exit 0

```text
Nov 18 22:41:01 localhost.localdomain training-web[37510]: 127.0.0.1 - - [18/Nov/2026 22:41:01] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:41:32 localhost.localdomain training-web[37510]: 127.0.0.1 - - [18/Nov/2026 22:41:32] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:42:03 localhost.localdomain training-web[37510]: 127.0.0.1 - - [18/Nov/2026 22:42:03] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:42:34 localhost.localdomain training-web[37510]: 127.0.0.1 - - [18/Nov/2026 22:42:34] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:43:17 localhost.localdomain training-web[40334]: 127.0.0.1 - - [18/Nov/2026 22:43:17] "GET /healthz HTTP/1.1" 200 -
…
Nov 18 22:43:22 localhost.localdomain training-web[41131]: 127.0.0.1 - - [18/Nov/2026 22:43:22] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:43:23 localhost.localdomain training-web[41131]: 192.168.64.7 - - [18/Nov/2026 22:43:23] "GET / HTTP/1.1" 200 -
```

These entries match the workload UID and the named user unit in the host journal. Timestamps let you correlate unit lifecycle and HTTP requests.

## Chapter 15

**VM · labweb**

```bash
curl --fail http://127.0.0.1:8080/
```

Observed output (excerpt) · exit 0

```text
Hello from a contained training service
```

The greeting is a real response from Python. In the two-service exercise this also checks that Python stays up while Go is stopped.

**VM · labweb → container**

```bash
podman exec training-web id
```

Observed output · exit 0

```text
uid=10001(10001) gid=10001(10001) groups=10001(10001)
```

Read the numeric UID and GID inside the workload. Both identify the non-root application identity.

**VM · labweb → container**

```bash
podman exec training-web cat /proc/self/attr/current
```

Observed output · exit 0

```text
system_u:system_r:container_t:s0:c25,c872
```

The kernel reports the context of the process reading this file inside the container. Find container_t and compare its categories with the host-side inspection.

**VM · labweb → container**

```bash
podman exec training-web sh -c 'grep -E "^(CapEff|NoNewPrivs|Seccomp):" /proc/1/status'
```

Observed output · exit 0

```text
CapEff:	0000000000000000
NoNewPrivs:	1
Seccomp:	2
```

CapEff is a hexadecimal mask: zero means no effective capabilities. NoNewPrivs 1 prevents privilege gain across exec; Seccomp 2 means filter mode.

**VM · labweb → container**

```bash
podman exec training-web sh -c 'test ! -S /run/podman/podman.sock && test ! -S /var/run/docker.sock'
```

Observed · no terminal output · exit 0

Both socket-path tests succeeded. These two common engine API sockets were absent at the checked paths.

**VM · labweb → container**

```bash
podman exec training-web sh -c 'touch /srv/site/unwanted-change'
```

Observed output · exit 1

```text
touch: cannot touch '/srv/site/unwanted-change': Read-only file system
```

The write was refused. The error text identifies a read-only filesystem; compare it with the permission-denied read in the MCS exercise.

**VM · labweb → container**

```bash
podman exec training-web sh -c 'touch /tmp/allowed-scratch && rm /tmp/allowed-scratch'
```

Observed · no terminal output · exit 0

The payload created and removed the scratch file. This positive control demonstrates that the process can still write to the designated temporary mount.

## Chapter 16

**Workstation**

```bash
bash scripts/fetch-vagrant-key.sh
```

Observed output · exit 0

```text
Key already exists: <project>/.local/vagrant_insecure_key (not overwritten)
```

The helper validates the existing test key or downloads it for this disposable guest. The private key itself should never appear in output.

**Workstation**

```bash
ssh -i .local/vagrant_insecure_key -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes vagrant@192.168.64.7 id -un
```

Observed output · exit 0

```text
vagrant
```

vagrant is the remote login account. Receiving its name confirms that the workstation authenticated and ran a command on the guest.

**VM · administrator**

```bash
sudo ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
```

Observed output · exit 0

```text
256 SHA256:XPj9ebEJ+UoEuxFYpJreTTqOws2tU0sEXUIRaz98AyQ no comment (ED25519)
```

Compare the SHA256 fingerprint through the VM console when establishing trust. The public host key identifies the VM; the Vagrant private key authenticates the client.

**Workstation**

```bash
ssh -i .local/vagrant_insecure_key -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes vagrant@192.168.64.7 uname -rm
```

Observed output · exit 0

```text
6.12.0-55.40.1.el10_0.aarch64 aarch64
```

SSH returned the guest kernel release and CPU architecture. This inventory command finishes without opening an interactive shell.

**VM · administrator**

```bash
sudo -iu labweb env XDG_RUNTIME_DIR="/run/user/$(id -u labweb)" bash -lc 'cd ~/code && id -un && pwd'
```

Observed output · exit 0

```text
labweb
/home/labweb/code
```

The first line identifies the workload account. The second confirms that relative project paths will resolve beneath its own code directory.

**VM · administrator**

```bash
uname -r
```

Observed output · exit 0

```text
6.12.0-55.40.1.el10_0.aarch64
```

This is the running kernel release. Compare it with installed kernel RPMs before reasoning about a kernel warning.

**VM · administrator**

```bash
rpm -q kernel-core podman crun container-selinux
```

Observed output · exit 0

```text
kernel-core-6.12.0-55.40.1.el10_0.aarch64
kernel-core-6.12.0-264.16.1.el10_3.aarch64
podman-6.1.1-1.el10_3.alma.1.aarch64
crun-1.30.1-2.el10_2.aarch64
container-selinux-2.250.0-1.el10.noarch
```

Each line identifies an installed RPM build. Multiple kernel-core lines can coexist; uname identifies the one in use.

**VM · administrator**

```bash
sudo journalctl -k -b -g 'Same superblock.*cgroup2' -n 5 --no-pager
```

Observed output · exit 0

```text
Nov 18 22:43:22 localhost.localdomain kernel: SELinux: mount invalid.  Same superblock, different security settings for (dev cgroup2, type cgroup2)
Nov 18 22:43:19 localhost.localdomain kernel: SELinux: mount invalid.  Same superblock, different security settings for (dev cgroup2, type cgroup2)
Nov 18 22:43:19 localhost.localdomain kernel: SELinux: mount invalid.  Same superblock, different security settings for (dev cgroup2, type cgroup2)
Nov 18 22:43:17 localhost.localdomain kernel: SELinux: mount invalid.  Same superblock, different security settings for (dev cgroup2, type cgroup2)
Nov 18 22:43:14 localhost.localdomain kernel: SELinux: mount invalid.  Same superblock, different security settings for (dev cgroup2, type cgroup2)
```

The kernel names the cgroup2 filesystem in the warning. Match its timestamp with container creation before associating it with an application error.

**Workstation**

```bash
tar --exclude='__pycache__' --exclude='._*' --exclude='.DS_Store' -czf /tmp/pooo-training-src.tgz README.md justfile book.toml src examples scripts theme validation
```

Observed · no terminal output · exit 0

The archive contains the named course directories and project files. The local SSH key directory is outside this list.

**Workstation**

```bash
scp -i .local/vagrant_insecure_key -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes /tmp/pooo-training-src.tgz vagrant@192.168.64.7:/tmp/
```

Observed · no terminal output · exit 0

scp returned after the source archive was copied to /tmp on the guest. A noninteractive invocation can finish silently.

**VM · administrator**

```bash
mkdir -p ~/code
```

Observed · no terminal output · exit 0

This creates the administrative build account’s working directory if needed.

**VM · administrator**

```bash
tar xzf /tmp/pooo-training-src.tgz -C ~/code
```

Observed output (excerpt) · exit 0

```text
tar: Ignoring unknown extended header keyword 'LIBARCHIVE.xattr.com.apple.provenance'
tar: Ignoring unknown extended header keyword 'LIBARCHIVE.xattr.com.apple.provenance'
tar: Ignoring unknown extended header keyword 'LIBARCHIVE.xattr.com.apple.provenance'
tar: Ignoring unknown extended header keyword 'LIBARCHIVE.xattr.com.apple.provenance'
tar: Ignoring unknown extended header keyword 'LIBARCHIVE.xattr.com.apple.provenance'
…
tar: Ignoring unknown extended header keyword 'LIBARCHIVE.xattr.com.apple.provenance'
tar: Ignoring unknown extended header keyword 'LIBARCHIVE.xattr.com.apple.provenance'
```

The course files were unpacked beneath the build account’s code directory. A later Go build uses sources from this tree.

**VM · administrator**

```bash
sudo install -d -o labweb -g labweb /home/labweb/code
```

Observed · no terminal output · exit 0

The workload copy has its own directory and owner. This keeps rootless builds in labweb’s account.

**VM · administrator**

```bash
sudo -u labweb tar -xzf /tmp/pooo-training-src.tgz -C /home/labweb/code
```

Observed output (excerpt) · exit 0

```text
tar: Ignoring unknown extended header keyword 'LIBARCHIVE.xattr.com.apple.provenance'
tar: Ignoring unknown extended header keyword 'LIBARCHIVE.xattr.com.apple.provenance'
tar: Ignoring unknown extended header keyword 'LIBARCHIVE.xattr.com.apple.provenance'
tar: Ignoring unknown extended header keyword 'LIBARCHIVE.xattr.com.apple.provenance'
tar: Ignoring unknown extended header keyword 'LIBARCHIVE.xattr.com.apple.provenance'
…
tar: Ignoring unknown extended header keyword 'LIBARCHIVE.xattr.com.apple.provenance'
tar: Ignoring unknown extended header keyword 'LIBARCHIVE.xattr.com.apple.provenance'
```

The extraction ran as labweb, so files created for the workload belong to that account.

## Chapter 17

**VM · administrator**

```bash
rpm -q podman
```

Observed output · exit 0

```text
podman-6.1.1-1.el10_3.alma.1.aarch64
```

This is the installed Podman package build. Use it when interpreting a difference from online manuals.

**VM · administrator**

```bash
rpm -ql podman | grep '/podman-systemd.unit.5'
```

Observed output · exit 0

```text
/usr/share/man/man5/podman-systemd.unit.5.gz
```

The path identifies the locally packaged manual for the Quadlet generator and its unit keys.

## Chapter 18

**VM · labweb**

```bash
podman images localhost/training-web:lab
```

Observed output · exit 0

```text
REPOSITORY              TAG         IMAGE ID      CREATED         SIZE
localhost/training-web  lab         2e45d21bb85b  14 minutes ago  185 MB
```

The repository name and lab tag select the Python image; the short ID identifies the image that tag pointed to during this run.

**VM · labweb**

```bash
podman images localhost/training-go:lab
```

Observed output · exit 0

```text
REPOSITORY             TAG         IMAGE ID      CREATED         SIZE
localhost/training-go  lab         0caea76dbd20  20 minutes ago  155 MB
```

Go has its own image ID in the same workload store. Its Quadlet can select that image independently of the Python service.

**VM · labweb**

```bash
mkdir -p "$HOME/container-lab/go-site"
```

Observed · no terminal output · exit 0

The directory now exists for the next step. mkdir -p also succeeds when an earlier run already created it.

**VM · labweb**

```bash
printf 'Hello from Go\n' > "$HOME/container-lab/go-site/index.html"
```

Observed · no terminal output · exit 0

The shell wrote these bytes into the named host file. Later requests or canary reads give you a direct comparison with that content.

**VM · labweb**

```bash
chmod 755 "$HOME/container-lab/go-site"
```

Observed · no terminal output · exit 0

Mode 0755 lets other identities traverse and read this directory while reserving changes to its owner.

**VM · labweb**

```bash
chmod 644 "$HOME/container-lab/go-site/index.html"
```

Observed · no terminal output · exit 0

Mode 0644 allows ordinary file reads while reserving writes to the owner. SELinux and mount flags still apply.

**VM · labweb**

```bash
mkdir -p ~/.config/containers/systemd
```

Observed · no terminal output · exit 0

This creates the search directory used by the workload account’s Quadlet generator.

**VM · labweb**

```bash
install -m 0644 examples/quadlet/training-{web,go}.container ~/.config/containers/systemd/
```

Observed · no terminal output · exit 0

The source unit files are now in the user generator’s search path with mode 0644. The manager reads the new definitions after reload.

**VM · labweb**

```bash
systemctl --user daemon-reload
```

Observed · no terminal output · exit 0

The user manager reran its generators and reloaded unit definitions. Starting or restarting a service is a separate step.

**VM · labweb**

```bash
systemctl --user start training-web.service training-go.service
```

Observed · no terminal output · exit 0

The user manager accepted the start request. The HTTP request below tests when the application can actually answer.

**VM · labweb**

```bash
systemctl --user is-active training-{web,go}.service
```

Observed output · exit 0

```text
active
active
```

systemctl prints one state per requested unit in argument order. Two active lines establish that both service units started.

**VM · labweb**

```bash
podman healthcheck run training-web
```

Observed · no terminal output · exit 0

The probe ran inside this container. Exit 0 means this invocation succeeded; the next inspection can show the recorded health state.

**VM · labweb**

```bash
podman healthcheck run training-go
```

Observed · no terminal output · exit 0

The probe ran inside this container. Exit 0 means this invocation succeeded; the next inspection can show the recorded health state.

**VM · labweb**

```bash
bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:8080/
```

Observed output · exit 0

```text
Hello from a contained training service
```

The returned body came through the published loopback port. The helper retries during startup, so a transient connection error may precede the successful response.

**VM · labweb**

```bash
bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:8081/
```

Observed output · exit 0

```text
Hello from Go
```

The returned body came through the published loopback port. The helper retries during startup, so a transient connection error may precede the successful response.

**VM · labweb**

```bash
podman port training-go
```

Observed output · exit 0

```text
8080/tcp -> 127.0.0.1:8081
```

The right-hand port is 8081 on VM loopback. The left-hand port is 8080 inside Go. This is why the two applications can use the same internal port.

**VM · labweb**

```bash
journalctl --user -u training-go.service -n 10 --no-pager
```

Observed output · exit 1

```text
Hint: You are currently not seeing messages from the system.
      Users in groups 'adm', 'systemd-journal', 'wheel' can see all messages.
      Pass -q to turn off this notice.
No journal files were opened due to insufficient permissions.
```

The workload account’s journal query on this VM could not open the journal. Read the unit as VM administrator using the UID and unit filters shown in this chapter.

**VM · labweb**

```bash
systemctl --user stop training-go.service
```

Observed · no terminal output · exit 0

The service was stopped through its owning user manager. The later request tests what that means for clients.

**VM · labweb**

```bash
curl -fsS --max-time 2 http://127.0.0.1:8081/
```

Observed output · exit 7

```text
curl: (7) Failed to connect to 127.0.0.1 port 8081 after 0 ms: Could not connect to server
```

Curl failed to connect after Go stopped. The failure on 8081 is the negative control for the next successful Python request on 8080.

**VM · labweb**

```bash
curl -fsS http://127.0.0.1:8080/
```

Observed output · exit 0

```text
Hello from a contained training service
```

The greeting is a real response from Python. In the two-service exercise this also checks that Python stays up while Go is stopped.

**VM · labweb**

```bash
systemctl --user start training-go.service
```

Observed · no terminal output · exit 0

The user manager accepted the start request. The HTTP request below tests when the application can actually answer.

**VM · labweb**

```bash
bash "$HOME/code/scripts/wait-http.sh" http://127.0.0.1:8081/
```

Observed output · exit 0

```text
curl: (56) Recv failure: Connection reset by peer
Hello from Go
```

The returned body came through the published loopback port. The helper retries during startup, so a transient connection error may precede the successful response.

**VM · administrator**

```bash
sudo journalctl "_UID=$(id -u labweb)" _SYSTEMD_USER_UNIT=training-web.service -n 20 --no-pager
```

Observed output (excerpt) · exit 0

```text
Nov 18 22:43:17 localhost.localdomain training-web[40334]: 127.0.0.1 - - [18/Nov/2026 22:43:17] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:43:18 localhost.localdomain training-web[40334]: 192.168.64.7 - - [18/Nov/2026 22:43:18] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:43:18 localhost.localdomain training-web[40334]: 127.0.0.1 - - [18/Nov/2026 22:43:18] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:43:21 localhost.localdomain training-web[40334]: 127.0.0.1 - - [18/Nov/2026 22:43:21] "GET /healthz HTTP/1.1" 200 -
Nov 18 22:43:22 localhost.localdomain training-web[41131]: 127.0.0.1 - - [18/Nov/2026 22:43:22] "GET /healthz HTTP/1.1" 200 -
…
Nov 18 22:43:25 localhost.localdomain training-web[41131]: 192.168.64.7 - - [18/Nov/2026 22:43:25] "GET / HTTP/1.1" 200 -
Nov 18 22:43:25 localhost.localdomain training-web[41131]: 192.168.64.7 - - [18/Nov/2026 22:43:25] "GET / HTTP/1.1" 200 -
```

These entries match the workload UID and the named user unit in the host journal. Timestamps let you correlate unit lifecycle and HTTP requests.

**VM · administrator**

```bash
sudo journalctl --disk-usage
```

Observed output · exit 0

```text
Archived and active journals take up 16.5M in the file system.
```

The total covers this VM’s stored journal files. It provides a usage measurement to compare with the configured retention budgets.

**VM · administrator**

```bash
sudo journalctl "_UID=$(id -u labweb)" _SYSTEMD_USER_UNIT=training-go.service -n 10 --no-pager
```

Observed output (excerpt) · exit 0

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

**VM · labweb**

```bash
systemctl --user list-timers training-cleanup.timer
```

Observed output (excerpt) · exit 0

```text
NEXT                            LEFT LAST PASSED UNIT                   ACTIVATES
Thu 2026-11-19 00:07:11 UTC 1h 23min -         - training-cleanup.timer training-cleanup.service
1 timers listed.
Pass --all to see loaded but inactive timers, too.
```

NEXT is the scheduled activation time and ACTIVATES identifies the oneshot service. A schedule alone cannot establish when cleanup last succeeded.

**VM · labweb**

```bash
systemctl --user show training-cleanup.service -p Result -p ExecMainStatus
```

Observed output · exit 0

```text
Result=success
ExecMainStatus=0
```

Result and ExecMainStatus describe the most recent run. Success with status 0 complements the separate last-success age check.

**Workstation**

```bash
just facts
```

Observed output · exit 0

```text
backend=netavark rootless=true runtime=crun
podman-6.1.1-1.el10_3.alma.1.aarch64
crun-1.30.1-2.el10_2.aarch64
container-selinux-2.250.0-1.el10.noarch
bash scripts/deploy-lab.sh facts
```

Read backend, rootless and runtime together. The following RPM lines identify the implementations on this guest.

**Workstation**

```bash
just verify
```

Observed output · exit 0

```text
OK both pages and health checks passed; cleanup age 431s
bash scripts/deploy-lab.sh verify
```

The check compared both HTTP response bodies with their expected files and checked health and cleanup freshness. The age is measured in seconds.

**Workstation**

```bash
just monitor
```

Observed output · exit 0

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

Observed output · exit 0

```text
bash scripts/deploy-lab.sh plan
```

The recipe invocation line comes from just. When no eligible image follows it and the exit code is zero, this dry run found nothing to remove.

**Workstation**

```bash
just network
```

Observed output · exit 0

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

Observed output · exit 0

```text
Deployed docker.io/library/debian@sha256:9c6e381421d0f48d1b8133e573f33c185ee16cbf505eda9c4a8a4791b25ea8a6; registry sha256:9c6e381421d0f48d1b8133e573f33c185ee16cbf505eda9c4a8a4791b25ea8a6
bash scripts/deploy-lab.sh freshness
```

Compare the digest after “Deployed” with the digest after “registry”. The recipe also checks running image IDs against the deployed tags.

**Workstation**

```bash
just remediate
```

Observed output · exit 0

```text
bash scripts/deploy-lab.sh remediate
```

No restart is needed while the health failure streak stays within the configured threshold. The chapter 16 record shows the separate six-failure experiment.

**Workstation**

```bash
just rollback
```

Observed output · exit 0

```text
Hello from a contained training service
Hello from Go
bash scripts/deploy-lab.sh rollback
curl: (56) Recv failure: Connection reset by peer
```

The helper restarted the units using the saved image pair and fetched both greetings. This lab rollback retains the current content directories.

**Workstation**

```bash
just update-runtime
```

Observed output (excerpt) · exit 0

```text
AlmaLinux 10 - AppStream                        4.8 kB/s | 3.8 kB     00:00
AlmaLinux 10 - BaseOS                           4.7 kB/s | 3.8 kB     00:00
AlmaLinux 10 - CRB                              4.9 kB/s | 3.8 kB     00:00
AlmaLinux 10 - Extras                           4.3 kB/s | 3.3 kB     00:00
Dependencies resolved.
…
skopeo-1.24.0-3.el10_3.aarch64
bash scripts/deploy-lab.sh update-runtime
```

DNF checked the enabled AlmaLinux repositories for the scoped runtime packages. The resulting RPM versions tell you what was actually installed.

**Workstation**

```bash
just deploy
```

Observed output (excerpt) · exit 0

```text
go version go1.27.4 linux/arm64
Successfully tagged localhost/training-web:candidate
Successfully tagged localhost/training-go:candidate
Hello from a contained training service
Hello from Go
OK both pages and health checks passed; cleanup age 0s
```

Deployment built or reused both images, installed the units, requested both pages, and checked cleanup freshness. The final OK line comes after those checks.
