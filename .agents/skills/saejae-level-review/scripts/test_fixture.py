"""Exercise the CLI in a disposable second-stage inventory, without shipping map assets."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
from stage import new

TOOL = Path(__file__).with_name("stage.py").resolve()
IDS = ["spring", "spring2", "spring3"]


def run(root, *args, failure=None):
    cmd = [sys.executable, "-B", str(TOOL), *args]
    p = subprocess.run(cmd, text=True, capture_output=True, cwd=root, timeout=100)
    if failure is None:
        if p.returncode:
            raise RuntimeError(p.stderr)
    elif not p.returncode or failure not in p.stderr:
        raise RuntimeError(f"Expected {failure!r}, got {p.returncode} {p.stderr}")
    return p.stdout


def inventory():
    data = []
    for i, n in enumerate(IDS):
        stones = [n+"_stone1"] + ([n+"_stone2"] if i == 0 else [])
        props = [dict(id=s, kind="stone") for s in stones]
        for kind in ("prayer", "plinth"):
            props.append(dict(id=n+"_"+kind, kind=kind))
        goals = stones[:]
        if i:
            props.append(dict(id=n+"_smith", kind="npc", role=("", "artisan", "midboss")[i]))
            goals.append(n+"_smith")
        props.append(dict(id=n+"_fox", kind="fox", reveals=goals))
        data.append(dict(map=n, title=n, props=props, walls=[1], arenas=[1], routes=[1], beats=[1]))
    for i, door in enumerate(("DE", "EF")):
        data[i]["props"].append(dict(id=door, kind="portal", to=IDS[i+1]))
        data[i+1]["props"].append(dict(id=door, kind="portal", to=IDS[i]))
    return data


def write(root, fields):
    for n, data in zip(IDS, fields):
        (root/"maps"/(n+"_data.gd")).write_text("extends RefCounted\nconst DATA = "+json.dumps(data)+"\n")


def main(root):
    (root/"maps").mkdir()
    (root/"src").mkdir()
    (root/"src/map_root.gd").write_text("extends Node3D\n@export var data_script: Script\n")
    (root/"project.godot").write_text('config_version=5\n[application]\nconfig/name="Fixture"\n')
    (root/"main.tscn").write_text('[gd_scene format=3]\n[node name="Fixture" type="Node"]\n')
    spec = new(2, IDS)
    (root/"gate.json").write_text(json.dumps(spec))
    for variant, expected in [("valid", None), ("wrong_kind", "Unexpected role"),
                              ("extra", "NPC mismatch"), ("owner", "ownership mismatch"),
                              ("fox", "ownership mismatch")]:
        fields = inventory()
        second = fields[1]["props"]
        if variant == "wrong_kind":
            second[3]["kind"] = "loot"
        elif variant == "extra":
            second.append(dict(id="spring2_other", kind="npc", role="artisan"))
        elif variant == "owner":
            second[3]["id"] = second[4]["reveals"][1] = "spring3_other"
        elif variant == "fox":
            second[4]["id"] = "spring_fox"
        write(root, fields)
        run(root, "scan", "gate.json", failure=expected)
    write(root, inventory())
    spec["reviewer"] = "fixture"
    for gates in [m["gates"] for m in spec["fields"]] + [spec["common"]]:
        for row in gates.values():
            row.update(observation="synthetic test only", verdict="pass", evidence=["proof.txt"])
    (root/"proof.txt").write_text("synthetic 1")
    for failure in ("maps/spring.tscn", "root mismatch", "data mismatch", "No QA scripts"):
        spec["runtime"] = run(root, "scan", "gate.json").splitlines()[0].split()[1]
        (root/"gate.json").write_text(json.dumps(spec))
        run(root, "seal", "gate.json", failure=failure)
        if failure == "No QA scripts":
            (root/"tests").mkdir()
            (root/"tests/.gdignore").touch()
            (root/"tests/test.py").write_text("# Synthetic inventory test\n")
        else:
            for n in IDS:
                target = IDS[0] if failure == "root mismatch" else n
                binding = '' if failure == "maps/spring.tscn" else 'script = ExtResource("root")\n'
                (root/"maps"/(n+".tscn")).write_text(
                    '[gd_scene format=3]\n[ext_resource type="Script" path="res://src/map_root.gd" id="root"]\n'
                    '[ext_resource type="Script" path="res://maps/'
                    +target+'_data.gd" id="data"]\n[node name="Map" type="Node3D"]\n'
                    +binding+'data_script = ExtResource("data")\n')
    one = spec["common"]["return"]
    for bogus in ("./project.godot", "maps/../src/map_root.gd", "tests/test.py", "./gate.json"):
        one["evidence"] = [bogus]
        (root/"gate.json").write_text(json.dumps(spec))
        run(root, "seal", "gate.json", failure="needs separate results")
    one["evidence"] = ["proof.txt"]
    (root/"gate.json").write_text(json.dumps(spec))
    run(root, "seal", "gate.json")
    run(root, "verify", "gate.json")
    (root/"proof.txt").write_text("synthetic 2")
    run(root, "verify", "gate.json", failure="Changed since review")
    print("Inventory, scene bindings, missing tests and altered evidence verified in a temporary project.")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as name:
        main(Path(name))
