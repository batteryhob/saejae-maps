#!/usr/bin/env python3
"""Check the maintained pstack-format skills without running any Markdown commands."""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[4]
BASE = ROOT / ".agents/skills"
SKILLS = ("terrain", "environment-art", "landmarks", "integration-qa")
STEPS = ["Launch", "Doctor", "Drive", "Evidence", "Cleanup", "Helpers"]
FEATURE = ["Sub-features", "How to get to it (user POV)", "Driving it with Godot", "Gotchas"]
LINK = re.compile(r"\]\(([^) #]+)(?:#[^)]*)?\)")
BLOCK = re.compile(r"^```(?:sh|bash)\n(.*?)^```", re.S | re.M)
DRIVER = re.compile(r'"\$qa" (drive|capture|replay) "\$run" (\S+)(?:[ \t]+([a-z]+)\b)?')
PATH = re.compile(r'(?<![\w./-])(?:tests|tools|art|maps|pieces|src|grotto|jeongja|gwan|hongye|'
                  r'seonghwang|seokdeung)/[\w./-]+\.(?:gd|json|py|tscn|gdshaderinc|gdshader)\b')


def read(file):
    return file.read_text(encoding="utf-8") if file.is_file() else ""


def audit():
    errors = []
    uses = defaultdict(set)
    counts = defaultdict(int)

    def verify(ok, file, reason):
        if not ok:
            errors.append(f"{file.relative_to(ROOT)}: {reason}")

    def resource(page, target):
        dest = target.resolve()
        ok = ROOT in dest.parents and dest.exists()
        verify(ok, page, f"missing or external target {target}")
        if ok:
            uses[dest.relative_to(ROOT).as_posix()].add(page.relative_to(ROOT).as_posix())
        return ok

    def document(file, expected=None):
        data = read(file)
        verify(data.strip(), file, "empty or missing document")
        if expected:
            headings = re.findall(r"^## (.+)$", data, re.M)
            verify(headings == expected, file, f"sections should be {expected}")
            parts = re.split(r"^## .+$", data, flags=re.M)
            verify(all(p.strip() for p in parts), file, "empty section")
        for link in LINK.findall(data):
            if "://" not in link:
                resource(file, file.parent / link)
        verify(data.count("```") % 2 == 0, file, "unclosed code fence")
        for body in BLOCK.findall(data):
            counts["shell"] += 1
            result = subprocess.run(["bash", "--noprofile", "--norc", "-n"], input=body,
                                    capture_output=True, text=True, env={"PATH": "/usr/bin:/bin"})
            verify(result.returncode == 0, file, result.stderr.strip())
            for path in PATH.findall(body):
                resource(file, ROOT / path)
            for op, path, keys in DRIVER.findall(body):
                counts["recipes"] += 1
                source = ROOT / path
                if not resource(file, source):
                    continue
                verify(source.suffix == (".gd" if op == "drive" else ".json"), file, f"bad {op}: {path}")
                if op in ("capture", "replay"):
                    try:
                        config = json.loads(read(source))
                        if op == "capture":
                            verify(keys and all(config.get(k) for k in keys), file, f"shot keys {keys}: {path}")
                        else:
                            verify(config.get("runs"), file, f"no runs in {path}")
                    except (ValueError, AttributeError) as exc:
                        verify(False, file, f"{path}: {exc}")
        return data

    catalog = document(BASE / "README.md")
    for suffix in (*SKILLS, "skill-maintenance"):
        name = "saejae-" + suffix
        folder = BASE / name
        skill = folder / "SKILL.md"
        adapter = ROOT / ".claude/skills" / name / "SKILL.md"
        maintenance = suffix == "skill-maintenance"
        data = document(skill, ["Outcomes", "Edit scope", "Pass"] if maintenance else STEPS)
        wrapper = document(adapter)
        verify(f"]({name}/SKILL.md)" in catalog, skill, "missing from skill catalog")
        header, _, body = data.partition("\n---\n")
        verify(re.fullmatch(r'---\nname: ' + re.escape(name) +
                            r'\ndescription: "[^\n]+"\ndisable-model-invocation: true', header)
               and body.lstrip().startswith("# "), skill, "invalid skill header")
        verify(wrapper.partition("\n---\n")[0] == header and
               f"](../../../.agents/skills/{name}/SKILL.md)" in wrapper, adapter, "adapter drift")
        for script in (folder / "scripts").glob("*.py"):
            verify(script.stat().st_mode & 0o111 and script.name in data, skill,
                   f"document executable {script.name}")
        for guide in (folder / "references").glob("*.md"):
            document(guide)
            verify(f"](references/{guide.name})" in data, skill, f"unlinked guide {guide.name}")
        if maintenance:
            continue
        verify("](features/README.md)" in data, skill, "link feature index")
        index = folder / "features/README.md"
        listing = document(index)
        features = sorted(p for p in index.parent.glob("*.md") if p != index)
        entries = [link for link in LINK.findall(listing) if "/" not in link and link.endswith(".md")]
        verify(features and sorted(entries) == [p.name for p in features], index,
               "feature index must link every page exactly once")
        for page in features:
            document(page, FEATURE)
            counts["features"] += 1
    return errors, uses, dict(counts)


def changes(ref):
    commit = subprocess.check_output(
        ["git", "rev-parse", "--verify", "--end-of-options", ref + "^{commit}"],
        cwd=ROOT, text=True).strip()

    def names(*args):
        return set(subprocess.check_output(["git", *args], cwd=ROOT, text=True).split("\0")) - {""}
    return names("diff", "--name-only", "--no-renames", "-z", commit, "--") | names(
        "ls-files", "-o", "--exclude-standard", "-z")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--since", help="show changed source files and direct skill references")
    args = parser.parse_args()
    errors, uses, counts = audit()
    if args.since:
        for path in sorted(changes(args.since)):
            if not path.startswith((".agents/", ".claude/")):
                print(path, "→", ", ".join(sorted(uses[path])) or "review indirect or missing references")
    for error in errors:
        print(error, file=sys.stderr)
    print("SKILLS", *[f"{k}={v}" for k, v in counts.items()], f"errors={len(errors)}")
    return int(bool(errors))


if __name__ == "__main__":
    sys.exit(main())
