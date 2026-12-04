#!/usr/bin/env python3
"""Manage only the chapter 23 loopback image-verification exception."""
import json
import os
from pathlib import Path
import sys
import tempfile

assert os.geteuid()==0
assert len(sys.argv)==2 and sys.argv[1] in ('add','remove')
path=Path('/etc/containers/policy.json')
policy=json.loads(path.read_text())
assert policy['default']==[{'type':'reject'}]
scopes=policy.setdefault('transports',{}).setdefault('docker',{})
name='127.0.0.1:15090/course/caddy'
value=[{'type':'insecureAcceptAnything'}]
if sys.argv[1]=='add':
    assert name not in scopes, 'Inspect the existing exception before proceeding'
    scopes[name]=value
else:
    assert scopes.get(name)==value, 'The course exception is missing or changed'
    del scopes[name]
fd,temporary=tempfile.mkstemp(prefix='.course-policy-',dir=path.parent)
try:
    with os.fdopen(fd,'w') as stream:
        stream.write(json.dumps(policy,indent=2)+'\n')
        stream.flush();os.fsync(stream.fileno())
    os.chmod(temporary,0o644)
    os.replace(temporary,path)
finally:
    Path(temporary).unlink(missing_ok=True)
print(sys.argv[1],name,'only; default rejection retained')
