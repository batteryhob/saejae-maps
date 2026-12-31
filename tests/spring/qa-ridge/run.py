#!/usr/bin/env python3
"""Compare the F14 and F15 ridge, movement and sightline samples outside both projects."""

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent


def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--before", required=True, type=Path, help="F14 project with no art overrides"
    )
    parser.add_argument(
        "--after", required=True, type=Path, help="F15 project with no art overrides"
    )
    parser.add_argument(
        "--out", type=Path, help="New work directory outside both projects"
    )
    parser.add_argument(
        "--trace",
        action="append",
        default=[],
        help="Optional label=frames.jsonl from a prior F run",
    )
    parser.add_argument("--godot", default="godot")
    args = parser.parse_args()
    roots = [args.before.resolve(), args.after.resolve()]
    for src in roots:
        if (
            not (src / "maps/f_data.gd").is_file()
            or not (src / "project.godot").is_file()
        ):
            parser.error("Expected a complete graybox project for map F")
    if args.out:
        out = args.out.resolve()
        if any(out == src or src in out.parents for src in roots):
            parser.error("Use an external output directory")
        out.mkdir(parents=True, exist_ok=False)
    else:
        out = Path(tempfile.mkdtemp(prefix="saejae-ridge-")).resolve()
    print("Output", out, flush=True)
    env = dict(
        os.environ,
        PYTHONDONTWRITEBYTECODE="1",
        OPENBLAS_NUM_THREADS="1",
        MKL_NUM_THREADS="1",
        OMP_NUM_THREADS="1",
    )
    trace_dir = out / "traces"
    trace_dir.mkdir()
    for arg in args.trace:
        label, sep, name = arg.partition("=")
        if not sep or not re.fullmatch(r"[a-zA-Z0-9_-]+", label):
            parser.error("Use --trace label=path")
        tracefile = trace_dir / (label + ".npz")
        if tracefile.exists():
            parser.error("Duplicate trace label")
        import numpy as np

        samples = []
        ticks = []
        with Path(name).open(encoding="utf-8") as f:
            for line in f:
                r = json.loads(line)
                if r.get("map") == "f" and "pos" in r:
                    samples.append(r["pos"])
                    ticks.append(r["tick"])
        if not ticks:
            parser.error("No F positions in " + label)
        np.savez(
            tracefile, pos=np.asarray(samples), tick=np.asarray(ticks, dtype=np.int32)
        )
    # Keep suite.py's relative paths intact while instrumenting only the copy.
    observer = out / "observer"
    harness = observer / "spring" / "qa-art"
    harness.mkdir(parents=True)
    shutil.copyfile(HERE.parents[1] / "canopy.gd", observer / "canopy.gd")
    (harness.parent / "qa-travel").mkdir()
    shutil.copyfile(HERE.parent / "qa-travel/play.py", harness.parent / "qa-travel/play.py")
    for p in (HERE.parent / "qa-art").iterdir():
        if p.suffix in (".py", ".gd"):
            shutil.copyfile(p, harness / p.name)
    sight = harness / "sight.gd"
    code = sight.read_text(encoding="utf-8")
    mark = "\tcam.current = true"
    if code.count(mark) != 1:
        parser.error("Check the entry point of qa-art/sight.gd")
    code = code.replace(mark, mark + "\n\tdump_ground()") + (
        HERE / "dump.gd.in"
    ).read_text(encoding="utf-8")
    sight.write_text(code, encoding="utf-8")
    py = [sys.executable, "-B"]
    failed = False
    for name, src in zip(["before", "after"], roots):
        cmd = py + [
            str(harness / "suite.py"),
            "--field",
            "f",
            "--source",
            str(src),
            "--part",
            "canopy",
            "--out",
            str(out / name),
            "--godot",
            args.godot,
        ]
        result = subprocess.run(cmd, check=False, env=env)
        if result.returncode:
            failed = True
            if not (out / name / "geom.json").exists():
                return 1
    for script in ("compare.py", "fringe.py"):
        subprocess.run(py + [str(HERE / script), str(out)], env=env, check=True)
    print(
        "Review overlap and ray changes in comparison.json and sampling in fringe.json"
    )
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(run())
