#!/usr/bin/env python3
"""그림 교체가 모든 맵에서 같은 규칙으로 들어가고 판정과 카메라를 바꾸지 않는지 본다.

프로젝트를 새 폴더에 복사해 거기에만 대역을 넣는다. 맵마다 헤드리스 Godot를 한 번 띄워 아래 상태를 차례로 연다.
  plain     대역 없음
  parts     지면을 뺀 모든 조각과 player, Sky, Water의 그림
  full      parts에 물까지 그린 ground 그림을 더한 것
  solid     충돌을 교체한 지면과 Water 그림
  flip      Water 그림만. 물 계획 파일은 있으면 빼고 없으면 넣는다
  restored  대역을 모두 뺀 뒤
"""

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
SPRING = HERE.parent / "spring/qa-art"
sys.path.insert(0, str(SPRING))
from fixtures import RECORDER, SHELL, STRAY, node  # noqa: E402
from suite import digest, snapshot, store  # noqa: E402

STATES = ("plain", "parts", "full", "solid", "flip", "restored")
FEATURES = {"abc": "fire", "def": "kickrock", "ghi": "splash", "jkl": "leaf", "mno": "snow"}
BODIES = ("AnimatableBody3D", "CharacterBody3D", "RigidBody3D", "Area3D", "CSGBox3D", "GridMap", "SoftBody3D")
SAME = ("pieces", "census", "touched", "touch", "snapshot", "kick", "wall", "stone", "events", "ticks", "trace")
EMBEDDED = node("Water", "Node3D", attrs="metadata/embedded = true")
SUPPORT = """[gd_scene format=3]

[ext_resource type="PackedScene" path="res://pieces/{0}/support.scn" id="1"]

[node name="Ground" type="Node3D"]

[node name="Support" parent="." instance=ExtResource("1")]
"""


def stand_in(turn):
    """카메라와 StaticBody3D에, 충돌을 만드는 다른 노드 한 종류를 돌아가며 더한 그림."""
    kind = BODIES[turn % len(BODIES)]
    if kind == "CSGBox3D":
        return SHELL + STRAY + node(kind, kind, attrs="use_collision = true\nsize = Vector3(160, 10, 160)")
    if kind == "SoftBody3D":  # 메시가 없으면 물리 공간에 들어가지 못한다
        return SHELL + STRAY + node(kind, kind, attrs='mesh = SubResource("Unit")')
    if kind == "GridMap":
        return SHELL + STRAY + node(kind, kind)
    return SHELL + STRAY + node(kind, kind) + node("Shape", "CollisionShape3D", kind, 'shape = SubResource("StrayBox")')


def lay_out(game, field):
    mounts = game / "mounts"
    text = (game / f"maps/{field}_data.gd").read_text(encoding="utf-8")
    ids = sorted(set(re.findall(r'"id": "(\w+)"', text)))  # 조각이 아닌 id의 파일은 불리지 않는다
    for state in ("parts", "full", "solid", "flip"):
        art = mounts / state / "art" / field
        art.mkdir(parents=True)
        (art.parent / "record.gd").write_text(RECORDER, encoding="utf-8")
        for turn, name in enumerate(["Water"] + (["Sky", "player"] + ids if state in ("parts", "full") else [])):
            (art / f"{name}.tscn").write_text(stand_in(turn), encoding="utf-8")
    (mounts / "full/art" / field / "ground.tscn").write_text(stand_in(0) + EMBEDDED, encoding="utf-8")
    pieces = mounts / "solid/pieces" / field
    pieces.mkdir(parents=True)
    (pieces / "ground.tscn").write_text(SUPPORT.format(field), encoding="utf-8")
    if not (game / f"maps/{field}_water.gd").exists():
        (mounts / "flip/plan.gd").write_text("extends RefCounted\nconst PLAN := {}\n", encoding="utf-8")


def judge(field, data, log):
    issues = []
    plain = data["states"].get("plain", {})
    logs = dict(part.split("\n", 1) for part in log.split("\nSTATE ")[1:])
    for state, row in data["states"].items():
        part = logs[state]
        issues += [f"{state}: {s}" for s in row["issues"]]
        issues += [f"{state}: {s}" for s in part.splitlines() if "ERROR:" in s]
        issues += [f"{state}: {k} differs from plain" for k in SAME if k in row and k in plain and row[k] != plain[k]]
        dressed = row["worn"] + row["water"].count("standalone")
        for what in ("카메라 1개를 지웠다", r"충돌을 껐다\(노드 2개\)"):
            told = re.findall(rf"WARNING: blockout: (\w+) 아트에 든 {what}", part)
            if len(told) != dressed or len(set(told)) != dressed:
                issues.append(f"{state}: {len(told)} warnings for {dressed} stand-ins")
        want = {"parts": row["pieces"], "full": row["pieces"] + 1}.get(state, 0)  # Sky는 조각이 아니고 parts에는 지면이 없다
        if row["worn"] != want:
            issues.append(f"{state}: {row['worn']} stand-ins worn, expected {want}")
        if row["ground"] != (f"res://pieces/{field}/ground.tscn" if state == "solid" else ""):
            issues.append(f"{state}: ground collision is {row['ground'] or 'default'}")
    return issues


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--source", type=Path, default=HERE.parents[1], help="검사할 프로젝트")
    parser.add_argument("--out", type=Path, required=True, help="프로젝트 밖의 새 폴더")
    parser.add_argument("--maps", default="abcdefghijklmno")
    parser.add_argument("--states", default=",".join(STATES), help="solid는 plain 뒤에만 열 수 있다")
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--timeout", type=int, default=1200, help="맵 하나의 제한 시간(초)")
    args = parser.parse_args()
    out = args.out.resolve()
    out.mkdir(parents=True)
    game = out / "game"
    sources = snapshot(args.source.resolve(), game)
    for path in (HERE / "swap.gd", SPRING / "field.gd"):
        copy = game / path.relative_to(HERE.parents[1])
        copy.parent.mkdir(parents=True)
        shutil.copyfile(path, copy)
    report = {"args": sys.argv, "blockout": sources["src/view/blockout.gd"], "maps": {}}
    for field in args.maps:
        planned = (game / f"maps/{field}_water.gd").exists()
        lay_out(game, field)
        env = dict(os.environ, FIELD=field, PLANNED=str(int(planned)), STATES=args.states, REPORT=str(out / f"{field}.json"),
                   FEATURE=next(v for k, v in FEATURES.items() if field in k), GODOT_SILENCE_ROOT_WARNING="1",
                   HOME=str(out / "home"), XDG_DATA_HOME=str(out / "home"), XDG_CONFIG_HOME=str(out / "home"), XDG_CACHE_HOME=str(out / "home"))
        command = [args.godot, "--headless", "--fixed-fps", "60", "--path", str(game), "--script", "res://tests/preart/swap.gd"]
        began = time.monotonic()
        with (out / f"{field}.log").open("wb") as stream:
            code = subprocess.run(command, env=env, stdout=stream, stderr=subprocess.STDOUT, timeout=args.timeout).returncode
        log = (out / f"{field}.log").read_text(encoding="utf-8", errors="replace")
        if code == 0 and "SWAP_DONE " + field in log:
            data = json.loads((out / f"{field}.json").read_text(encoding="utf-8"))
            issues = judge(field, data, log)
        else:
            data, issues = {"states": {}}, [f"exit {code} without a report"]
        shutil.rmtree(game / "mounts")
        if {str(p.relative_to(game)): digest(p) for p in game.rglob("*") if p.is_file() and str(p.relative_to(game)) in sources} != sources \
                or any((game / k).exists() for k in ("art", "pieces")) or (game / f"maps/{field}_water.gd").exists() != planned:
            issues.append("the working copy was not restored")
        states = data["states"]
        report["maps"][field] = {"planned": planned, "seconds": round(time.monotonic() - began, 1), "issues": issues,
                                 "water": {k: v["water"] for k, v in states.items()}, "states": states}
        store(out / "summary.json", report)
        print(field, "PASS" if not issues else "FAIL", "plan" if planned else "no plan",
              {k: v["water"] for k, v in states.items()}, round(time.monotonic() - began), "s", *issues[:6], sep="  ", flush=True)
    return int(any(row["issues"] for row in report["maps"].values()))


if __name__ == "__main__":
    raise SystemExit(main())
