"""Run as barnbarn on Debian against the loaded policy and live Quadlets."""
import subprocess

from setools import SELinuxPolicy, TERuleQuery


def run(*args, check=True):
    return subprocess.run(args, capture_output=True, text=True, check=check)


def check_grants(policy, domain, permission, expected, object_class="file"):
    rules = TERuleQuery(
        policy, source=domain, tclass=[object_class], ruletype=["allow"], perms=[permission]
    )
    targets = {str(target) for rule in rules.results() for target in rule.target.expand()}
    if targets != expected:
        raise RuntimeError(f"{domain} {permission}: expected {expected}, found {targets}")


def main():
    if run("/usr/sbin/getenforce").stdout.strip() != "Enforcing":
        raise RuntimeError("This check requires enforcing SELinux")
    policy = SELinuxPolicy("/sys/fs/selinux/policy")
    for role, stem in (("proxy", "tunnelbana"), ("idp", "idp"), ("rp", "rp")):
        name = f"ch21-{role}"
        domain = f"ch21_{stem}_t"
        approved = {f"ch21_{stem}_exec_t"}
        check_grants(policy, domain, "entrypoint", approved)
        check_grants(policy, domain, "execute_no_trans", approved if role == "idp" else set())
        for permission in ("transition", "dyntransition"):
            check_grants(policy, domain, permission, set(), "process")

        label = run("podman", "inspect", "--format", "{{.ProcessLabel}}", name).stdout.strip()
        if label.split(":", 3)[2] != domain:
            raise RuntimeError(f"{name} has unexpected label {label}")
        image = run("podman", "inspect", "--format", "{{.Image}}", name).stdout.strip()
        uid = run("podman", "run", "--rm", "--pull=never", "--network=none", "--read-only",
                  "--cap-drop=all", "--security-opt=no-new-privileges", "--user=10001:10001",
                  "--no-healthcheck", "--entrypoint=/usr/bin/id", image, "-u")
        if uid.stdout.strip() != "10001":
            raise RuntimeError(f"{name}: baseline id -u returned {uid.stdout!r}")
        denied = run("podman", "exec", name, "/usr/bin/id", "-u", check=False)
        if denied.returncode == 0 or "permission denied" not in denied.stderr.lower():
            raise RuntimeError(f"{name}: expected an execution denial, got {denied}")
        print(f"{name}: matched {domain}, baseline id succeeded, confined id denied")

        if role != "proxy":
            # Start the approved interpreter, then test exec from inside the domain.
            probe = """
import subprocess, sys
def can_start(*command):
    try:
        subprocess.run(command, check=True)
    except PermissionError:
        return False
    return True

if can_start('/usr/bin/id', '-u'):
    sys.exit('unexpected permission to start id')
if can_start(sys.executable, '-c', 'pass') != (sys.argv[1] == 'idp'):
    sys.exit('unexpected Python child execution decision')
"""
            run("podman", "exec", name, "/app/.venv/bin/python", "-c", probe, role)
            print(f"{name}: Python child execution matched the policy")


if __name__ == "__main__":
    main()
