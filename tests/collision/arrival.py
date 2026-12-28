"""Check both sides of two portals with a valid ground copy and a floorless replacement."""
from pathlib import Path
import json
import os
import shutil
import subprocess
import sys
import tempfile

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
    with tempfile.TemporaryDirectory(prefix="arrival-") as tmp:
        root = Path(tmp)
        for part in ("src", "maps", "fonts"):
            shutil.copytree(game / part, root / part)
        for name in ("main.tscn", "project.godot"):
            shutil.copyfile(game / name, root / name)
        expected = {}
        for kind in ("none", "copy", "box"):
            profile = root / ".profiles" / kind
            profile.mkdir(parents=True)
            result = profile / "result.json"
            if kind != "none":
                for field in (start, dest):
                    folder = root / "pieces" / field
                    folder.mkdir(parents=True, exist_ok=True)
                    if kind == "copy":
                        shutil.copyfile(root / (field + ".scn"), folder / "base.scn")
                    (folder / "ground.tscn").write_text(COPY % field if kind == "copy" else BOX)
            env = dict(os.environ, FROM=start, TO=dest, DOOR=door, STONE=stone, SPOT=spot, REPORT=str(result),
                       KEEP=str(root) if kind == "none" else "")
            for key in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_RUNTIME_DIR"):
                env[key] = str(profile)
            run = subprocess.run(["godot", "--headless", "--fixed-fps", "60", "--path", str(root),
                                  "--script", str(PROBE)], cwd=tmp, env=env, text=True, timeout=600,
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=True)
            data = json.loads(result.read_text())
            errors = [s for s in run.stdout.splitlines() if "ERROR:" in s]
            if len(errors) != (3 if kind == "box" else 0) or any("도착 자리에 바닥이 없다" not in s for s in errors):
                raise ValueError((door, kind, errors[:5]))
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
    check(source, "AB", "Vector3(145.5, 93.8, -437.45)")
    check(source, "DE", "Vector3(-27, 178.5, -193)")
