"""Reversible visual replacement and isolated combat yard checks. Godot 4.7.2."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import re
import runpy
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
RECORDER = """extends Node3D
var observed := ""
func on_state(state: String):
    observed = state
"""
SHELL = """[gd_scene format=3]

[ext_resource type="Script" path="res://art/record.gd" id="1"]

[sub_resource type="BoxMesh" id="Unit"]
size = Vector3(0.1, 0.1, 0.1)

[sub_resource type="BoxShape3D" id="StrayBox"]
size = Vector3(160, 10, 160)

[node name="Fixture" type="Node3D"]
script = ExtResource("1")

[node name="UnitMesh" type="MeshInstance3D" parent="."]
mesh = SubResource("Unit")
"""
STRAY = """
[node name="StrayCamera" type="Camera3D" parent="."]
current = true

[node name="StrayBody" type="StaticBody3D" parent="."]

[node name="Shape" type="CollisionShape3D" parent="StrayBody"]
position = Vector3(0, 4, 0)
shape = SubResource("StrayBox")
"""


def fixtures(game, field, plain):
    art = game / "art"
    (art / field).mkdir(parents=True, exist_ok=True)
    paths = {art / "record.gd": RECORDER}
    for name in plain["selected"]:
        if not re.fullmatch(r"[a-zA-Z0-9_]+", name):
            raise ValueError(f"Unexpected id {name!r}")
        scene = SHELL + (STRAY if name == plain["fire"] else "")
        paths[art / field / (name + ".tscn")] = scene
    for path, content in paths.items():
        with path.open("x", encoding="utf-8") as file:
            file.write(content)
    return paths


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run(game, out, field, mode):
    tag = field + "-" + mode
    log = out / (tag + ".log")
    report = out / (tag + ".json")
    with tempfile.TemporaryDirectory(dir=game.parent) as tmp:
        env = dict(os.environ, HOME=tmp, XDG_DATA_HOME=tmp + "/data", XDG_CACHE_HOME=tmp + "/cache",
                   XDG_CONFIG_HOME=tmp + "/config", FIELD=field, PASS_NAME=mode, REPORT=str(report))
        cmd = ["godot", "--headless", "--path", str(game), "--fixed-fps", "60",
               "--script", str(HERE / "field.gd")]
        with log.open("w") as stream:
            p = subprocess.run(cmd, env=env, stdout=stream, stderr=subprocess.STDOUT, timeout=900)
    messages = log.read_text(encoding="utf-8")
    if p.returncode or "ERROR:" in messages or "HANDOFF " not in messages or not report.is_file():
        raise RuntimeError(f"Godot failed, see {log}")
    row = json.loads(report.read_text(encoding="utf-8"))
    if row["field"] != field or not row["cases"] or row["issues"]:
        raise RuntimeError(f"Incomplete record {report}")
    if mode == "swap":
        warnings = [s for s in messages.splitlines() if s.startswith("WARNING:")]
        expected = "res://art/" + field + "/" + row["fire"] + ".tscn"
        for label in ("카메라", "충돌"):
            if not any(label in s and expected in s for s in warnings):
                raise RuntimeError(f"Missing {label} isolation warning, see {log}")
    print(tag, len(row["cases"]), "yards", row.get("sha256", "")[:12], flush=True)
    return row


def verify(game, out, field, part):
    record = {"map_sha256": sha(game / "maps" / (field + "_data.gd"))}
    if part in ("all", "swap"):
        plain = run(game, out, field, "plain")
        installed = fixtures(game, field, plain)
        swapped = run(game, out, field, "swap")
        for path in installed:
            path.unlink()
        restored = run(game, out, field, "restored")
        if not plain == swapped == restored:
            raise RuntimeError(f"State, collision or input trace mismatch on {field}. See {out}")
        record["visual_probe"] = plain
        record["trace_sha256"] = {m: r["sha256"] for m, r in zip(
            ("plain", "swap", "restored"), (plain, swapped, restored))}
    if part in ("all", "yards"):
        record["yards"] = run(game, out, field, "yards")["cases"]
    return record


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=Path.cwd())
    parser.add_argument("--out", type=Path, required=True, help="New folder outside the game")
    parser.add_argument("--fields", nargs="+", help="Defaults to detected map ids")
    parser.add_argument("--part", default="all", choices=("all", "swap", "yards"))
    args = parser.parse_args()
    source = args.source.resolve()
    out = args.out.resolve()
    if source == out or source in out.parents:
        parser.error("Choose an output path outside the game.")
    available = sorted(p.name[:-8] for p in (source / "maps").glob("*_data.gd")
                       if p.with_name(p.name[:-8] + ".tscn").is_file())
    fields = args.fields or available
    if not fields or set(fields) - set(available):
        parser.error(f"Choose one or more of {available}.")
    out.mkdir(parents=True)
    report = {"engine": subprocess.check_output(["godot", "--version"], text=True).strip(),
              "script_sha256": {name: sha(HERE / name) for name in ("probe.py", "field.gd")},
              "fields": {}}
    with tempfile.TemporaryDirectory(dir=out) as tmp:
        game = Path(tmp) / "game"
        travel = runpy.run_path(str(HERE.parent / "spring/qa-travel/play.py"))
        travel["copy_project"](source, game)
        # Hide only swap_path("art", id) scenes. Collision pieces use shared
        # assets too, including the rock meshes used to form cave banks.
        for key in available:
            for scene in (game / "art" / key).glob("*.tscn"):
                scene.unlink()
        files = {f.relative_to(game).as_posix(): sha(f) for f in sorted(game.rglob("*"))
                 if f.is_file() and f.suffix not in {".import", ".uid"}}
        report["source_sha256"] = files
        travel["import_copy"](game)
        for field in fields:
            report["fields"][field] = verify(game, out, field, args.part)
            for path, digest in files.items():
                if sha(game / path) != digest or sha(source / path) != digest:
                    raise RuntimeError("Source changed during run: " + path)
    (out / "handoff.json").write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n",
                                       encoding="utf-8")
    print("PASS", out / "handoff.json")


if __name__ == "__main__":
    main()
