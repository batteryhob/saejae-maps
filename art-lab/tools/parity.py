"""Replay close, middle, far and returning tree batches in the actual six-map game.

xvfb-run -a python3 -B art-lab/tools/parity.py /tmp/study /tmp/parity
Use the default shipping materials. No D_* switches, mock material or survey hook.
"""
import argparse
from collections import defaultdict
import json
import math
from pathlib import Path
import shutil
import subprocess
import tempfile

from prepare import LAB, MAPS, TOOLS, digest, godot, review_env
from verify import verify_inventories


def stands(audit):
    """Cover every ground species, choosing occupied 10 m tiles from the baked survey."""
    cells = defaultdict(list)
    for row in audit["roots"]:
        if not row["flags"]:
            cell = math.floor(row["x"] / 10), math.floor(row["z"] / 10)
            cells[cell].append(row)
    species = {k: {r["species"] for r in rows} for k, rows in cells.items()}
    todo = set().union(*species.values())
    if len(todo) < 2:
        raise ValueError(f"{audit['map']}: no mixed-species coverage")
    result = []
    while todo:
        key = max(cells, key=lambda k: (len(species[k] & todo), len(cells[k]), -math.hypot(*k), k))
        result.append(dict(cell=key, roots=cells[key]))
        todo -= species[key]
    return result


def check_report(name, plan, result):
    rows = [r for t in plan for r in t["roots"]]
    variants = {(r["species"], r["variant"]) for r in rows}
    scenery = result["landscape"]
    petals = name in ("e", "f")
    if (result["map"] != name or result["roots"] != len(rows) or result["checks"] != 7 * len(rows)
            or set(result["species"]) != {r["species"] for r in rows}
            or result["meshes"] != 3 * len(variants) or scenery["ridges"] != 3
            or any((scenery[k] > 0) != petals for k in ("falling", "settled"))
            or result["failures"] or not result["meadow"]):
        raise ValueError(f"{name}: incomplete replay {result}")


def launch(project, folder, name, audit):
    plan = stands(audit)
    ground = [r for r in audit["roots"] if not r["flags"]]
    recipe = folder / (name + ".json")
    recipe.write_text(json.dumps(dict(plan=plan, ground=ground), allow_nan=False) + "\n")
    env = {k: v for k, v in review_env(folder).items() if not k.startswith("D_")}
    cmd = ["godot", "--path", str(project), "--display-driver", "x11",
           "--rendering-method", "gl_compatibility", "--audio-driver", "Dummy",
           "--resolution", "640x360", "--disable-render-loop", "--fixed-fps", "60",
           "--script", str(TOOLS / "parity.gd"), "--", name, str(recipe)]
    run = subprocess.run(cmd, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                         text=True, timeout=600)
    (folder / (name + ".log")).write_text(run.stdout)
    rows = [json.loads(line[7:]) for line in run.stdout.splitlines() if line.startswith("PARITY ")]
    if run.returncode or "ERROR:" in run.stdout or len(rows) != 1:
        raise ValueError(f"{name}: live parity probe failed\n{run.stdout[-1800:]}")
    result = rows[0]
    check_report(name, plan, result)
    if result["registered"] != len(ground) or result["coverage"] != len(ground)*len(plan)*7:
        raise ValueError(f"{name}: not all tree batches were checked")
    print("MATCH", name, result, flush=True)
    return result


def review(build, output):
    if output.is_relative_to(build) or output.is_relative_to(LAB.parent):
        raise ValueError("Use a new folder outside the game and build")
    manifest = verify_inventories(build)
    if manifest["mode"] != "study" or set(manifest["treeAuditSha256"]) != set(MAPS):
        raise ValueError("Expected a complete six-map study")
    output.mkdir(parents=True)
    with tempfile.TemporaryDirectory(dir=output) as temp:
        work = Path(temp)
        project = work / "project"
        shutil.copytree(build / "project", project, ignore=shutil.ignore_patterns(".godot"))
        godot(project, work, "--import")
        result = {}
        for name in MAPS:
            file = build / "tree-audit" / (name + ".json")
            if digest(file) != manifest["treeAuditSha256"][name]:
                raise ValueError(f"{name}: missing or changed survey")
            result[name] = launch(project, output, name, json.loads(file.read_text()))
    if verify_inventories(build) != manifest:
        raise ValueError("Package changed during LOD checks")
    (output / "parity.json").write_text(json.dumps(result, indent=2) + "\n")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("prepared", type=Path)
    cli.add_argument("output", type=Path)
    args = cli.parse_args()
    review(args.prepared.resolve(strict=True), args.output.resolve())
