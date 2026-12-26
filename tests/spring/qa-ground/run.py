#!/usr/bin/env python3
"""Run the independent Saejae traversal and art checks against one frozen game."""

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[2] if len(HERE.parents) > 2 else Path.cwd()
ART = HERE.parent / "qa-art" / "suite.py"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=PROJECT)
    parser.add_argument("--out", type=Path, help="New output directory outside the game")
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--fields", nargs="+", choices=list("def"), default=list("def"))
    parser.add_argument("--part", choices=["all", "ground", "art"], default="all")
    args = parser.parse_args()
    src = args.source.resolve()
    out = args.out.resolve() if args.out else None
    if not shutil.which(args.godot):
        parser.error("Godot executable missing")
    if out and (src == out or src in out.parents):
        parser.error("Use --out outside the source tree")
    if len(set(args.fields)) != len(args.fields):
        parser.error("Duplicate fields")
    if not (src / "project.godot").is_file():
        parser.error("Missing project.godot, pass --source")
    if args.part != "ground" and not ART.is_file():
        parser.error("Missing sibling qa-art/suite.py")
    for field in args.fields:
        for suffix in (".tscn", "_data.gd"):
            if not (src / "maps" / (field + suffix)).is_file():
                parser.error("Missing " + field + suffix)
    if args.part != "ground" and any(
        (src / k).exists() and any((src / k).rglob("*.tscn")) for k in ("art", "pieces")
    ):
        parser.error("Art probes require the graybox baseline before overrides")
    if out is None:
        out = Path(tempfile.mkdtemp(prefix="saejae-spring-")).resolve()
    else:
        out.mkdir(parents=True, exist_ok=False)
    print("Output", out, flush=True)
    env = dict(os.environ, PYTHONDONTWRITEBYTECODE="1")
    py = [sys.executable, "-B"]

    def launch(cmd, dest=None):
        if dest:
            with dest.open("wb") as stream:
                return subprocess.run(py + cmd, env=env, stdout=stream).returncode
        return subprocess.run(py + cmd, env=env).returncode

    game = out / "snapshot"
    game.mkdir()
    for name in ("project.godot", "main.tscn", "src", "maps", "fonts", "art", "pieces"):
        path = src / name
        if path.is_file():
            shutil.copyfile(path, game / name)
        elif path.is_dir():
            shutil.copytree(
                path, game / name, ignore=shutil.ignore_patterns("*.uid", "*.import", ".godot")
            )
    if args.part != "art":
        (game / "tests").mkdir()
        for name in ("terrain_spec.gd", "cap_spec.gd"):
            path = src / "tests" / name
            if not path.is_file():
                path = PROJECT / "tests" / name
            if not path.is_file():
                parser.error("Missing tests/" + name)
            shutil.copyfile(path, game / "tests" / name)
    report = {
        "snapshot_sha256": {
            str(p.relative_to(game)): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in sorted(game.rglob("*"))
            if p.is_file()
        },
        "fields": {},
        "part": args.part,
    }
    for field in args.fields:
        common = ["--source", str(game), "--field", field, "--godot", args.godot]
        result = {}
        if args.part != "art":
            path = out / (field + "-ground")
            result["ground"] = launch(
                [
                    str(HERE / "tool.py"),
                    *common,
                    "--out",
                    str(path),
                    "--carry",
                    "--all-ways",
                    "check",
                    "straight",
                    "walls",
                    "floors",
                    "joins",
                    "slope",
                    "tops",
                    "terrain",
                    "cap",
                ]
            )
            if (path / "check.jsonl").is_file() and (path / "results.json").is_file():
                result["audit"] = launch(
                    [str(HERE / "audit.py"), str(path)], out / (field + "-coverage.json")
                )
            else:
                result["audit"] = 2
        if args.part != "ground":
            result["art"] = launch([str(ART), *common, "--out", str(out / (field + "-art"))])
        report["fields"][field] = result
        (out / "runs.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print("Exit codes", report["fields"], flush=True)
    return int(any(code for result in report["fields"].values() for code in result.values()))


if __name__ == "__main__":
    raise SystemExit(main())
