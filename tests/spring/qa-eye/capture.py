#!/usr/bin/env python3
"""Stage 1–3 visual QA on an isolated copy using the active X11 display."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import time

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
TRAVEL = HERE.parent / "qa-travel"
VIEWPOINTS = HERE.parents[1] / "viewpoints"
SHARED_SCRIPTS = (VIEWPOINTS / "sweep.gd", VIEWPOINTS / "vista.gd",
                  TRAVEL / "transit.gd", TRAVEL / "adapter.gd", TRAVEL / "play.py")
sys.path.insert(0, str(TRAVEL))
import play
import scout
import vistas

VIEW = (1280, 720)
NORTH = (1440, 1440)


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def dump(path, obj):
    path.write_text(json.dumps(obj, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def sha(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def png(path, size):
    with path.open("rb") as stream:
        header = stream.read(24)
    if (header[:8] != b"\x89PNG\r\n\x1a\n" or len(header) < 24
            or struct.unpack(">II", header[16:24]) != size or path.stat().st_size < 8000):
        raise RuntimeError(f"Bad PNG: {path}")
    return sha(path)


def outside(path, source):
    path = path.expanduser().resolve()
    roots = [source, HERE.parent]
    if play.PROJECT:
        roots.append(play.PROJECT)
    if any(path.is_relative_to(root) for root in roots):
        raise ValueError(f"Choose a location outside the project and QA tools: {path}")
    return path


def labels(phase, ticks):
    names = [s.get("shot", s.get("sample")) for s in phase["steps"]
             if "shot" in s or "sample" in s]
    names += [f"tick_{n:08d}" for n in ticks]
    if (not all(isinstance(s, str) and re.fullmatch(r"[a-zA-Z0-9_-]+", s) for s in names)
            or len(set(names)) != len(names)):
        raise ValueError("Shot/sample names must be distinct letters, numbers, underscores or dashes.")
    return names


def entry(field):
    return {"runs": [{"start": "map", "map": field, "entry": play.ENTRIES[field][0],
                      "steps": [{"op": "hold", "ticks": 235, "shot": field + "_entry"},
                                {"op": "hold", "ticks": 32, "hold": {"move_forward": 1},
                                 "shot": field + "_step"}]}]}


def select(rows, maps):
    selected = [r for r in rows if r["map"] in maps]
    vistas.verify_rows(selected)
    if {r["map"] for r in selected} != set(maps):
        raise ValueError("Missing selected field in --cases")
    return selected


def options():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--stage", type=int, choices=list(play.FIELDS), required=True)
    p.add_argument("--maps", nargs="+", help="default: all three fields of the stage")
    p.add_argument("--source", type=Path, help="directory with project.godot, default: enclosing project")
    p.add_argument("--out", type=Path, help="new directory outside the project, default: system temp")
    p.add_argument("--cases", type=Path, help="stationary views as in tests/viewpoints/vistas.json")
    p.add_argument("--before", type=Path, help="compare stationary cameras with previous vistas.json")
    p.add_argument("--plan", type=Path, help="qa-travel action plan with shot/sample labels or --ticks")
    p.add_argument("--ticks", type=int, nargs="+", default=[], help="capture exact input ticks")
    p.add_argument("--tick-run", type=int, default=0, help="zero-based phase for --ticks")
    p.add_argument("--tilt", action="store_true", help="render two oblique relief shots with north")
    p.add_argument("--no-north", action="store_true")
    p.add_argument("--no-entry", action="store_true")
    p.add_argument("--sight", action="store_true", help="additional authored see/hide ray tests")
    p.add_argument("--trace", type=Path, nargs="+", help="find vista candidates from frames.jsonl")
    p.add_argument("--count", type=int, choices=range(1, 7), default=3)
    p.add_argument("--spacing", type=float, default=18)
    p.add_argument("--dry-run", action="store_true", help="validate paths and inputs without Godot or output")
    a = p.parse_args()
    a.source = play.find_project(a.source.expanduser() if a.source else None)
    a.fields = play.FIELDS[a.stage]
    a.maps = a.maps or a.fields
    if set(a.maps) - set(a.fields) or len(a.maps) != len(set(a.maps)):
        p.error(f"select unique fields from {a.fields}")
    if a.ticks and (not a.plan or min(a.ticks) < 1):
        p.error("--ticks requires --plan and positive tick numbers")
    if a.before and not (a.cases or a.trace):
        p.error("supply --cases or --trace when comparing")
    if a.trace and a.cases:
        p.error("use --trace to generate new inputs or --cases to repeat them")
    if not math.isfinite(a.spacing) or a.spacing <= 0:
        p.error("spacing must be finite and positive")
    a.render = bool(a.cases or a.trace or a.plan or not a.no_entry or not a.no_north)
    if not a.render and not a.sight:
        p.error("nothing requested")
    paths = [a.source / "project.godot", a.source / "main.tscn", *SHARED_SCRIPTS, *(a.trace or [])]
    for m in a.maps:
        paths.extend(a.source / "maps" / (m + suffix) for suffix in (".tscn", "_data.gd"))
        play.validate(entry(m), a.stage)
    for path in paths:
        if not path.is_file():
            p.error(f"missing {path}")
    try:
        if a.out:
            a.out = outside(a.out, a.source)
            if a.out.exists():
                p.error("choose a new output directory")
        else:
            outside(Path(tempfile.gettempdir()), a.source)
        default = Path(tempfile.gettempdir()) / f"saejae-qa-display-{os.getuid()}.lock"
        a.lock = outside(Path(os.environ.get("SAEJAE_QA_DISPLAY_LOCK") or default), a.source)
        if a.out and a.lock.is_relative_to(a.out):
            p.error("use a shared lock outside the run directory")
        if a.plan:
            a.plan = read(a.plan)
            play.validate(a.plan, a.stage)
            if not 0 <= a.tick_run < len(a.plan["runs"]):
                p.error("invalid --tick-run")
            count = 0
            for i, phase in enumerate(a.plan["runs"]):
                count += len(labels(phase, a.ticks if a.tick_run == i else []))
                if any(step.get("op") == "clearing" for step in phase["steps"]):
                    p.error("use qa-travel for the clearing audit")
            if not count:
                p.error("plan needs shot/sample fields or --ticks")
        if a.cases:
            a.cases = select(read(a.cases), a.maps)
        if a.before:
            a.before = [r for r in read(a.before) if r["field"] in a.maps]
            if not a.before:
                p.error("no baseline for selected maps")
    except (ValueError, KeyError, TypeError, OSError) as exc:
        p.error(str(exc))
    if not a.dry_run:
        if not shutil.which("godot"):
            p.error("Godot 4.7.2 must be on PATH")
        if a.render and not os.environ.get("DISPLAY"):
            p.error("set DISPLAY or launch under xvfb-run (see README.md)")
    return a


class Capture:
    def __init__(self, opt, out, tmp):
        self.opt = opt
        self.out = out
        self.tmp = tmp
        self.game = tmp / "project"
        self.qa = out / "qa"
        self.manifest = {"stage": opt.stage, "maps": opt.maps, "runs": [], "images": {},
                         "time": time.time(), "completed": False, "ticks": opt.ticks,
                         "tick_run": opt.tick_run, "spacing": opt.spacing, "count": opt.count}

    def log(self):
        dump(self.out / "manifest.json", self.manifest)

    def freeze(self):
        self.game.mkdir()
        self.qa.mkdir()
        for part in play.project_parts(self.opt.source):
            source = self.opt.source / part
            if source.is_file():
                shutil.copyfile(source, self.game / part)
            elif source.is_dir():
                shutil.copytree(source, self.game / part,
                                ignore=shutil.ignore_patterns(".git", ".godot", "*.tmp"))
        # In this copy vista.gd extends qa-eye's views.gd, which reads EYE_MAPS.
        for path in [*HERE.glob("*.gd"), *HERE.glob("*.py"), *SHARED_SCRIPTS]:
            shutil.copyfile(path, self.qa / path.name)
        hashes = {str(f.relative_to(self.game)): sha(f) for f in sorted(self.game.rglob("*")) if f.is_file()}
        for name, digest in hashes.items():
            if sha(self.opt.source / name) != digest:
                raise RuntimeError(f"Source changed while copying {name}")
        self.manifest["game_sha256"] = hashes
        self.manifest["qa_sha256"] = {f.name: sha(f) for f in sorted(self.qa.iterdir())}
        self.manifest["godot"] = subprocess.check_output(
            ["godot", "--version"], text=True, cwd=self.tmp, env=self.env(self.tmp / "version")).strip()
        self.godot(self.out / "import", None, self.tmp / "import", headless=True)

    def env(self, home):
        home.mkdir(parents=True, exist_ok=True)
        (home / "runtime").mkdir(mode=0o700, exist_ok=True)
        env = dict(os.environ, HOME=str(home), XDG_CACHE_HOME=str(self.tmp / "render-cache"),
                   XDG_CONFIG_HOME=str(home / "config"), XDG_DATA_HOME=str(home / "data"),
                   XDG_RUNTIME_DIR=str(home / "runtime"), TMPDIR=str(self.tmp),
                   LP_NUM_THREADS="2", OMP_NUM_THREADS="1", EYE_MAPS=",".join(self.opt.fields))
        env.pop("WAYLAND_DISPLAY", None)
        authority = Path.home() / ".Xauthority"
        if authority.is_file():
            env.setdefault("XAUTHORITY", str(authority))
        return env

    def godot(self, folder, script, home, *, size=VIEW, headless=False, extra=None, opts=()):
        folder.mkdir(parents=True, exist_ok=True)
        env = self.env(home)
        env.update(extra or {})
        cmd = ["godot", "--path", str(self.game), "--audio-driver", "Dummy"]
        if not script:
            cmd += ["--headless", "--editor", "--import"]
        else:
            cmd += ["--fixed-fps", "60", "--disable-render-loop"]
            if headless:
                cmd += ["--headless"]
            else:
                cmd += ["--display-driver", "x11", "--resolution", "%dx%d" % size,
                        "--rendering-method", "gl_compatibility"]
            cmd += ["--script", str(self.qa / script), "--", f"--stage={self.opt.stage}", *opts]
        log = folder / "engine.log"
        def portable(arg):
            return arg.replace(str(self.tmp), "$TEMP").replace(str(self.out), "$OUT")
        info = {"command": [portable(arg) for arg in cmd], "output": str(folder.relative_to(self.out)),
                "env": {k: portable(v) for k, v in (extra or {}).items()}}
        self.manifest["runs"].append(info)
        self.log()
        print("start", info["output"], flush=True)
        with play.display_lock(not headless):
            start = time.monotonic()
            with log.open("w", encoding="utf-8") as stream:
                proc = subprocess.run(cmd, cwd=folder, env=env, stdout=stream, stderr=subprocess.STDOUT,
                                      timeout=900)
        txt = log.read_text(encoding="utf-8", errors="replace")
        info.update(seconds=round(time.monotonic() - start, 2), returncode=proc.returncode)
        self.log()
        if proc.returncode or "ERROR:" in txt or "SCRIPT ERROR" in txt:
            raise RuntimeError(f"Inspect {log}\n" + txt[-1200:])
        print("done", info["output"], info["seconds"], "s", flush=True)

    def image(self, path, size=VIEW):
        key = str(path.relative_to(self.out))
        self.manifest["images"][key] = png(path, size)
        return key

    def replay(self, plan, name):
        dump(self.out / (name + ".json"), plan)
        shots = []
        for i, phase in enumerate(plan["runs"]):
            folder = self.out / name / (f"{i:03d}-" + phase["start"])
            folder.mkdir(parents=True)
            shutil.copyfile(self.qa / "adapter.gd", folder.parent / "adapter.gd")
            ticks = self.opt.ticks if name == "plan" and self.opt.tick_run == i else []
            requested = labels(phase, ticks)
            config = dict(phase, fields=self.opt.fields, stage=self.opt.stage,
                          first_map=self.opt.fields[0], tail=False)
            dump(folder / "run.json", config)
            flags = ["--log=" + str(folder)]
            if phase["start"] == "map":
                flags += ["--entry=" + phase["entry"]]
            self.godot(folder, "replay.gd", self.tmp / name,
                       extra={"EYE_TICKS": ",".join(map(str, ticks))}, opts=flags)
            rows = [json.loads(line) for line in (folder / "events.jsonl").read_text().splitlines()]
            views = [r for r in rows if r["event"] == "shot"]
            if sorted(r["data"]["name"] for r in views) != sorted(requested):
                raise RuntimeError("Missed marked shot")
            if read(folder / "result.json")["error"]:
                raise RuntimeError("Replay failed")
            self.manifest["runs"][-1]["frames"] = sha(folder / "frames.jsonl")
            for row in views:
                row["file"] = self.image(folder / (row["data"]["name"] + ".png"))
                shots.append(row)
            dump(folder / "shots.json", views)
        return shots

    def search(self):
        rows, traces = [], []
        positions = self.out / "positions.txt"
        hashes = self.manifest["game_sha256"]
        with positions.open("w", encoding="utf-8") as file:
            print("route map tick floor x y z direction_yaw", file=file)
            for i, path in enumerate(self.opt.trace):
                tag = "trace" + str(i)
                origin = path.resolve().parent.parent / "manifest.json"
                prior = {}
                if origin.is_file():
                    report = read(origin)
                    if report.get("stage", self.opt.stage) != self.opt.stage:
                        raise ValueError(f"{tag} belongs to another stage")
                    prior = report.get("game_sha256", {}) or {
                        n.removeprefix("project/"): v for n, v in report.get("sha256", {}).items()
                        if n.startswith("project/")}
                delta = None
                if prior:
                    delta = sorted(k for k in set(prior) | set(hashes) if prior.get(k) != hashes.get(k))
                if delta:
                    print("Trace from a different source. Re-check actual route.", delta, flush=True)
                traces.append({"route": tag, "sha256": sha(path), "changed_files": delta})
                for row in scout.samples(tag, path, self.opt.spacing):
                    print(row, file=file)
        dump(self.out / "traces.json", traces)
        for m in self.opt.maps:
            depth = self.out / (m + "-depth.jsonl")
            self.godot(self.out / ("scan-" + m), "sweep.gd", self.tmp / ("scan-" + m),
                       headless=True, extra=dict(FIELD=m, OUT=str(depth), LIST=str(positions)))
            batch = list(scout.choose(m, depth))[:self.opt.count]
            if not batch:
                raise RuntimeError("No matching candidate for " + m)
            rows.extend(batch)
        return select(rows, self.opt.maps)

    def shoot(self, rows):
        dump(self.out / "cases.json", rows)
        now = []
        for m in self.opt.maps:
            folder = self.out / ("vista-" + m)
            folder.mkdir()
            cases = folder / "input.json"
            wanted = [r for r in rows if r["map"] == m]
            dump(cases, wanted)
            self.godot(folder, "vista.gd", self.tmp / folder.name,
                       extra=dict(CASES=str(cases), DEST=str(folder), FIELD=m))
            batch = read(folder / (m + "-views.json"))
            if [r["id"] for r in batch] != [r["id"] for r in wanted]:
                raise RuntimeError("Capture IDs changed")
            for row in batch:
                key = self.image(folder / (row["id"] + ".png"))
                row["image_sha256"] = self.manifest["images"][key]
            now.extend(batch)
        dump(self.out / "vistas.json", now)
        if self.opt.before:
            vistas.compare(rows, self.opt.before, now)

    def north(self, m):
        folder = self.out / ("north-" + m)
        self.godot(folder, "overhead.gd", self.tmp / folder.name, size=NORTH,
                   extra=dict(QA_OUT=str(folder), QA_MAP=m, QA_ORTHO="isolated", QA_TILT="yes" if self.opt.tilt else ""))
        self.image(folder / (m + "-north.png"), NORTH)
        check = read(folder / (m + "-ortho.json"))
        if self.opt.tilt:
            for label in ("relief", "sides"):
                self.image(folder / (m + "-" + label + ".png"), NORTH)
                if check[label]["saved"] != 0:
                    raise RuntimeError(f"Bad oblique view {label}")
        if (check["map"] != m or check["north"]["axis"] != "(0.0, 1.0, 0.0)"
                or check["north"]["up"] != "(0.0, 0.0, -1.0)"):
            raise RuntimeError(f"North orientation changed: {check}")

    def run(self):
        self.freeze()
        live = []
        for m in self.opt.maps:
            if not self.opt.no_entry:
                live.extend(self.replay(entry(m), "entry-" + m))
            if not self.opt.no_north:
                self.north(m)
            if self.opt.sight:
                folder = self.out / ("sight-" + m)
                self.godot(folder, "sight.gd", self.tmp / folder.name, headless=True,
                           extra=dict(QA_MAP=m, QA_OUT=str(folder)))
                proof = read(folder / (m + "-sight.json"))
                if proof["id"] != m or not proof["records"] or proof["mismatches"]:
                    raise RuntimeError("Missing or invalid sight observations")
        if self.opt.plan:
            live.extend(self.replay(self.opt.plan, "plan"))
        dump(self.out / "live.json", live)
        if self.opt.cases or self.opt.trace:
            self.shoot(self.search() if self.opt.trace else self.opt.cases)
        self.manifest["completed"] = True
        self.log()
        print(self.out, "PNG", len(self.manifest["images"]))


def main():
    opt = options()
    if opt.dry_run:
        print(f"Inputs valid: stage {opt.stage}, fields {','.join(opt.maps)}. Godot not started.")
        return
    if opt.out:
        out = opt.out
        out.mkdir(mode=0o700, parents=True, exist_ok=False)
    else:
        out = Path(tempfile.mkdtemp(prefix="saejae-eye-")).resolve()
    print(out, flush=True)
    with tempfile.TemporaryDirectory(dir=out, prefix="working-") as name:
        Capture(opt, out, Path(name)).run()


if __name__ == "__main__":
    main()
