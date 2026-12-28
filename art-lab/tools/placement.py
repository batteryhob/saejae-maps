"""Fit dressing against actual Godot scene geometry, then reload until clear."""
import json
import math
import subprocess
from copy import deepcopy
from pathlib import Path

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


def drop_survey_rejects(project, overlay, work, godot, rows):
    """Only D's authored ledger can be edited. A fixed prop must fail the build."""
    import d_update
    unsafe = [(float(row[1]), float(row[2]), row[3].split("_")[0])
              for row in rows if row[0] == "TREE" and row[5] == "0"]
    if not unsafe:
        return []
    folder = work / "d-site"
    data = json.loads((folder / "sites.json").read_text())
    def spring_species(row):
        # Reflect the field.stand spring conversion at the planting's final XZ.
        k, x, z = row[:3]
        if k == "deciduous" or (k == "oak" and math.sin(.127*x+.067*z)+math.cos(.083*z-.038*x) > .78):
            return "cherry"
        return k

    points = {}
    for x, z, kind in unsafe:
        candidates = [r for cell in data["ledger"].values() for r in cell
                      if abs(r[1]-x) < .0001 and abs(r[2]-z) < .0001 and spring_species(r) == kind]
        if len(candidates) != 1 or kind in d_update.ROCKS:
            raise ValueError(f"No unique planting to exclude at {x},{z}")
        row = candidates[0]
        points[row[1], row[2]] = row
    if len(points) != len(unsafe):
        raise ValueError("Duplicate root in exclusion proposals")
    for cell, group in data["ledger"].items():
        data["ledger"][cell] = [r for r in group if (r[1], r[2]) not in points or r[0] in d_update.ROCKS]
    data["forms"] = [r for r in data["forms"] if (r[0], r[1]) not in points]
    d_update.install_sites(project, overlay, folder, godot, data)
    return unsafe


def fit(project, overlay, work, binary, godot, name):
    relative = Path("art", name, "clearance.json")
    trees, stones, passes = {}, {}, []
    rejected = []
    for _ in range(5):
        inventory, rows = survey(project, work, binary, godot, name)
        if not passes:
            if min(inventory.values()) <= 0 or inventory["models"] < inventory["roots"]:
                raise ValueError(f"{name}: incomplete tree or stone survey {inventory}")
            if name == "d" and not rejected:
                rejected = drop_survey_rejects(project, overlay, work, godot, rows)
                if rejected:
                    print("D unfit plantings", rejected, flush=True)
                    continue  # re-survey, including tree shade and habitat masks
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
        plan = {"trees": [[*p, *basis] for p, basis in sorted(trees.items())],
                "stones": [[*p, factor] for p, factor in sorted(stones.items())]}
        (project / relative).write_text(json.dumps(plan, separators=(",", ":"), allow_nan=False)+"\n")
    else:
        raise ValueError(f"{name}: remaining contacts {rows[:4]}")
    (overlay / relative).write_bytes((project / relative).read_bytes())
    return {"unfitPlantings": rejected, "before": initial, "after": inventory, "flaggedByPass": passes, "reoriented": len(trees),
            "resized": sum(v > 0 for v in stones.values()), "excluded": sum(v == 0 for v in stones.values())}


def survey_meadow(project, work, binary, godot, name):
    """Use the last successful tree pass, after resizing or excluding stones."""
    snapshot = work / (name + "-meadow.bin")
    log = godot(project, work, "--fixed-fps", "60", "--disable-render-loop", "--script",
                TOOLS / "meadow.gd", "--", name, snapshot)
    counts = [line.split()[2:] for line in log.splitlines() if line.startswith(f"MEADOW {name} ")]
    if len(counts) != 1:
        raise RuntimeError(log[-800:])
    total, tiles = map(int, counts[0])
    shared = [int(line.split()[2]) for line in log.splitlines() if line.startswith(f"MEADOW_SHARED {name} ")]
    if len(shared) != 1 or not 0 < shared[0] <= total:
        raise ValueError(f"{name}: shared grass prefix absent or larger than the near meadow")
    print("MEADOW_SHARED", name, shared[0], flush=True)
    rows = subprocess.check_output([binary, work / (name + ".bin"), snapshot],
                                   text=True, timeout=300).splitlines()
    tag, count, silver, special = rows.pop(0).split()
    if tag != "COUNT" or int(count) != total or not total or not tiles:
        raise ValueError(f"{name}: incomplete meadow survey")
    inventory = {"tufts": total, "silver": int(silver), "special": int(special), "tiles": tiles}
    print("MEADOW", name, inventory, "flagged", len(rows), flush=True)
    return inventory, [line.split() for line in rows]


def flora_scan(work, binary, name):
    """Use the sidecar captured on the same frame and from the same streamed tiles."""
    snapshot = work / (name + "-meadow.bin.flora")
    text = subprocess.check_output([binary, work / (name + ".bin"), "--flora", snapshot, name],
                                   text=True, timeout=300)
    return parse_flora(text, name)


def parse_flora(text, name):
    lines = text.splitlines()
    tag, count, models = lines.pop(0).split()
    groups, rows = {}, []
    for line in lines:
        words = line.split()
        if words[0] == "GROUP":
            _, kind, near, mid, special = words
            if (kind in groups or int(near) <= 0 or int(mid) < 0 or int(special) < 0 or
                    int(near) < int(mid) + int(special)):
                raise ValueError(f"{name}: inconsistent plant group {line}")
            groups[kind] = {"roots": int(near), "mid": int(mid), "special": int(special)}
        else:
            rows.append(words)
    if (tag != "COUNT" or sum(g["roots"] for g in groups.values()) != int(count) or
            sum(g["roots"] + g["mid"] for g in groups.values()) != int(models)):
        raise ValueError(f"{name}: incomplete plant survey")
    print("FLORA", name, "roots", count, "models", models, "flagged", len(rows), flush=True)
    return groups, rows


# Baseline coverage for the registered art providers, not fixed counts. A
# missing outcrop or stream hook must not pass by reporting zero collisions.
EXPECTED_FLORA = {
    "a": {"berry"}, "b": {"berry"}, "c": {"azalea"},
    "d": {"fern", "rockfern", "clubmat", "flower", "yellow", "azalea", "reed"},
    "e": {"fern", "clubmat", "flower", "azalea"},
    "f": {"fern", "flower", "yellow", "azalea"},
}


def require_flora(name, groups):
    expected = EXPECTED_FLORA.get(name, set())
    missing = expected - groups.keys()
    if missing:
        raise ValueError(f"{name}: missing plant groups {sorted(missing)}")
    extra = groups.keys() - expected
    if extra:
        raise ValueError(f"{name}: unreviewed plant groups {sorted(extra)}")
    for kind, counts in groups.items():
        if kind != "berry" and not 0 < counts["mid"] <= counts["roots"]:
            raise ValueError(f"{name}: missing mid-distance or invalid {kind} coverage")
    if name == "d" and not all(groups[k]["special"] for k in ("fern", "azalea", "flower", "reed")):
        raise ValueError("d: missing special planting")
    if name in ("a", "b") and not groups["berry"]["special"]:
        raise ValueError(f"{name}: missing outcrop shrubs")


def plan_flora(before, changes):
    expected = deepcopy(before)
    edits, contacts = {}, {"root": 0, "body": 0, "wall": 0}
    removed = 0
    for reason, kind, band, *values in changes:
        points = edits.setdefault(kind, {})
        row = tuple(map(float, values))
        if (kind not in before or band not in ("0", "1", "2") or row[:3] in points or
                len(row) not in (3, 6, 15) or len(row) == 15 and kind not in ("rockfern", "clubmat")):
            raise ValueError(f"Invalid plant correction {kind} {row}")
        contacts[reason] += 1
        points[row[:3]] = row
        if len(row) == 3:
            removed += 1
            g = expected[kind]
            g["roots"] -= 1
            g["special"] -= int(band == "1")
            g["mid"] -= int(band == "2")
    plan = {key: [pts[p] for p in sorted(pts)] for key, pts in sorted(edits.items())}
    after = {key: g for key, g in expected.items() if g["roots"] or g["mid"] or g["special"]}
    report = {"before": before, "after": after, "contacts": contacts,
              "relocated": len(changes) - removed, "excluded": removed}
    return plan, report


def check_flora(name, report, scan):
    after, remaining = scan
    if after != report["after"] or remaining:
        raise ValueError(f"{name}: unexpected plants {report['after']} -> {after}, remaining {remaining[:4]}")
    report["flaggedByPass"] = [sum(report["contacts"].values()), 0]


def plan_meadow(name, before, changes):
    expected = before.copy()
    reasons = {"root": 0, "body": 0, "wall": 0}
    edits = {}
    seated = 0
    for reason, kind, special, *values in changes:
        row = tuple(map(float, values))
        if (kind not in ("grass", "silver") or special not in ("0", "1") or
                len(row) not in (3, 6) or row[:3] in edits):
            raise ValueError(f"{name}: invalid or duplicate meadow root {row}")
        reasons[reason] += 1
        edits[row[:3]] = row
        if len(row) == 3:
            expected["tufts"] -= 1
            expected["silver"] -= int(kind == "silver")
            expected["special"] -= int(special)
        else:
            seated += int(special)
    dropped = before["tufts"] - expected["tufts"]
    report = {"before": before, "after": expected, "contacts": reasons,
              "relocated": len(changes) - dropped - seated, "seated": seated, "excluded": dropped}
    return [edits[key] for key in sorted(edits)], report


def fit_meadow(project, overlay, work, binary, godot, name):
    """Fit grass and other low plants from a single pair of Godot snapshots."""
    before, changes = survey_meadow(project, work, binary, godot, name)
    coverage, proposals = flora_scan(work, binary, name)
    require_flora(name, coverage)
    meadow, report = plan_meadow(name, before, changes)
    flora, low = plan_flora(coverage, proposals)

    relative = Path("art", name, "clearance.json")
    path = project / relative
    plan = json.loads(path.read_text())
    plan.update(meadow=meadow, flora=flora)
    path.write_text(json.dumps(plan, separators=(",", ":"), allow_nan=False)+"\n")

    after, remaining = survey_meadow(project, work, binary, godot, name)
    check_flora(name, low, flora_scan(work, binary, name))
    if after != report["after"] or remaining:
        raise ValueError(f"{name}: unexpected meadow {report['after']} -> {after}, remaining {remaining[:4]}")
    report["flaggedByPass"] = [len(changes), len(remaining)]
    (overlay / relative).write_bytes(path.read_bytes())
    return report, low


def bake(project, overlay, work, godot, names):
    binary = compile_fitter(work)
    report = {}
    for name in names:
        report[name] = fit(project, overlay, work, binary, godot, name)
        report[name]["meadow"], report[name]["flora"] = fit_meadow(project, overlay, work, binary, godot, name)
    return report
