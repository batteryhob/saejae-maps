"""Swap scene checks on map A. Requires Python 3.10+ and Godot 4.7.

Good scenes must be used as they are. With a missing or broken file the game must name it, exit with code 2
and never open the map. Nothing may stand in for it.

Run from the project root: python3 -B tests/collision/probe.py
Use --out NEW_DIRECTORY outside the source tree to retain a JSON report and logs.
No resources, scripts or profiles are written to the game tree.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import tempfile
from contextlib import contextmanager
from pathlib import Path

HERE = Path(__file__).resolve().parent
PREFIX = "COLLISION_PROBE "


def node(name, kind, parent=".", attrs=""):
    link = "" if parent is None else f' parent="{parent}"'
    return f'\n[node name="{name}" type="{kind}"{link}]\n{attrs}\n'


def shape(parent=".", disabled=False):
    attrs = 'shape = SubResource("box")'
    if disabled:
        attrs += "\ndisabled = true"
    return node("Shape", "CollisionShape3D", parent, attrs)


def body(x, layer, name="solid", *, kind="StaticBody3D", parent=".", attrs="", disabled=False):
    props = f"position = Vector3({x}, 10, 700)\ncollision_layer = {layer}\n{attrs}"
    path = name if parent == "." else f"{parent}/{name}"
    return node(name, kind, parent, props) + shape(path, disabled)


def scene(children="", root="Node3D", attrs="", uses=""):
    ext = f'\n[ext_resource {uses} id="part"]\n' if uses else ""
    header = f'[gd_scene format=3]\n{ext}\n[sub_resource type="BoxShape3D" id="box"]\n'
    return header + node("Probe", root, None, attrs) + children


# Coordinates outside map A keep synthetic unit boxes away from the player.
GOOD_WALL = body(705, 3, "grip") + body(710, 1, "slick")
CONTROLS = {
    "pieces/a/a_house.tscn": scene(body(700, 1)),
    "pieces/a/a_w4.tscn": scene(GOOD_WALL),
    "pieces/a/a_l1.tscn": scene(body(715, 1)),
    "pieces/a/a_pine2.tscn": scene(body(720, 1) + body(725, 0, "Crown")),
    "pieces/a/a_hint1.tscn": scene(shape(), "Area3D"),
    # Terrain with its own collision needs a picture made for it.
    **{f"art/a/{key}.tscn": scene() for key in ("a_house", "a_w4", "a_l1", "a_pine2")},
}
# None deletes the file. Every file in "pieces" and "art" must be refused by name.
PIECES = {
    "a_cave": None,
    "a_house": scene(body(700, 1) + body(740, 2, "ClimbOnly")),
    "a_w4": scene(GOOD_WALL + body(745, 2, "ClimbOnly")),
    "a_pine2": scene(body(720, 1) + body(725, 2, "Crown")),
    "a_rock1": scene(body(730, 3)),
    "a_rock2": scene(body(730, 1) + body(735, 1, "Off", disabled=True)),
    "a_rock3": scene(body(730, 1) + node("Hollow", "StaticBody3D")),
    "a_rock4": scene(body(730, 1), uses='type="Script" path="res://none.gd"', attrs='script = ExtResource("part")'),
    "a_w1": scene(body(750, 1)),
    "a_w2": scene(body(755, 3)),
    "a_w3": scene(body(760, 2)),
    "a_w5": scene(node("Island", "SubViewport", attrs="own_world_3d = true")
                  + body(765, 3, "grip", parent="Island") + body(770, 1, "slick", parent="Island")),
    "a_pine1": scene(body(775, 1) + body(780, 8, "Extra", kind="Area3D")),
    "a_hint1": scene(shape() + node("Other", "Area3D") + shape("Other"), "Area3D"),
    "a_hint2": scene(shape() + node("Extra", "StaticBody3D") + shape("Extra"), "Area3D"),
    "a_pine4": scene(body(785, 1, attrs="process_mode = 3")),
    "a_w6": scene(body(790, 3, "grip") + body(795, 1, "slick") + body(800, 1, "Actor", kind="CharacterBody3D")),
    "ground": scene(shape(), "StaticBody3D"),
}
ART = {
    "a_prayer": None,
    "a_plinth": scene(node("Stray", "Camera3D")),
    "a_stone1": scene(body(0, 1)),
    "a_l1": scene(node("Stray", "CSGBox3D", attrs="use_collision = true")),
    "a_fox1": scene(root="Node"),
    "a_cave": scene(uses='type="Script" path="res://bad.gd"', attrs='script = ExtResource("part")'),
    "ground": scene(node("Sign", "Sprite3D", attrs='texture = ExtResource("part")'),
                    uses='type="Texture2D" path="res://none.png"'),
}
BAD_SCRIPT = "extends Node3D\nfunc _ready() -> void:\n\tbroken here\n"
# tag -> (files, arguments, texts that must each be in one "map a" error)
BROKEN = {
    "pieces": ({f"pieces/a/{k}.tscn": v for k, v in PIECES.items()}, [], [f": res://pieces/a/{k}.tscn" for k in PIECES]),
    "art": ({f"art/a/{k}.tscn": v for k, v in ART.items()} | {"bad.gd": BAD_SCRIPT}, [],
            [f": res://art/a/{k}.tscn" for k in ART]),
    # A ground with no floor under the door, a neighbour without data and an unknown entry
    "place": ({"pieces/a/ground.tscn": scene(body(0, 1)), "maps/b_data.gd": None}, ["--entry=nowhere"],
              ["AB의 도착 자리에", "AB 너머 b 맵", "시작 지점 nowhere"]),
    # A missing drawing step must not make an otherwise valid map playable.
    "view": ({"src/view/blockout.gd": "extends RefCounted\nstatic func dress(_map: Node3D): pass\n"},
             [], ["화면 표시를 다 세우지 못했다"]),
}


def profile(folder):
    folder.mkdir(mode=0o700)
    env = os.environ.copy()
    for var in ("HOME", "USERPROFILE", "APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME",
                "XDG_CACHE_HOME", "XDG_CONFIG_HOME", "XDG_STATE_HOME", "XDG_RUNTIME_DIR"):
        (folder / var).mkdir(mode=0o700)
        env[var] = str(folder / var)
    return env


@contextmanager
def project_copy(project, exe):
    """Import the runtime once for all cases, with disposable editor and player data."""
    with tempfile.TemporaryDirectory(prefix="collision-") as tmp:
        work = Path(tmp)
        game = work / "project"
        game.mkdir()
        for name in ("project.godot", "main.tscn"):
            shutil.copyfile(project / name, game / name)
        for name in ("src", "maps", "fonts", "art", "pieces", "grotto", "gwan", "hongye",
                     "jeongja", "seokdeung", "seonghwang", "waymark"):
            shutil.copytree(project / name, game / name)
        p = subprocess.run([exe, "--headless", "--path", str(game), "--import"], cwd=work,
                           env=profile(work / "editor"), timeout=1200, text=True,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, encoding="utf-8")
        if p.returncode or "ERROR:" in p.stdout:
            raise RuntimeError(f"Godot import failed, exit {p.returncode}\n{p.stdout[-3000:]}")
        yield game


def run(game: Path, exe: str, files: dict, args: list, log: Path | None = None):
    """Test only the private project copy and restore its files before the next case."""
    kept = {name: (game / name).read_bytes() if (game / name).exists() else None for name in files}
    try:
        for name, text in files.items():
            dest = game / name
            if text is None:
                dest.unlink()
            else:
                dest.write_text(text, encoding="utf-8")
        with tempfile.TemporaryDirectory(dir=game.parent) as tmp:
            work = Path(tmp)
            shutil.copyfile(HERE / "probe.gd.in", work / "observer.gd")
            p = subprocess.run([exe, "--headless", "--fixed-fps", "60", "--path", str(game), "--script",
                                str(work / "observer.gd"), "--", *args], cwd=work, env=profile(work / "profile"),
                               timeout=1200, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, encoding="utf-8")
    finally:
        for name, data in kept.items():
            if data is None:
                (game / name).unlink(missing_ok=True)
            else:
                (game / name).write_bytes(data)
    if log:
        log.write_text(p.stdout, encoding="utf-8")
    rows = p.stdout.splitlines()
    seen = [json.loads(s[len(PREFIX):]) for s in rows if s.startswith(PREFIX)]
    return {"exit": p.returncode, "entries": [s for s in rows if s.startswith("COLLISION_ENTRY ")],
            "result": seen[0] if len(seen) == 1 else None,
            "errors": [s for s in rows if "ERROR:" in s or s.startswith("WARNING:")]}


def verify_controls(result):
    if result["exit"] or result["entries"] != ["COLLISION_ENTRY a"] or not result["result"]:
        return [f"map A did not open, exit {result['exit']}", *result["errors"][:5]]
    failures = list(result["errors"])
    data = result["result"]["scenes"]
    for key in ("a_house", "a_w4", "a_l1", "a_pine2", "a_hint1", "a_cave"):
        part = data.get(key, {})
        if part.get("path") != f"res://pieces/a/{key}.tscn" or not part.get("shapes") or not part.get("bodies"):
            failures.append(f"{key} is missing the selected scene, shapes, or bodies")
    if data.get("a_hint1", {}).get("bodies") != [["Area3D", 8, 0]]:
        failures.append("wrong trigger layer or extra collision on hint")
    targets = {700: ("a_house/solid", [1]), 705: ("a_w4/grip", [1, 2]), 710: ("a_w4/slick", [1]),
               715: ("a_l1/solid", [1]), 720: ("a_pine2/solid", [1])}
    for x in range(700, 861, 5):
        name, layers = targets.get(x, ("", []))
        for layer in (1, 2, 8):
            path = f"/root/A/Pieces/{name}" if layer in layers else ""
            actual = result["result"]["queries"][str(x)][str(layer)]
            if actual != [path, [path] if path else []]:
                failures.append(f"x={x} layer={layer} unexpected ray/point hit {actual}")
    return failures


def verify_broken(result, wanted):
    failures = []
    if result["exit"] != 2 or result["entries"] or result["result"]:
        failures.append(f"exit {result['exit']}, entries {result['entries']}. Expected exit 2 with the map shut")
    faults = [s for s in result["errors"] if s.startswith("ERROR: map a: ")]
    for text in wanted:
        hits = [s for s in faults if text in s]
        if len(hits) != 1:
            failures.append(f"{len(hits)} errors for {text!r}, expected 1")
    return failures


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--project", type=Path, default=Path.cwd())
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--out", type=Path)
    parser.add_argument("--only", nargs="+", choices=("controls", *BROKEN), default=("controls", *BROKEN))
    args = parser.parse_args()
    project = args.project.resolve()
    exe = shutil.which(args.godot)
    if not exe or not (project / "src" / "map_root.gd").is_file():
        parser.error("Godot and a project containing src/map_root.gd are required")
    out = args.out.resolve() if args.out else None
    if out:
        if out == project or project in out.parents:
            parser.error("--out must be outside the project")
        out.mkdir(parents=True, exist_ok=False)
    report = {"runs": {}}
    with project_copy(project, exe) as game:
        report["loader_sha256"] = hashlib.sha256((game / "src/map_root.gd").read_bytes()).hexdigest()
        for tag in args.only:
            files, extra, wanted = (CONTROLS, [], []) if tag == "controls" else BROKEN[tag]
            result = run(game, str(Path(exe).resolve()), files, extra, out and out / f"{tag}.log")
            result["failures"] = verify_controls(result) if tag == "controls" else verify_broken(result, wanted)
            report["runs"][tag] = result
            print(tag, len(files), "files,", len(result["failures"]), "failed checks", flush=True)
            for line in result["failures"]:
                print(" ", line)
    if out:
        (out / "report.json").write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
    return int(any(row["failures"] for row in report["runs"].values()))


if __name__ == "__main__":
    raise SystemExit(main())
