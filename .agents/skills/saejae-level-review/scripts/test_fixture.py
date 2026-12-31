"""Exercise the CLI in disposable stage 2, 4 and 5 inventories, without shipping map assets."""
import copy
import json
from pathlib import Path
import subprocess
import sys
import tempfile
from experience import BASE, KNOWN
from stage import RULES, new

TOOL = Path(__file__).with_name("stage.py").resolve()
FROZEN = json.loads(BASE.read_text(encoding="utf-8"))["fields"]


def run(root, *args, failure=None):
    cmd = [sys.executable, "-B", str(TOOL), *args]
    p = subprocess.run(cmd, text=True, capture_output=True, cwd=root, timeout=100)
    if failure is None:
        if p.returncode:
            raise RuntimeError(p.stderr)
    elif not p.returncode or failure not in p.stderr:
        raise RuntimeError(f"Expected {failure!r}, got {p.returncode} {p.stderr}")
    return p.stdout


def inventory(stage):
    ids, rule = KNOWN[stage], RULES[stage]
    data = []
    for i, n in enumerate(ids):
        stones = [n+"_stone1"] + ([n+"_stone2"] if i == 0 else [])
        props = [dict(id=s, kind="stone") for s in stones]
        for kind in ("prayer", "plinth"):
            props.append(dict(id=n+"_"+kind, kind=kind))
        goals = stones[:]
        if i:
            props.append(dict(id=n+"_smith", kind="npc", role=("", "artisan", "midboss")[i]))
            goals.append(n+"_smith")
        props.append(dict(id=n+"_fox", kind="fox", reveals=goals))
        if rule["scenery"]:
            props.append(dict(id=n+"_scenery", kind=rule["scenery"], arena=n+"_a1"))
        props.extend(dict(id=n+"_site"+i, kind="dummy", arena=n+"_a1") for i in ("1", "2"))
        props += [dict(id=k, kind="loot", item=item) for k, item in rule["quest"].items() if k.startswith(n+"_")]
        data.append(dict(map=n, title=n, props=props, walls=[1], arenas=[dict(id=n+"_a1")], routes=[1], beats=[1]))
    data[2]["props"].append(dict(id="BOSS", kind="gate", requires=rule["requires"]))
    for i in range(2):
        door = (ids[i]+ids[i+1]).upper()
        data[i]["props"].append(dict(id=door, kind="portal", to=ids[i+1]))
        data[i+1]["props"].append(dict(id=door, kind="portal", to=ids[i]))
    return data


def write(root, fields):
    for data in fields:
        (root/"maps"/(data["map"]+"_data.gd")).write_text("extends RefCounted\nconst DATA = "+json.dumps(data)+"\n")


def broken_quests(stage):
    """Wrong gimmick, gate and quest read back through Godot. test_stage.py holds the full matrix."""
    def edit(match, **change):
        fields = inventory(stage)
        next(p for field in fields for p in field["props"] if match(p)).update(change)
        return fields

    yield "enemy sites", edit(lambda p: p["id"].endswith("_site2"), arena="zzz")
    yield "scenery coverage", edit(lambda p: p["id"].endswith("_scenery"), arena="zzz")
    yield "scenery kind", edit(lambda p: p["id"].endswith("_scenery"), kind=RULES[stage-1]["scenery"])
    yield "gate conditions", edit(lambda p: p["id"] == "BOSS", requires=["other"])
    for key in RULES[stage]["quest"]:
        yield "Required quest", edit(lambda p: p["id"] == key, item="gotgam")


def main(root, stage):
    ids, before = KNOWN[stage], KNOWN[stage-1]
    second_id, last = ids[1], ids[2]
    (root/"maps").mkdir()
    (root/"src").mkdir()
    (root/"src/map_root.gd").write_text("extends Node3D\n@export var data_script: Script\n")
    (root/"project.godot").write_text('config_version=5\n[application]\nconfig/name="Fixture"\n')
    (root/"main.tscn").write_text('[gd_scene format=3]\n[node name="Fixture" type="Node"]\n')
    spec = new(stage, ids)
    (root/"gate.json").write_text(json.dumps(spec))
    for variant, expected in [("valid", None), ("wrong_kind", "Unexpected role"),
                              ("extra", "NPC mismatch"), ("owner", "ownership mismatch"),
                              ("fox", "ownership mismatch")]:
        fields = inventory(stage)
        second = fields[1]["props"]
        if variant == "wrong_kind":
            second[3]["kind"] = "loot"
        elif variant == "extra":
            second.append(dict(id=second_id+"_other", kind="npc", role="artisan"))
        elif variant == "owner":
            second[3]["id"] = second[4]["reveals"][1] = last+"_other"
        elif variant == "fox":
            second[4]["id"] = ids[0]+"_fox"
        write(root, fields)
        run(root, "scan", "gate.json", failure=expected)
    for expected, fields in broken_quests(stage):
        write(root, fields)
        run(root, "scan", "gate.json", failure=expected)
    write(root, inventory(stage))
    spec["reviewer"] = "fixture"
    for i, gates in enumerate([m["gates"] for m in spec["fields"]] + [spec["common"]]):
        for name, row in gates.items():
            row.update(observation=f"synthetic test only {i} {name}", verdict="pass", evidence=["proof.txt"])
    (root/"proof.txt").write_text("synthetic 1")
    unbound = "maps/"+ids[0]+".tscn"
    for failure in (unbound, "root mismatch", "data mismatch", "No QA scripts"):
        spec["runtime"] = run(root, "scan", "gate.json").splitlines()[0].split()[1]
        (root/"gate.json").write_text(json.dumps(spec))
        run(root, "seal", "gate.json", failure=failure)
        if failure == "No QA scripts":
            (root/"tests").mkdir()
            (root/"tests/.gdignore").touch()
            (root/"tests/test.py").write_text("# Synthetic inventory test\n")
        else:
            for n in ids:
                target = ids[0] if failure == "root mismatch" else n
                binding = '' if failure == unbound else 'script = ExtResource("root")\n'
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
    run(root, "seal", "gate.json", failure="One file")
    (root/"proof2.txt").write_text("secondary test result")
    one["evidence"] = ["proof2.txt"]
    (root/"gate.json").write_text(json.dumps(spec))
    run(root, "status", "gate.json", failure="")
    run(root, "seal", "gate.json", failure="Unmeasured")
    spec.update(playtest="measured", survey="survey.json", scale_record="scale.json",
                playtest_record="players.json")
    data = {n: dict(walkable_m2=100000, off_main_m2=50000, off_main_gt6_m2=40000, core3_m2=60000,
                    floors_m=10000, off_main_floors_m=5000, off_main_core6_m2=9000,
                    arenas=10, routes={"side":50},
                    core6_m2=20000, walls=10, ways=30, stage=stage-1 if n in before else stage) for n in before+ids}
    data[second_id]["walkable_m2"] = 90000
    scale, players = {}, {}
    for previous, n in zip(before, ids):
        scale[n] = dict(verdict="pass", previous=previous, choice="branch", combat="space",
                        budget="paced", comparison="test", direct_m=10, direct_s=2, side_m=3, side_s=1,
                        route_evidence=n+"-route.json", baseline_losses=[], losses=["walkable_m2"] if n==second_id else [],
                        resolution="retested", reason="fixture", retest_evidence=n+"-retest.json")
        scale[n]["return"] = "loop"
        players[n] = dict(kind="human-first-play", unaided=True, completed=True,
                          first_s=10, explore_s=5, choice=n+" option", fatigue="no strain during fixture", landmark="cliff",
                          value="test", notes=n+"-notes.json", verdict="pass")
        players[n]["return"] = "loop"
        def emit(suffix, kind, **values):
            (root/(n+"-"+suffix+".json")).write_text(json.dumps(dict(
                stage=stage, runtime=spec["runtime"], id=n, kind=kind, **values)))
        emit("notes", "observer-log", first_s=10, explore_s=5, observed="synthetic", reported="example")
        emit("route", "input-replay", direct_m=10, direct_s=2, side_m=3, side_s=1,
             direct_plan="direct", side_plan="detour", optional_skipped=True, rejoined=True)
        emit("retest", "comparison", losses=scale[n]["losses"], verdict="pass",
             control="before", candidate="after", result="example")
    def record(filename, fields):
        (root/filename).write_text(json.dumps(dict(stage=stage, runtime=spec["runtime"], fields=fields)))
    record("survey.json", data)
    record("scale.json", scale)
    record("players.json", players)
    def reject(expected):
        (root/"gate.json").write_text(json.dumps(spec))
        run(root, "seal", "gate.json", failure=expected)
        assert not (root/"gate.lock.json").exists()
    spec["unverified"] = ["first exposure"]
    reject("Unresolved")
    spec["unverified"] = []
    d, e, f = ids
    rejections = [
        ("scale.json",scale,e,"route_evidence","scale.json","Repeated evidence"),
        ("scale.json",scale,e,"retest_evidence",d+"-retest.json","wrong comparison"),
        ("scale.json",scale,e,"direct_s",5,"route evidence inconsistent"),
        ("players.json",players,f,"first_s",3,"inconsistent session"),
        ("scale.json",scale,e,"losses",[],"missing comparison"),
        ("scale.json",scale,e,"resolution","hold","unresolved contraction"),
        ("scale.json",scale,f,"previous",before[1],"invalid predecessor"),
        ("scale.json",scale,f,"side_s",0,"route measurement"),
        ("players.json",players,f,"kind","bot","missing first play"),
        ("players.json",players,d,"unaided",False,"missing first play"),
        ("players.json",players,e,"first_s",float("nan"),"incomplete human"),
        ("players.json",players,f,"notes",d+"-notes.json","Repeated evidence"),
    ]
    if d in FROZEN:  # only stages 1 and 2 have a frozen earlier build to compare with
        rejections.append(("scale.json",scale,d,"baseline_losses",["ways"],"previous version comparison"))
    for filename, rows, key, attr, val, expected in rejections:
        bad=copy.deepcopy(rows)
        bad[key][attr]=val
        record(filename,bad)
        reject(expected)
        record(filename,rows)
    record("players.json",{d:players[d]})
    reject("coverage")
    record("players.json",players)
    (root/"survey.json").write_text(json.dumps(dict(runtime=spec["runtime"],partial=ids,fields=data)))
    reject("interim measurement")
    record("survey.json",{n: row for n, row in data.items() if n != before[0]})
    reject("Survey stage coverage")
    (root/"survey.json").write_text(json.dumps(dict(runtime="other build",fields=data)))
    reject("wrong build")
    record("survey.json",data)
    (root/"gate.json").write_text(json.dumps(spec))
    run(root, "seal", "gate.json")
    run(root, "verify", "gate.json")
    run(root, "status", "gate.json")
    (root/"proof.txt").write_text("synthetic 2")
    run(root, "verify", "gate.json", failure="Changed since review")
    print(f"Stage {stage} inventory, gimmick, quest, build, evidence, loss comparisons and first-play guard tests OK.")


if __name__ == "__main__":
    for number in (2, 4, 5):
        with tempfile.TemporaryDirectory() as name:
            main(Path(name), number)
