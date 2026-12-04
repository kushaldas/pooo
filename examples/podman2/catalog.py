#!/usr/bin/python3
"""Render the single course record in the format used by podman2::container."""
import argparse
import json
from pathlib import Path

import yaml

here = Path(__file__).resolve().parent / "caddy"
policy_dir = here / "debian-13"
profile = yaml.safe_load((policy_dir / "profile.yaml").read_text())
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--course-registry", action="store_true", help="use the loopback update fixture")
if parser.parse_args().course_registry:
    profile["tag"] = "127.0.0.1:15090/course/caddy:lab"
level = "s0:c820,c821"
bindings = {
    key: {"path": f"/var/lib/sunet-podman2/data/course-caddy-{key}", "level": level}
    for key in profile["datasets"]
}
bindings["conf"]["caddyfile"] = True
print(json.dumps({
    "name": "course-caddy",
    "source": "sunet/caddy/1",
    "profile": profile,
    "cil": (policy_dir / (profile["module"] + ".cil")).read_text(),
    "quadlet": (here / "course-caddy.container").read_text(),
    "level": level,
    "bindings": bindings,
    "after": [],
}))
