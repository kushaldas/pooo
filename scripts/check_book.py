"""Check authoring structure; does not execute container or VM commands."""
from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parents[1]
errors = []
chapters = [p for p in (root / "src").glob("*.md") if not p.name.startswith("._")]
# Check included prose too: retired transcripts must not ship with this course.
unsupported_host_terms = re.compile(r"\b(?:almalinux|dnf|yum)\b", re.IGNORECASE)
course_prose = set(chapters)
course_prose.update((root / "validation").glob("*.md"))
course_prose.update([root / "README.md", root / "AGENTS.md"])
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
        included = (path.parent / target).resolve()
        if not included.exists():
            errors.append(f"{path.name}: missing include {target}")
        elif included.suffix == ".md":
            course_prose.add(included)
for path in sorted(course_prose):
    for number, line in enumerate(path.read_text().splitlines(), 1):
        if unsupported_host_terms.search(line):
            errors.append(f"{path.relative_to(root)}:{number}: obsolete host instructions or evidence")
summary = (root / "src/SUMMARY.md").read_text()
for path in chapters:
    if path.name != "SUMMARY.md" and f"({path.name})" not in summary:
        errors.append(f"{path.name}: not in SUMMARY")
if errors:
    print("\n".join(errors), file=sys.stderr)
    sys.exit(1)
print(f"PASS: {len(chapters) - 1} chapters; links, includes, markup and Debian-only prose checked")
