"""Headless collision-loader regression. Requires Python 3.10+ and Godot 4.7.

Run from the project root: python3 -B path/to/probe.py
Use --out NEW_DIRECTORY outside the source tree to retain a JSON report and logs.
No resources, scripts or profiles are written to the game tree.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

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


def scene(children, root="Node3D"):
    header = '[gd_scene format=3]\n\n[sub_resource type="BoxShape3D" id="box"]\n'
    return header + node("Probe", root, None) + children


def fixtures():
    # Coordinates outside map A keep synthetic unit boxes away from the player.
    good_wall = body(705, 3, "grip") + body(710, 1, "slick")
    controls = {
        "a_house": scene(body(700, 1)),
        "a_w4": scene(good_wall),
        "a_l1": scene(body(715, 1)),
        "a_pine2": scene(body(720, 1) + body(725, 0, "Crown")),
        "a_hint1": scene(shape(), "Area3D"),
        "a_cave": scene(body(730, 1) + body(735, 1, "Unused", disabled=True)),
    }
    bad = {
        "a_house": scene(body(700, 1) + body(740, 2, "ClimbOnly")),
        "a_w4": scene(good_wall + body(745, 2, "ClimbOnly")),
        "a_pine2": scene(body(720, 1) + body(725, 2, "Crown")),
        "a_cave": scene(body(730, 3)),
        "a_w1": scene(body(750, 1)),
        "a_w2": scene(body(755, 3)),
        "a_w3": scene(body(760, 2)),
        "a_w5": scene(node("Island", "SubViewport", attrs="own_world_3d = true")
                      + body(765, 3, "grip", parent="Island")
                      + body(770, 1, "slick", parent="Island")),
        "a_l1": scene(body(715, 1, attrs="disable_mode = 2")),
        "a_pine1": scene(body(775, 1) + body(780, 8, "Extra", kind="Area3D")),
        "a_hint1": scene(shape() + node("Other", "Area3D") + shape("Other"), "Area3D"),
        "a_hint2": scene(shape() + node("Extra", "StaticBody3D") + shape("Extra"), "Area3D"),
        "a_pine4": scene(body(785, 1, attrs="process_mode = 3")),
        "a_w6": scene(body(790, 3, "grip") + body(795, 1, "slick")
                      + body(800, 1, "Actor", kind="CharacterBody3D")),
        "ground": scene(shape(), "StaticBody3D"),
    }
    return {"controls": controls, "invalid": bad}


def run(project: Path, exe: str, tag: str, scenes: dict, out: Path | None):
    with tempfile.TemporaryDirectory(prefix="collision-") as tmp:
        work = Path(tmp)
        copy = work / "project"
        copy.mkdir()
        for name in ("project.godot", "main.tscn"):
            shutil.copyfile(project / name, copy / name)
        for name in ("src", "maps", "fonts"):
            shutil.copytree(project / name, copy / name)
        tests = copy / "pieces" / "a"
        tests.mkdir(parents=True)
        for key, text in scenes.items():
            (tests / f"{key}.tscn").write_text(text, encoding="utf-8")
        observer = work / "observer.gd"
        shutil.copyfile(HERE / "probe.gd.in", observer)
        env = os.environ.copy()
        for var in ("HOME", "USERPROFILE", "APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME",
                    "XDG_CACHE_HOME", "XDG_CONFIG_HOME", "XDG_STATE_HOME", "XDG_RUNTIME_DIR"):
            folder = work / var
            folder.mkdir(mode=0o700)
            env[var] = str(folder)
        args = [exe, "--headless", "--fixed-fps", "60", "--path", str(copy), "--script", str(observer)]
        p = subprocess.run(args, cwd=work, env=env, timeout=240, text=True,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, encoding="utf-8")
        if out:
            (out / f"{tag}.log").write_text(p.stdout, encoding="utf-8")
        rows = p.stdout.splitlines()
        evidence = [json.loads(s[len(PREFIX):]) for s in rows if s.startswith(PREFIX)]
        if p.returncode or len(evidence) != 1:
            raise RuntimeError(f"{tag} failed to load (exit {p.returncode})\n{p.stdout[-3000:]}")
        result = evidence[0]
        result["messages"] = [s for s in rows if "ERROR:" in s or "WARNING:" in s]
        return result


def verify(tag, cases, observed):
    failures = []
    accepted = tag == "controls"
    data, logs = observed["scenes"], observed["messages"]
    if set(data) != set(cases):
        failures.append("wrong set of pieces")
    for key in cases:
        part = data[key]
        src = f"res://pieces/a/{key}.tscn"
        expected = src if accepted else ""
        if part["path"] != expected:
            failures.append(f"{key} expected {expected or 'fallback'}, got {part['path'] or 'fallback'}")
        messages = [s for s in logs if s.startswith(f"ERROR: map a: {key} ") and src in s]
        if len(messages) != (0 if accepted else 1):
            failures.append(f"{key} missing or unexpected rejection message")
        if not part["shapes"] or not part["bodies"]:
            failures.append(f"{key} missing usable shapes or collision bodies")
    if any("ERROR:" in s and not s.startswith("ERROR: map a: ") for s in logs):
        failures.append("unrelated engine or script error")
    bridge = data["a_l1"]
    if bridge["visible"] or bridge["mode"] != 4 or any(b[2] != 0 for b in bridge["bodies"]):
        failures.append("closed bridge is active, visible, or not using Remove")
    if data["a_hint1"]["bodies"] != [["Area3D", 8, 0]]:
        failures.append("wrong trigger layer or extra collision on hint")
    targets = {
        700: ("a_house/solid", [1]), 705: ("a_w4/grip", [1, 2]),
        710: ("a_w4/slick", [1]), 720: ("a_pine2/solid", [1]), 730: ("a_cave/solid", [1])
    } if accepted else {}
    for x in range(700, 861, 5):
        name, layers = targets.get(x, ("", []))
        for layer in (1, 2, 8):
            path = f"/root/A/Pieces/{name}" if layer in layers else ""
            actual = observed["queries"][str(x)][str(layer)]
            if actual != [path, [path] if path else []]:
                failures.append(f"x={x} layer={layer} unexpected ray/point hit {actual}")
    return failures


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path.cwd())
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--out", type=Path)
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
    loader = project / "src" / "map_root.gd"
    report = {"loader_sha256": hashlib.sha256(loader.read_bytes()).hexdigest(), "runs": {}}
    print("map_root.gd", report["loader_sha256"], flush=True)
    failed = False
    for tag, cases in fixtures().items():
        result = run(project, str(Path(exe).resolve()), tag, cases, out)
        issues = verify(tag, cases, result)
        result["failures"] = issues
        report["runs"][tag] = result
        print(tag, len(cases), "fixtures,", len(issues), "failed checks", flush=True)
        for line in issues:
            print(" ", line)
        failed |= bool(issues)
    if hashlib.sha256(loader.read_bytes()).hexdigest() != report["loader_sha256"]:
        raise RuntimeError("Loader changed during the test")
    if out:
        (out / "report.json").write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
