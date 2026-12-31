#!/usr/bin/env python3
"""Check the maintained pstack-format skills without running any Markdown commands."""
import argparse
import ast
from collections import defaultdict
import json
from pathlib import Path
import re
import shlex
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[4]
BASE = ROOT / ".agents/skills"
sys.path.insert(0, str(BASE / "saejae-integration-qa/scripts"))
from verify import drive_inputs, shot_labels

FIELDS = ("terrain", "environment-art", "landmarks", "integration-qa")
SKILLS = ("level-review", *FIELDS, "skill-maintenance")
STEPS = ["Launch", "Doctor", "Drive", "Evidence", "Cleanup", "Helpers"]
FEATURE = ["Sub-features", "How to get to it (user POV)", "Driving it with Godot", "Gotchas"]
LINK = re.compile(r"\]\(([^) #]+)(?:#[^)]*)?\)")
ANCHOR = re.compile(r"\]\(([^)# ]*)#([^)]+)\)")
BLOCK = re.compile(r"^```(\w*)\n(.*?)^```[ \t]*$", re.S | re.M)
INLINE_PY = re.compile(r"^.*?<<'PY'\s*$\n(.*?)^PY$", re.S | re.M)
PATH = re.compile(r'(?<![\w.-])(?:\.agents/skills|docs|tests|tools|art|maps|pieces|src|grotto|jeongja|gwan|hongye|'
                  r'seonghwang|seokdeung|waymark)/[\w./-]+\.(?:gd|json|py|tscn|gdshaderinc|gdshader)\b')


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
        prose = BLOCK.sub("", data)
        for link in LINK.findall(prose):
            if "://" not in link:
                resource(file, file.parent / link)
        # A link to the right file but the wrong procedure still strands a reader.
        for link, heading in ANCHOR.findall(prose):
            if "://" in link:
                continue
            target = (file.parent / link).resolve() if link else file
            if ROOT not in target.parents or not target.is_file():
                continue
            titles = re.findall(r"^#{1,6} (.+)$", BLOCK.sub("", read(target)), re.M)
            slugs = {re.sub(r"[^\w -]", "", t.lower()).replace(" ", "-") for t in titles}
            verify(heading in slugs, file, f"missing heading {link}#{heading}")
        verify("```" not in prose, file, "unclosed or unsupported code fence")
        for lang, body in BLOCK.findall(data):
            if lang == "json":
                try:
                    json.loads(body)
                except ValueError as exc:
                    verify(False, file, f"invalid JSON: {exc}")
            if lang not in ("bash", "sh"):
                continue
            counts["shell"] += 1
            result = subprocess.run(["bash", "--noprofile", "--norc", "-n"], input=body,
                                    capture_output=True, text=True, env={"PATH": "/usr/bin:/bin"})
            verify(result.returncode == 0, file, result.stderr.strip())
            for snippet in INLINE_PY.findall(body):
                counts["python"] += 1
                try:
                    ast.parse(snippet)
                except SyntaxError as exc:
                    verify(False, file, f"invalid inline Python: {exc}")
            for path in PATH.findall(body):
                resource(file, ROOT / path)
            for line in body.replace("\\\n", " ").splitlines():
                match = re.search(r'\bpython3(?:\s+-B)?\s+"\$qa"(?=\s|$)', line)
                if not match:
                    continue
                try:
                    cmd = shlex.split(line[match.end():], comments=True)
                except ValueError as exc:
                    verify(False, file, str(exc))
                    continue
                if cmd and cmd[0] in ("launch", "doctor", "cleanup"):
                    verify(cmd[1:] == ["$run"] or cmd == ["cleanup", "$before"], file, f"invalid QA command: {line}")
                    continue
                if len(cmd) < 3 or cmd[0] not in ("walk", "drive", "capture", "replay") or cmd[1] != "$run":
                    verify(False, file, f"invalid QA command: {line}")
                    continue
                op, _, path, *args = cmd
                counts["recipes"] += 1
                if op == "walk":
                    verify(len(args) <= 1 and (path == "$maps" or (
                           re.fullmatch("[a-z]+", path) and len(set(path)) == len(path)
                           and all((ROOT / f"maps/{key}.tscn").is_file() for key in path))),
                           file, f"invalid walk keys: {path}")
                    continue
                source = ROOT / path
                if not resource(file, source):
                    continue
                verify(source.suffix == (".gd" if op == "drive" else ".json"), file, f"bad {op}: {path}")
                if op == "drive" and "$" not in line.split('"$run"', 1)[-1] and "QA_MAP=" not in line:
                    try:
                        drive_inputs(ROOT, Path(path), args)
                    except ValueError as exc:
                        verify(False, file, f"invalid driver inputs: {line} ({exc})")
                if op in ("capture", "replay"):
                    try:
                        config = json.loads(read(source))
                        if op == "capture":
                            if len(args) != 1:
                                raise ValueError(f"capture needs one set of map letters: {line}")
                            shot_labels(config, args[0])
                        else:
                            verify(not args and config.get("runs") and all(
                                r.get("start") in ("map", "new", "resume") and r.get("steps")
                                for r in config["runs"]), file, f"bad replay: {line}")
                    except (ValueError, AttributeError) as exc:
                        verify(False, file, f"{'shot keys' if op == 'capture' else 'plan'} {path}: {exc}")
        return data

    catalog = document(BASE / "README.md")
    adapters = ROOT / ".claude/skills"
    expected = {"saejae-" + suffix for suffix in SKILLS}
    for base in (BASE, adapters):
        actual = {p.name for p in base.glob("saejae-*") if p.is_dir()}
        verify(actual == expected, base, f"unregistered or missing skills: {sorted(actual ^ expected)}")
    for suffix in SKILLS:
        name = "saejae-" + suffix
        folder = BASE / name
        skill = folder / "SKILL.md"
        adapter = adapters / name / "SKILL.md"
        review = suffix == "level-review"
        expected = STEPS if suffix in FIELDS else ["Outcomes", "Edit scope", "Pass"]
        data = document(skill, None if review else expected)
        counts["skills"] += 1
        wrapper = document(adapter)
        verify(catalog.count(f"]({name}/SKILL.md)") == 1, skill, "list once in skill catalog")
        verify(re.search(rf"^\${re.escape(name)} +\S", catalog, re.M), skill, "missing invocation example")
        verify("](../README.md#공통-절차)" in data, skill, "link shared workflow")
        header, _, body = data.partition("\n---\n")
        verify(re.fullmatch(r'---\nname: ' + re.escape(name) +
                            r'\ndescription: "[^\n]+"' + ("" if review else r"\ndisable-model-invocation: true"), header)
               and body.lstrip().startswith("# "), skill, "invalid skill header")
        verify(wrapper.partition("\n---\n")[0] == header and
               f"](../../../.agents/skills/{name}/SKILL.md)" in wrapper, adapter, "adapter drift")
        if review:
            # The stage ledger has template/reference documents and importable modules.
            for group in ("references", "templates"):
                for guide in (folder / group).glob("*.md"):
                    document(guide)
                    verify(f"]({group}/{guide.name})" in data, skill, f"unlinked guide {guide.name}")
            continue
        for script in (folder / "scripts").glob("*.py"):
            verify(script.stat().st_mode & 0o111 and script.name in data, skill,
                   f"document executable {script.name}")
        for guide in (folder / "references").glob("*.md"):
            document(guide)
            verify(f"](references/{guide.name})" in data, skill, f"unlinked guide {guide.name}")
        if suffix == "skill-maintenance":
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
            readers = uses.get(path, set())
            print(path, "→", ", ".join(sorted(readers)) or "review indirect or missing references")
    for error in errors:
        print(error, file=sys.stderr)
    print("SKILLS", *[f"{k}={v}" for k, v in counts.items()], f"errors={len(errors)}")
    return int(bool(errors))


if __name__ == "__main__":
    sys.exit(main())
