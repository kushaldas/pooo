"""Check authoring structure; does not execute container or VM commands."""
from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parents[1]
errors = []
chapters = [p for p in (root / "src").glob("*.md") if not p.name.startswith("._")]
for path in chapters:
    text = path.read_text()
    if text.count("<details>") != text.count("</details>"):
        errors.append(f"{path.name}: unbalanced details")
    if text.count("<summary>") != text.count("</summary>"):
        errors.append(f"{path.name}: unbalanced summary")
    if sum(line.startswith("```") for line in text.splitlines()) % 2:
        errors.append(f"{path.name}: unbalanced code fences")
    for target in re.findall(r"\]\(([^)]+)\)", text):
        if "://" in target or target.startswith("#"):
            continue
        if not (path.parent / target.split("#", 1)[0]).exists():
            errors.append(f"{path.name}: missing link {target}")
    for target in re.findall(r"\{\{#include\s+([^} ]+)\s*\}\}", text):
        if not (path.parent / target).exists():
            errors.append(f"{path.name}: missing include {target}")
summary = (root / "src/SUMMARY.md").read_text()
for path in chapters:
    if path.name != "SUMMARY.md" and f"({path.name})" not in summary:
        errors.append(f"{path.name}: not in SUMMARY")
if errors:
    print("\n".join(errors), file=sys.stderr)
    sys.exit(1)
print(f"PASS: {len(chapters) - 1} chapters; local links, includes, and markup balanced")
