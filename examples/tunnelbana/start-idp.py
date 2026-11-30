"""Run the image's Django setup and supervisor using its virtualenv Python."""
import os
import subprocess
import sys

python = sys.executable
for args in (["idp_keys"], ["migrate", "--noinput"], ["collectstatic", "--noinput"]):
    subprocess.run([python, "manage.py", *args], check=True)

# The upstream supervisor starts the recovery worker and the supplied web command.
os.execv(python, [python, "-m", "config.serve", python, "-m", "gunicorn", *sys.argv[1:]])
