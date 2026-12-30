"""Check both sides of two portals with a valid ground copy and a floorless replacement."""
from pathlib import Path
import json
import os
import shutil
import subprocess
import sys

from probe import profile, project_copy

PROBE = Path(__file__).with_suffix(".gd")
BOX = """[gd_scene format=3]
[sub_resource type="BoxShape3D" id="box"]
[node name="Ground" type="Node3D"]
[node name="solid" type="StaticBody3D" parent="."]
[node name="shape" type="CollisionShape3D" parent="solid"]
shape = SubResource("box")
"""
COPY = """[gd_scene format=3]
[ext_resource type="PackedScene" path="res://pieces/%s/base.scn" id="1"]
[node name="Ground" type="Node3D"]
[node name="Base" parent="." instance=ExtResource("1")]
"""


def check(game, door, spot):
    start, dest = door.lower()
    stone = start + "_stone1"
    expected = {}
    for kind in ("none", "copy", "box"):
        record_dir = game.parent / f"{door}-{kind}"
        result = record_dir / "result.json"
        if kind != "none":
            for field in (start, dest):
                folder = game / "pieces" / field
                folder.mkdir(parents=True, exist_ok=True)
                if kind == "copy":
                    shutil.copyfile(game / (field + ".scn"), folder / "base.scn")
                    (folder / "ground.tscn").write_text(COPY % field)
                elif field == dest:
                    (folder / "ground.tscn").write_text(BOX)
        env = dict(profile(record_dir), FROM=start, TO=dest, DOOR=door, STONE=stone, SPOT=spot,
                   REPORT=str(result), KEEP=str(game) if kind == "none" else "")
        run = subprocess.run(["godot", "--headless", "--fixed-fps", "60", "--path", str(game),
                              "--script", str(PROBE)], cwd=game.parent, env=env, text=True, timeout=1800,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        errors = [s for s in run.stdout.splitlines() if "ERROR:" in s]
        if kind == "box":
            fault = f"ERROR: map {dest}: {door}의 도착 자리에 설 길바닥이 없다"
            if (run.returncode != 2 or result.exists() or f"[map {dest}]" in run.stdout
                    or not any(s.startswith(fault) for s in errors)):
                raise ValueError((door, kind, run.returncode, errors[:5]))
            print(door, "refused broken destination", flush=True)
            continue
        if run.returncode or errors or not result.exists():
            raise ValueError((door, kind, run.returncode, errors[:5], run.stdout[-500:]))
        data = json.loads(result.read_text())
        trips = [row[1:] for row in data["travels"]]
        if data["quiet_travels"] != 1 or trips != [[start, dest, door], [dest, start, door]]:
            raise ValueError((door, kind, trips))
        for leg, field in (("there", dest), ("back", start)):
            state = data[leg]
            path = f"res://pieces/{field}/ground.tscn" if kind == "copy" else ""
            record = state["journey"]["stones"][stone]
            if (state["map"] != field or not state["on_floor"] or state["ground"] != path
                    or record["at"] != "ground" or record["map"] != dest):
                raise ValueError((door, kind, leg, state))
            hashes = (state["ground_sha256"], state["state_sha256"])
            if kind == "none":
                expected[leg] = hashes
            elif expected[leg] != hashes:
                raise ValueError((door, kind, leg, hashes))
        print(door, kind, "ok", flush=True)


if __name__ == "__main__":
    source = Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
    with project_copy(source, "godot") as copy:
        check(copy, "AB", "Vector3(145.5, 93.8, -437.45)")
        check(copy, "DE", "Vector3(-27, 178.5, -193)")
