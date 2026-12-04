#!/usr/bin/env python3
"""Add only the reviewed chapter 21 image scopes to the guest pull policy."""
import json
import os
from pathlib import Path
import platform
import tempfile

assert os.geteuid() == 0
assert platform.freedesktop_os_release()['ID'] == 'debian'
assert platform.freedesktop_os_release()['VERSION_ID'] == '13'
path = Path('/etc/containers/policy.json')
policy = json.loads(path.read_text())
assert policy['default'] == [{'type': 'reject'}], 'Review the existing default policy first'
scopes = policy.setdefault('transports', {}).setdefault('docker', {})
for scope in ('docker.sunet.se/tunnelbana', 'docker.io/kushaldas/django-idp', 'ghcr.io/astral-sh/uv'):
    accepted = [{'type': 'insecureAcceptAnything'}]
    assert scope not in scopes or scopes[scope] == accepted, 'Existing scope has different verification requirements: ' + scope
    scopes[scope] = accepted
content = json.dumps(policy, indent=2) + '\n'
if content != path.read_text():
    fd, temporary = tempfile.mkstemp(prefix='.pooo-policy-', dir=path.parent)
    try:
        with os.fdopen(fd, 'w') as stream:
            stream.write(content)
            stream.flush()
            os.fsync(stream.fileno())
        os.chmod(temporary, 0o644)
        os.replace(temporary, path)
    finally:
        Path(temporary).unlink(missing_ok=True)
print('Chapter 21 image scopes allowed; default rejection retained. TLS is required, image signatures are not asserted.')
