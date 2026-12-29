#!/usr/bin/env python3
"""Isolated QA for Saejae map data and motor geometry. Runs a frozen copy of the input tree."""

import argparse
import datetime
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PROJECT = ROOT.parents[2] if len(ROOT.parents) > 2 else Path.cwd()
MODES = "check terrain cap straight floors slope joins walls tops ledges"
FIELDS = "abcdefghijklmno"  # Three maps per stage, in play order
SPEC = {
    "terrain": ("terrain_spec.gd", "TERRAIN_UNIT rays="),
    "cap": ("cap_spec.gd", "CAP_UNIT rays="),
}


def files(game):
    for name in ("project.godot", "main.tscn", "src", "fonts", "maps", "pieces", "art"):
        path = game / name
        if path.is_file():
            yield path
        elif path.is_dir():
            yield from sorted(
                x
                for x in path.rglob("*")
                if x.is_file() and not x.name.endswith((".import", ".uid"))
            )


def h(x):
    return hashlib.sha256(x.read_bytes()).hexdigest()


def run():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--source", type=Path, default=PROJECT)
    p.add_argument("--out", type=Path, help="New directory for snapshot and reports")
    p.add_argument("--godot", default="godot", help="Godot executable")
    p.add_argument("--field", required=True, choices=list(FIELDS))
    p.add_argument("modes", nargs="+", choices=MODES.split())
    p.add_argument(
        "--only",
        default="",
        help="Comma separated IDs. Joins use from~to. Slope defaults to steepest per map.",
    )
    p.add_argument(
        "--extra-joins",
        default="",
        help="Comma separated floor~floor pairs, in addition to routes.via",
    )
    p.add_argument(
        "--carry",
        action="store_true",
        help="Keep a local map stone, verify hand/belt for wall bouts",
    )
    p.add_argument("--closed", action="store_true", help="Do not pre-open links")
    p.add_argument(
        "--offsets",
        default="0",
        help="Top-pilot start offset(s), in metres, relative to each authored way",
    )
    p.add_argument(
        "--all-ways", action="store_true", help="Pilot every authored route ending at the rim"
    )
    p.add_argument("--debugtop", action="store_true")
    p.add_argument("--timeout", type=int, default=1800, help="Seconds per mode")
    a = p.parse_args()
    src = a.source.resolve()
    out = a.out.resolve() if a.out else None
    if out and (src == out or src in out.parents):
        p.error("--out must be outside the project")
    if not (src / "project.godot").is_file():
        p.error("missing project.godot; pass --source")
    exe = shutil.which(a.godot)
    if not exe:
        p.error("Godot executable missing")
    exe = str(Path(exe).resolve())
    field = a.field
    stage = str(FIELDS.index(field) // 3 + 1)
    if not (src / "maps" / (field + "_data.gd")).is_file():
        p.error("missing data file")
    if len(set(a.modes)) != len(a.modes):
        p.error("repeated modes")
    if not all(re.fullmatch(r"[+-]?[0-9]+(?:\.[0-9]+)?", v) for v in a.offsets.split(",")):
        p.error("invalid --offsets")
    if out is None:
        out = Path(tempfile.mkdtemp(prefix="saejae-ground-")).resolve()
    else:
        out.mkdir(parents=True, exist_ok=False)
    print("Output", out, flush=True)
    game = out / "game"
    for srcfile in files(src):
        dst = game / srcfile.relative_to(src)
        dst.parent.mkdir(exist_ok=True, parents=True)
        shutil.copyfile(srcfile, dst)
    for name in ("check.gd", "segments.gd", "tool.py", "audit.py"):
        shutil.copyfile(ROOT / name, out / name)
    for mode in set(a.modes) & set(SPEC):
        name = SPEC[mode][0]
        sp = src / "tests" / name
        if not sp.is_file():
            sp = PROJECT / "tests" / name
        if not sp.is_file():
            p.error("missing tests/" + name)
        shutil.copyfile(sp, out / name)
    paths = [*files(game), *(x for x in out.iterdir() if x.is_file())]
    manifest = dict(
        source=str(src),
        field=field,
        stage=stage,
        args=sys.argv,
        utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),
        godot=exe,
        sha256={str(x.relative_to(out)): h(x) for x in sorted(paths)},
    )
    (out / "manifest.json").write_text(json.dumps(manifest, indent=2))
    results = {}
    for mode in a.modes:
        profile = out / ("profile-" + mode)
        profile.mkdir()
        report = out / (mode + ".jsonl")
        log = out / (mode + ".log")
        env = dict(
            os.environ,
            HOME=str(profile),
            XDG_CACHE_HOME=str(profile / "cache"),
            XDG_CONFIG_HOME=str(profile / "config"),
            XDG_DATA_HOME=str(profile / "data"),
            GODOT_SILENCE_ROOT_WARNING="1",
            FIELD=field,
            QA_MAP=field,
            MODE=mode,
            STAGE=stage,
            ONLY=a.only,
            ALL_WAYS="yes" if a.all_ways else "no",
            EXTRA_JOINS=a.extra_joins,
            CARRY="yes" if a.carry else "no",
            CLOSED="yes" if a.closed else "no",
            DEBUGTOP="yes" if a.debugtop else "no",
            OFFSETS=a.offsets,
            REPORT=str(report),
        )
        env.pop("DISPLAY", None)
        env.pop("WAYLAND_DISPLAY", None)
        for key in ("USERPROFILE", "APPDATA", "LOCALAPPDATA", "XDG_STATE_HOME", "XDG_RUNTIME_DIR"):
            folder = profile / key
            folder.mkdir(mode=0o700)
            env[key] = str(folder)
        script, marker = SPEC.get(
            mode, ("check.gd" if mode == "check" else "segments.gd", "QA_DONE ")
        )
        cmd = [
            exe,
            "--headless",
            "--fixed-fps",
            "60",
            "--path",
            str(game),
            "--script",
            str(out / script),
            "--",
            "--stage=" + stage,
        ]
        start = time.monotonic()
        print(field, mode, "starting", log, flush=True)
        with log.open("wb") as stream:
            try:
                rc = subprocess.run(
                    cmd,
                    env=env,
                    cwd=game,
                    stdout=stream,
                    stderr=subprocess.STDOUT,
                    timeout=a.timeout,
                ).returncode
            except subprocess.TimeoutExpired:
                rc = 124
        shutil.rmtree(profile)
        txt = log.read_text(errors="replace")
        rows = (
            [json.loads(line) for line in report.read_text(encoding="utf-8").splitlines()]
            if report.is_file()
            else []
        )
        errors = [line[:300] for line in txt.splitlines() if "ERROR:" in line]
        bad = [
            r["id"] + " " + str(r.get("direction", ""))
            for r in rows
            if r.get("ok") is not True or r.get("lost")
        ]
        valid = not errors and marker in txt and (mode in SPEC or len(rows) > 0)
        if mode in SPEC:
            valid = valid and bool(re.search(re.escape(marker) + r"[1-9]", txt))
        if mode in {"floors", "joins", "slope", "walls", "tops", "ledges"} and a.only:
            missing = set(a.only.split(",")) - {r["id"] for r in rows}
            if missing:
                valid = False
                errors.append("missing requested: " + ",".join(sorted(missing)))
        if mode == "slope":
            for ident in {r["id"] for r in rows}:
                expected = {"+", "-"} | {
                    str(x) + " " + sign for x in (-1.0, -0.5, 0.5, 1.0) for sign in "+-"
                }
                actual = [r["direction"] for r in rows if r["id"] == ident]
                if set(actual) != expected or len(actual) != len(expected):
                    valid = False
                    errors.append("slope direction mismatch " + ident + " " + str(actual))
        if (
            mode in {"straight", "floors", "joins", "slope", "walls", "tops", "ledges"}
            and a.carry
            and any(not r.get("carried") for r in rows)
        ):
            valid = False
            errors.append("missing carried stone ID")
        ok = valid and rc == 0 and not bad
        results[mode] = dict(
            ok=ok,
            finished=valid,
            rc=rc,
            elapsed=round(time.monotonic() - start, 2),
            rows=len(rows),
            errors=errors[:4],
            bad=bad,
            air_ticks=sum(r.get("air", 0) for r in rows),
            metres=round(sum(r.get("m", 0) for r in rows if r.get("why") != "overlap"), 2),
            overlaps=sum(r.get("why") == "overlap" for r in rows),
            markers=[line[:500] for line in txt.splitlines() if marker in line],
        )
        print(field, mode, results[mode], flush=True)
        (out / "results.json").write_text(json.dumps(results, indent=2, ensure_ascii=False))
        if not valid or (not ok and mode == "check"):
            break
    return 0 if len(results) == len(a.modes) and all(v["ok"] for v in results.values()) else 1


if __name__ == "__main__":
    raise SystemExit(run())
