"""Generate placement plans against the actual game, once per handoff."""
import json
import math
from collections import defaultdict
from pathlib import Path
import shutil

import camera_sweep

SCRIPT = Path(__file__).with_name("siting_bake.gd")


def bake(project, delta, home, godot, name):
    rel = Path("art", name, "siting.json")
    out = delta / rel
    log = godot(project, home, "--fixed-fps", "60", "--disable-render-loop",
                "--script", SCRIPT, "--", name, out)
    if f"SITING {name} " not in log or not out.is_file():
        raise ValueError(f"{name}: missing Land placement review")
    stats = select_stands(out, name)
    print("SITING", name, stats, flush=True)
    shutil.copyfile(out, project / rel)


def select_stands(out, name):
    """Thin sheltered patches together. Do not scatter single chips or shrink crowns."""
    plan = json.loads(out.read_text())
    target = json.loads(SCRIPT.with_name("art_sample.json").read_text())["maps"][name]
    if plan.get("map") != name or plan.get("version") != 2:
        raise ValueError(f"{name}: incorrect siting output")

    def blocks(rows, limit, pitch, seed):
        # Apply the original density budget to whole groups; retain a small
        # reserve for overlaps removed by fitting and bends in a longer trail.
        patches = defaultdict(list)
        for row in rows:
            x, z = math.floor(row[1] / pitch), math.floor(row[2] / pitch)
            patches[x, z].append(row)
        def rank(cell):
            x, z = cell
            return ((x * 73856093) ^ (z * 19349663) ^ seed) % 1000003
        kept = []
        for key in sorted(patches, key=rank):
            kept.extend(patches[key])
            if len(kept) >= limit:
                break
        return kept

    trees = plan["trees"]
    fixed = [row for row in trees if row[0].split("_")[1] == "0"]
    mobile = [row for row in trees if row[0].split("_")[1] != "0"]
    plan["trees"] = fixed + blocks(mobile, target["trees"] * 1.28, 8, 55339)
    path = camera_sweep.corridor(name)
    plan["trees"] = [row for row in plan["trees"] if not camera_sweep.blocks(row[1], row[2], path)]
    berries = [row for row in plan["stones"] if row[0] == "berry"]
    rocks = [row for row in plan["stones"] if row[0] != "berry"]
    plan["stones"] = blocks(rocks, target["stones"] * 1.16, 4, 92791)
    plan["stones"] += blocks(berries, target.get("flora.berry", 0) * 1.4, 6, 33121)
    plan["stats"]["selected"] = dict(trees=len(plan["trees"]), outcrops=len(plan["stones"]))
    out.write_text(json.dumps(plan, separators=(",", ":"), allow_nan=False)+"\n")
    return plan["stats"]
