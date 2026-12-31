#!/usr/bin/env python3
"""Saejae external geometry and replacement QA. Fresh headless processes with isolated user data."""

import argparse
import datetime
import hashlib
import json
import os
import runpy
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

sys.dont_write_bytecode = True
from fixtures import (  # noqa: E402
    cases, fixtures, malformed_visual, overlay, rejection_errors, verify_collision,
)

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[2] if len(HERE.parents) > 2 else Path.cwd()
TRAVEL = HERE.parent / "qa-travel/play.py"
SCRIPTS = (
    HERE / "field.gd",
    HERE / "meta.gd",
    HERE / "collision.gd",
    HERE / "sight.gd",
    HERE.parents[1] / "canopy.gd",
    HERE / "suite.py",
    HERE / "fixtures.py",
)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def store(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2))


def load(path):
    return json.loads(path.read_text(encoding="utf-8"))


def snapshot(src, dst):
    travel = runpy.run_path(str(TRAVEL))
    travel["copy_project"](src, dst)
    return travel["fingerprint"](dst)


def controls(game, field, out, meta):
    """Keep the original walkable surfaces beneath replacement collision probes."""
    scenes, plan = cases(meta, "controls")
    folder = game / "pieces" / field
    files = {}
    supports = []
    for name, scene in scenes.items():
        if name != plan["cases"].get("trigger"):
            shell = out / ("base-" + name + ".scn")
            files[folder / shell.name] = shell.read_bytes()
            supports.append(name)
            original = f'[ext_resource type="PackedScene" path="res://pieces/{field}/{shell.name}" id="base"]'
            scene = scene.replace("[gd_scene format=3]", "[gd_scene format=3]\n" + original)
            scene += '\n[node name="Support" parent="." instance=ExtResource("base")]\n'
        files[folder / (name + ".tscn")] = scene
    files.update(fixtures(game, field, {"selected": supports}))
    return files, plan


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=PROJECT, help="Full runtime including art and collision scenes")
    parser.add_argument(
        "--out",
        type=Path,
        help="New directory outside the project. Defaults to a temporary directory.",
    )
    parser.add_argument("--godot", default="godot", help="Godot executable")
    parser.add_argument("--field", choices=list("abcdef"), required=True)
    parser.add_argument("--part", choices=("all", "swap", "space", "canopy"), default="all")
    parser.add_argument("--timeout", type=int, default=420)
    args = parser.parse_args()
    src = args.source.resolve()
    out = args.out.resolve() if args.out else None
    field = args.field
    stage = 1 if field in "abc" else 2
    if out and (src == out or src in out.parents):
        parser.error("Use a new folder outside the project")
    if not (src / "project.godot").is_file():
        parser.error("Missing project.godot, pass --source")
    for suffix in (".tscn", "_data.gd"):
        if not (src / "maps" / (field + suffix)).is_file():
            parser.error("Missing " + field + suffix)
    for folder in ("art", "pieces"):
        if not (src / folder / field).is_dir():
            parser.error(f"Missing {folder}/{field}. Use the full game project.")
    exe = shutil.which(args.godot)
    if not exe:
        parser.error("Godot executable missing")
    exe = str(Path(exe).resolve())
    if out is None:
        out = Path(tempfile.mkdtemp(prefix="saejae-art-")).resolve()
    else:
        out.mkdir(parents=True, exist_ok=False)
    print("Output", out, flush=True)
    game = out / "game"
    base = snapshot(src, game)
    with tempfile.TemporaryDirectory(prefix="import-", dir=out) as home:
        env = dict(os.environ, HOME=home, XDG_DATA_HOME=home + "/data",
                   XDG_CACHE_HOME=home + "/cache", XDG_CONFIG_HOME=home + "/config")
        log = out / "import.log"
        with log.open("wb") as stream:
            imported = subprocess.run([exe, "--headless", "--path", str(game), "--import"],
                                      cwd=game, env=env, stdout=stream, stderr=subprocess.STDOUT,
                                      timeout=max(1800, args.timeout))
        if imported.returncode or "ERROR:" in log.read_text(errors="replace"):
            raise SystemExit(f"Cannot import game copy, see {log}")
    # The shared canopy script must extend this suite's stage-aware sight.gd.
    for path in SCRIPTS:
        shutil.copyfile(path, out / path.name)
    report = dict(
        stage=stage,
        field=field,
        source=str(src),
        source_hashes=base,
        qa_hashes={path.name: digest(out / path.name) for path in SCRIPTS},
        args=sys.argv,
        utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),
        exe=exe,
        runs={},
        ok=False,
    )
    report["qa_hashes"]["qa-travel/play.py"] = digest(TRAVEL)
    summary = out / "summary.json"
    store(summary, report)

    def run(mode, plan=None, rejected=None, tag=None):
        tag = tag or mode
        output = out / (tag + ".json")
        script = {"meta": "meta.gd", "canopy": "canopy.gd"}.get(mode, "field.gd")
        command = [
            exe,
            "--headless",
            "--fixed-fps",
            "60",
            "--path",
            str(game),
            "--script",
            str(out / script),
            "--",
            "--stage=" + str(stage),
        ]
        log = out / (tag + ".log")
        print(field, mode, "starting", log, flush=True)
        start = time.monotonic()
        with tempfile.TemporaryDirectory(prefix="profile-", dir=out) as home:
            env = dict(
                os.environ,
                FIELD=field,
                STAGE=str(stage),
                QA_MAP=field,
                PASS_NAME=mode,
                REPORT=str(output),
                QA_OUT=str(out),
                INSPECTOR=str(out / "collision.gd"),
                GODOT_SILENCE_ROOT_WARNING="1",
            )
            if mode == "controls":
                env["TEST_IDS"] = ",".join(plan["cases"].values())
            if mode == "plain":
                env["SUPPORT"] = ",".join(
                    v for k, v in cases(control_meta, "controls")[1]["cases"].items() if k != "trigger"
                )
            for key in (
                "HOME",
                "USERPROFILE",
                "APPDATA",
                "LOCALAPPDATA",
                "XDG_CONFIG_HOME",
                "XDG_DATA_HOME",
                "XDG_CACHE_HOME",
                "XDG_RUNTIME_DIR",
                "XDG_STATE_HOME",
            ):
                folder = Path(home) / key
                folder.mkdir(mode=0o700)
                env[key] = str(folder)
            env.pop("DISPLAY", None)
            env.pop("WAYLAND_DISPLAY", None)
            with log.open("wb") as stream:
                try:
                    result = subprocess.run(
                        command,
                        env=env,
                        cwd=game,
                        stdout=stream,
                        stderr=subprocess.STDOUT,
                        timeout=args.timeout,
                    ).returncode
                except subprocess.TimeoutExpired:
                    result = 124
        text = log.read_text(errors="replace")
        entry = {
            "elapsed": round(time.monotonic() - start, 2),
            "rc": result,
            "args": command,
            "issues": [],
        }
        report["runs"][tag] = entry
        issues = entry["issues"]
        errors = [s for s in text.splitlines() if "ERROR:" in s]
        if rejected:
            issues.extend(rejection_errors(field, result, text, rejected))
            if output.exists():
                issues.append("invalid scenes produced a playable map")
            entry["rejected"] = [str(path.relative_to(game)) for path in rejected]
            entry["fixtures"] = plan
            entry["ok"] = not issues
            store(summary, report)
            print(field, tag, "ok" if not issues else "REVIEW", issues[:4], flush=True)
            return
        if result != 0:
            issues.append(f"exit {result}")
        marker = {"meta": "META_OK " + field, "canopy": "CANOPY " + field + " "}.get(
            mode, "HANDOFF " + mode + " " + field + " issues="
        )
        if marker not in text:
            issues.append("missing " + marker)
        if mode == "canopy":
            output = out / (field + "-canopy.json")
        data = load(output) if output.is_file() else {}
        if data.get("field") != field:
            issues.append("wrong or missing field")
        if mode == "canopy" and data:
            sight = load(out / (field + "-sight.json"))
            mismatched = [r["label"] for r in sight["records"] if not r["matched"]]
            entry.update(
                eye_rays=data["eye"],
                camera_rays=data["camera"],
                crown_groups=data["crown_groups"],
                missed_observer=[
                    r["label"]
                    for r in sight["records"]
                    if r["desired"] == "see" and not (r["observer"]["clear"] and r["in_frame"])
                ],
                targets=len(sight["records"]),
                mismatched=mismatched,
                negative_clearance=[r["id"] for r in data["solids"] if min(r["clearance_m"]) < 0],
            )
            if mismatched or data["hits"] or not data["eye"] or not sight["records"]:
                issues.append("sight contract violation or canopy obstruction")
        elif mode == "meta" and data:
            if not all(data.get(k) for k in ("arenas", "props", "walls", "beats")):
                issues.append("empty data group")
        elif data:
            if data.get("stage") != stage:
                issues.append("wrong active stage")
            issues.extend(data.get("issues", []))
            if mode == "space":
                camera = data["camera"]
                yards = data["cases"]
                cliffs = data["cliffs"]
                if (
                    not camera
                    or len(yards) != len(meta["arenas"])
                    or len(cliffs) != len(meta["walls"])
                ):
                    issues.append("incomplete space probes")
                entry.update(
                    frame_stats={
                        k: sum(r[k] for r in camera.values())
                        for k in ("frames", "blocked", "hidden", "crown", "off_screen", "near_clip")
                    },
                    arenas=len(yards),
                    ground_samples=sum(x["samples"] for x in yards.values()),
                    crossings=sum(len(x["radii"]) for x in yards.values()),
                    walls=len(cliffs),
                    approaches=sum(len(v) for v in cliffs.values()),
                    moved_approaches=[
                        k + "/" + str(i + 1)
                        for k, attempts in cliffs.items()
                        for i, r in enumerate(attempts)
                        if len(r["tries"]) > 1
                    ],
                )
            elif mode != "controls":
                if (
                    not data.get("cases")
                    or not data.get("sha256")
                    or not data.get("ticks")
                    or not data.get("events")
                ):
                    issues.append("empty state trace")
                entry.update(
                    sha256=data["sha256"],
                    trace_ticks=data["ticks"],
                    visual_count=len(data["selected"]),
                )
        issues.extend(errors)
        if mode == "controls":
            entry["fixtures"] = plan
            if data.get("collision"):
                issues.extend(verify_collision(field, plan, data.pop("collision")))
            else:
                issues.append("missing collision report")
        entry["ok"] = not issues
        store(summary, report)
        print(
            field, mode, "ok" if not issues else "REVIEW", entry["elapsed"], issues[:4], flush=True
        )
        return data

    meta = run("meta")
    if not report["runs"]["meta"]["ok"]:
        return 1
    if args.part in ("swap", "all"):
        # _made.shells only contains generated pieces. Existing authored collisions
        # stay in place, including every cave and the F gate.
        folder = game / "pieces" / field
        generated = [s for s in meta["solids"] if not (folder / (s["id"] + ".tscn")).exists()]
        control_meta = {**meta, "solids": generated}
        traces = {"plain": run("plain")}
        if not report["runs"]["plain"]["ok"]:
            return 1
        with overlay(fixtures(game, field, traces["plain"])):
            traces["swap"] = run("swap")
        files, plan = controls(game, field, out, control_meta)
        with overlay(files):
            run("controls", plan)
        invalid_art = malformed_visual(game, field, traces["plain"])
        with overlay(invalid_art):
            run("invalid", rejected=invalid_art, tag="invalid-art")

        # Each batch gets distinct ids. Continue in a fresh process for roles
        # that could not be allocated until a previous batch released its ids.
        remaining = None
        batch = 0
        while remaining is None or remaining:
            scenes, plan = cases(meta, "invalid", requested=remaining)
            if not scenes:
                break
            batch += 1
            invalid = {folder / (name + ".tscn"): scene for name, scene in scenes.items()}
            with overlay(invalid):
                run("invalid", plan, invalid, tag="invalid-pieces-" + str(batch))
            remaining = set(plan["untested"])
        report["untested_invalid"] = sorted(remaining or [])
        traces["restored"] = run("restored")
        report["differing_fields"] = {
            name: sorted(
                k for k in set(row) | set(traces["plain"]) if traces["plain"].get(k) != row.get(k)
            )
            for name, row in traces.items()
            if row != traces["plain"]
        }
        report["restored_sources"] = all(digest(game / k) == v for k, v in base.items())
        store(summary, report)
    if args.part in ("space", "all"):
        run("space")
    if args.part in ("canopy", "all"):
        run("canopy")
    report["ok"] = (
        all(e["ok"] for e in report["runs"].values())
        and not report.get("differing_fields")
        and report.get("restored_sources", True)
    )
    store(summary, report)
    print(
        "PASS" if report["ok"] else "REVIEW",
        summary,
        report.get("differing_fields", {}),
        flush=True,
    )
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
