#!/usr/bin/env python3
"""Saejae external geometry and replacement QA. Fresh headless processes with isolated user data."""

import argparse
import datetime
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

sys.dont_write_bytecode = True
from fixtures import cases, fixtures, malformed_visual, verify_collision  # noqa: E402

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[2] if len(HERE.parents) > 2 else Path.cwd()
ITEMS = ("project.godot", "main.tscn", "src", "maps", "fonts")
SCRIPTS = (
    "field.gd",
    "meta.gd",
    "collision.gd",
    "sight.gd",
    "canopy.gd",
    "suite.py",
    "fixtures.py",
)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def store(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2))


def load(path):
    return json.loads(path.read_text(encoding="utf-8"))


def snapshot(src, dst):
    dst.mkdir()
    for item in ITEMS:
        path = src / item
        if path.is_file():
            shutil.copyfile(path, dst / item)
        else:
            shutil.copytree(path, dst / item, ignore=shutil.ignore_patterns("*.uid", "*.import"))
    return {str(p.relative_to(dst)): digest(p) for p in sorted(dst.rglob("*")) if p.is_file()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=PROJECT, help="Integrated S1+S2 runtime")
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
    if any((src / k).is_dir() and any((src / k).rglob("*.tscn")) for k in ("pieces", "art")):
        parser.error("Baseline must be a graybox copy with no art or piece overrides")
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
    for name in SCRIPTS:
        shutil.copyfile(HERE / name, out / name)
    report = dict(
        stage=stage,
        field=field,
        source=str(src),
        source_hashes=base,
        qa_hashes={name: digest(out / name) for name in SCRIPTS},
        args=sys.argv,
        utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),
        exe=exe,
        runs={},
        ok=False,
    )
    summary = out / "summary.json"
    store(summary, report)

    def run(mode, plan=None, badart=None, tag=None):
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
            if mode == "plain":
                env["SUPPORT"] = ",".join(
                    v for k, v in cases(meta, "controls")[1]["cases"].items() if k != "trigger"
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
                if mode == "swap":
                    expected = "res://art/" + field + "/" + data["feature"] + ".tscn"
                    for label in ("카메라", "충돌"):
                        if not any(
                            label in s and expected in s
                            for s in text.splitlines()
                            if s.startswith("WARNING:")
                        ):
                            issues.append("missing isolation warning " + label)
        if mode in ("controls", "invalid") and data.get("collision"):
            entry["fixtures"] = plan
            if "link_open" in plan:
                entry["link_cycles"] = data["collision"].get("link_cycles")
            entry["bad_art"] = badart
            issues.extend(
                verify_collision(mode, field, plan, data.pop("collision"), errors, badart)
            )
        else:
            issues.extend(errors)
            if mode in ("controls", "invalid"):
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
        traces = {"plain": run("plain")}
        if not traces["plain"]:
            return 1
        fixtures(game, field, traces["plain"])
        try:
            traces["swap"] = run("swap")
        finally:
            (game / "art").rename(out / "swap-fixtures")
        for mode in ("controls", "invalid"):
            scenes, plan = cases(meta, mode)
            folder = game / "pieces" / field
            folder.mkdir(parents=True)
            for name, scene in scenes.items():
                if mode == "controls" and name != plan["cases"].get("trigger"):
                    shell = out / ("base-" + name + ".scn")
                    support = folder / shell.name
                    shell.rename(support)
                    original = f'[ext_resource type="PackedScene" path="res://pieces/{field}/{shell.name}" id="base"]'
                    scene = scene.replace("[gd_scene format=3]", "[gd_scene format=3]\n" + original)
                    scene += '\n[node name="Support" parent="." instance=ExtResource("base")]\n'
                (folder / (name + ".tscn")).write_text(scene)
            badart = malformed_visual(game, field, traces["plain"]) if mode == "invalid" else {}
            try:
                result = run(mode, plan, badart)
                if mode == "invalid":
                    traces[mode] = result
            finally:
                (game / "pieces").rename(out / (mode + "-pieces"))
                if (game / "art").is_dir():
                    (game / "art").rename(out / (mode + "-art"))
        # Small maps may have fewer walls than fixture types. Reuse real ids
        # only in separate processes. Stop if no remaining role exists here.
        skipped = plan["untested"]
        remaining = set(skipped)
        batch = 0
        while remaining:
            scenes, extra = cases(meta, "invalid", requested=remaining)
            if not scenes:
                break
            batch += 1
            tag = f"invalid-extra-{batch}"
            folder = game / "pieces" / field
            folder.mkdir(parents=True)
            for name, scene in scenes.items():
                (folder / (name + ".tscn")).write_text(scene)
            try:
                traces[tag] = run("invalid", extra, {}, tag)
            finally:
                (game / "pieces").rename(out / (tag + "-pieces"))
            remaining.difference_update(extra["cases"])
        runs = report["runs"]
        covered = {
            name
            for tag, r in runs.items()
            if tag.startswith("invalid") and r["ok"]
            for name in r.get("fixtures", {}).get("cases", {})
        }
        report["untested_invalid"] = sorted(set(skipped) - covered)
        traces["restored"] = run("restored")
        report["differing_fields"] = {
            name: sorted(
                k for k in set(row) | set(traces["plain"]) if traces["plain"].get(k) != row.get(k)
            )
            for name, row in traces.items()
            if row != traces["plain"]
        }
        report["restored_sources"] = not any(
            (game / k).exists() for k in ("pieces", "art")
        ) and all(digest(game / k) == v for k, v in base.items())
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
