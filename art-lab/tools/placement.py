"""Fit dressing against actual Godot scene geometry, then reload until clear."""
import json
from pathlib import Path
import subprocess

TOOLS = Path(__file__).resolve().parent / "clearance"
EMPTY = '{"trees":[],"stones":[]}\n'


def compile_fitter(work):
    binary = work / "fit"
    subprocess.run(["c++", "-std=c++17", "-O3", "-ffp-contract=off", str(TOOLS / "solve.cpp"),
                    "-o", str(binary)], check=True)
    return binary


def survey(project, work, binary, godot, name):
    snapshot = work / (name + ".bin")
    log = godot(project, work, "--fixed-fps", "60", "--disable-render-loop", "--script",
                TOOLS / "survey.gd", "--", name, snapshot)
    if f"CLEARANCE {name} " not in log:
        raise RuntimeError(log[-800:])
    rows = subprocess.check_output([binary, snapshot], text=True, timeout=300).splitlines()
    tag, *counts = rows.pop(0).split()
    if tag != "COUNT" or len(counts) != 4:
        raise ValueError(f"{name}: malformed survey")
    inventory = dict(zip(("roots", "models", "stones", "fixedMeshes"), map(int, counts)))
    return inventory, [line.split() for line in rows]


def refine(rows, trees, stones):
    """Compose the second pass in world axes; never reseed any of the stands."""
    for kind, x, z, key, *args in rows:
        point = float(x), float(z)
        if kind == "TREE":
            _, resolved, *transform = args
            if resolved != "1":
                raise ValueError(f"No safe placement for {key} at {point}")
            c, s, u, v = map(float, transform)
            if (c, s, u, v) == (1, 0, 0, 0):
                continue
            a, b, j, k = trees.get(point, (1, 0, 0, 0))
            trees[point] = (c*a-s*b, s*a+c*b, c*j-s*k+u, s*j+c*k+v)
        elif kind == "STONE":
            # Multiple trees may touch one stone. Apply the smallest safe size
            # once, relative to the pose in this snapshot.
            stones[point] = min(stones.get(point, 1.), float(args[0]))
        else:
            raise ValueError(f"Unknown proposal {kind}")


def fit(project, overlay, work, binary, godot, name):
    relative = Path("art", name, "clearance.json")
    trees, stones, passes = {}, {}, []
    for _ in range(5):
        inventory, rows = survey(project, work, binary, godot, name)
        if not passes:
            initial = inventory
        expected = dict(initial, stones=initial["stones"] - sum(v == 0 for v in stones.values()))
        if inventory != expected:
            raise ValueError(f"{name}: coverage changed {expected} -> {inventory}")
        hits = [row for row in rows if row[0] == "TREE"]
        passes.append(len(hits))
        print("CLEARANCE", name, inventory, "flagged", len(hits), flush=True)
        if not rows:
            break
        updates = {}
        refine(rows, trees, updates)
        for point, factor in updates.items():
            # A second contact after root fitting invalidates the first resize.
            stones[point] = factor if point not in stones else 0
        plan = dict(trees=[[*p, *basis] for p, basis in sorted(trees.items())],
                    stones=[[*p, factor] for p, factor in sorted(stones.items())])
        (project / relative).write_text(json.dumps(plan, separators=(",", ":"), allow_nan=False)+"\n")
    else:
        raise ValueError(f"{name}: remaining contacts {rows[:4]}")
    (overlay / relative).write_bytes((project / relative).read_bytes())
    return dict(before=initial, after=inventory, flaggedByPass=passes, reoriented=len(trees),
                resized=sum(v > 0 for v in stones.values()), excluded=sum(v == 0 for v in stones.values()))


def survey_meadow(project, work, binary, godot, name):
    """Use the last successful tree pass, after resizing or excluding stones."""
    snapshot = work / (name + "-meadow.bin")
    log = godot(project, work, "--fixed-fps", "60", "--disable-render-loop", "--script",
                TOOLS / "meadow.gd", "--", name, snapshot)
    counts = [line.split()[2:] for line in log.splitlines() if line.startswith(f"MEADOW {name} ")]
    if len(counts) != 1:
        raise RuntimeError(log[-800:])
    total, tiles = map(int, counts[0])
    rows = subprocess.check_output([binary, work / (name + ".bin"), snapshot],
                                   text=True, timeout=300).splitlines()
    tag, count, silver, special = rows.pop(0).split()
    if tag != "COUNT" or int(count) != total or not total or not tiles:
        raise ValueError(f"{name}: incomplete meadow survey")
    inventory = dict(tufts=total, silver=int(silver), special=int(special), tiles=tiles)
    print("MEADOW", name, inventory, "flagged", len(rows), flush=True)
    return inventory, [line.split() for line in rows]


def fit_meadow(project, overlay, work, binary, godot, name):
    before, changes = survey_meadow(project, work, binary, godot, name)
    expected = before.copy()
    reasons = dict(root=0, body=0, wall=0)
    edits = {}
    seated = 0
    for reason, kind, special, *values in changes:
        row = tuple(map(float, values))
        if len(row) not in (3, 6) or row[:3] in edits:
            raise ValueError(f"{name}: invalid or duplicate meadow root {row}")
        reasons[reason] += 1
        edits[row[:3]] = row
        if len(row) == 3:
            expected["tufts"] -= 1
            expected["silver"] -= int(kind == "silver")
            expected["special"] -= int(special)
        else:
            seated += int(special)
    relative = Path("art", name, "clearance.json")
    path = project / relative
    plan = json.loads(path.read_text())
    plan["meadow"] = [edits[key] for key in sorted(edits)]
    path.write_text(json.dumps(plan, separators=(",", ":"), allow_nan=False)+"\n")
    after, remaining = survey_meadow(project, work, binary, godot, name)
    if after != expected or remaining:
        raise ValueError(f"{name}: unexpected meadow {expected} -> {after}, remaining {remaining[:4]}")
    (overlay / relative).write_bytes(path.read_bytes())
    dropped = before["tufts"] - after["tufts"]
    return dict(before=before, after=after, flaggedByPass=[len(changes), len(remaining)],
                contacts=reasons, relocated=len(changes)-dropped-seated, seated=seated, excluded=dropped)


def bake(project, overlay, work, godot, names):
    binary = compile_fitter(work)
    report = {}
    for name in names:
        report[name] = fit(project, overlay, work, binary, godot, name)
        report[name]["meadow"] = fit_meadow(project, overlay, work, binary, godot, name)
    return report
