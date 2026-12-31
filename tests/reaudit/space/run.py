"""Re-run the stage 1-5 planimetric survey. No third-party Python packages needed."""
import argparse
from collections import Counter
import hashlib
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
BUILDINGS = ("grotto", "gwan", "hongye", "jeongja", "seokdeung", "seonghwang")
RUNTIME = ("project.godot", "main.tscn", "maps", "src", "fonts", "pieces", "art", *BUILDINGS)
GROUPS = {"1": "abc", "2": "def", "3": "ghi", "4": "jkl", "5": "mno"}
SHIPPED = 3  # stages every build must contain
CELL = 1.5
AREA = CELL * CELL
DECLARED, ROCK, SEED, REACHED, MAIN = 1, 2, 4, 8, 16


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def rosters(ids):
    """Whole stages in order. 1-3 are mandatory, a later one needs all of its maps and every stage before it."""
    groups = {}
    for stage, keys in GROUPS.items():
        missing = [k for k in keys if k not in ids]
        if int(stage) > SHIPPED and len(missing) == len(keys):
            continue
        require(not missing and len(groups) == int(stage) - 1,
                f"Incomplete map set: stage {stage} lacks {', '.join(missing) or 'the stage before it'}. "
                "Use --maps for an interim measurement")
        groups[stage] = keys
    require(set(ids) <= set("".join(groups.values())), "Unregistered map")
    return groups


def letters(files):
    return [k for k in "".join(GROUPS.values()) if f"maps/{k}_data.gd" in files or f"maps/{k}.tscn" in files]


def sources(root, only=""):
    # Same key convention and exclusions as saejae-level-review/scripts/stage.py
    files = {}
    if (root/"art/a/a_cave.tscn").is_file() or any((root/k).exists() for k in BUILDINGS):
        for name in ("pieces", *BUILDINGS):
            require((root/name).is_dir(), f"Missing runtime directory: {name}")
    for name in RUNTIME:
        base = root / name
        for path in ([base] if base.is_file() else sorted(base.rglob("*"))):
            key = path.relative_to(root)
            if name in BUILDINGS:
                model, _, material = path.stem.partition("_")
                if path.name in {".gitignore", "README.md"} or (
                        path.suffix == ".jpg" and material in ("Giwa", "Granite", "Pine", "Maru", "Celadon")
                        and path.with_name(model + ".glb").is_file()):
                    continue
            if path.is_file() and "__pycache__" not in key.parts and (
                    path.suffix not in {".uid", ".import", ".pyc"} or key.as_posix() == "jeongja/stroke.png.import"):
                require(path.resolve().is_relative_to(root), f"Outside project: {path}")
                files[key.as_posix()] = sha(path)
    for name in ("project.godot", "main.tscn", "src/schema.gd", "src/geo/ground.gd"):
        require(name in files, f"Missing {name}")
    for letter in only or "".join(rosters(letters(files)).values()):
        for suffix in ("_data.gd", ".tscn"):
            require(f"maps/{letter}{suffix}" in files, f"Missing {letter}{suffix}")
    return files


def fingerprint(files):
    return hashlib.sha256(json.dumps(files, sort_keys=True, ensure_ascii=False).encode()).hexdigest()


def disk(radius):
    r = int(radius / CELL)
    return [(x, y) for x in range(-r, r+1) for y in range(-r, r+1) if x*x + y*y <= r*r]


def without_neighbors(points, exclude, radius):
    offsets = disk(radius)
    return {(x, y) for x, y in points if all((x+i, y+j) not in exclude for i, j in offsets)}


def erode(points, radius):
    offsets = disk(radius)
    return {(x, y) for x, y in points if all((x+i, y+j) in points for i, j in offsets)}


def components(points):
    remaining = points.copy()
    areas = []
    while remaining:
        stack = [remaining.pop()]
        count = 0
        while stack:
            x, y = stack.pop()
            count += 1
            for point in ((x, y-1), (x, y+1), (x-1, y), (x+1, y)):
                if point in remaining:
                    remaining.remove(point)
                    stack.append(point)
        areas.append(count * AREA)
    require(sum(areas) == len(points) * AREA, "Components lost cells")
    return {"count": len(areas), "largest_m2": max(areas, default=0)}


def field(directory, stage, key):
    info = json.loads((directory / f"{key}.json").read_text(encoding="utf-8"))
    grid = directory / f"{key}.bin"
    blob = grid.read_bytes()
    require((str(info["stage"]), info["id"]) == (stage, key), f"{key}: wrong map")
    bounds = info["bounds_m"]
    w, h = info["size"]
    require(info["cell_m"] == CELL and [math.ceil(x/CELL) for x in bounds] == [w, h]
            and len(blob) == w*h and max(blob) < 32, f"{key}: wrong grid")
    floors, arenas, ways = info["floors"], info["arena_radii_m"], info["wall_ways"]
    routes, main = info["routes"], info["main_m"]
    rises, tall = info["main_rise_m"], info["wall_rise_m"]
    require(info["counts"] == [len(floors), len(arenas), len(ways), sum(routes.values())]
            and len(main) == routes["main"] and main, f"{key}: incomplete inventory")
    for kind, length, _ in floors.values():
        require(math.isfinite(length) and (length == 0 if kind == "pad" else length > 0),
                f"{key}: invalid floor length")
    require(all(math.isfinite(v) and v > 0 for v in main.values()), f"{key}: invalid main")
    require(set(rises) == set(main) and set(tall) == set(ways) and all(math.isfinite(v) and v > 0 for v in tall.values())
            and all(math.isfinite(v) for row in rises.values() for v in row)
            and all(end - start <= walk + climb + 0.01 for start, end, walk, climb in rises.values()),
            f"{key}: invalid rise")
    reached = {(i % w, i // w) for i, flags in enumerate(blob) if flags & REACHED}
    primary = {(i % w, i // w) for i, flags in enumerate(blob) if flags & MAIN}
    require(reached & primary and all(not (f & ROCK and f & REACHED or f & MAIN and not f & SEED)
                                      for f in blob), f"{key}: inconsistent flags")
    away = without_neighbors(reached - primary, primary, 6)
    three, six = erode(reached, 3), erode(reached, 6)
    require(six <= three <= reached and away <= reached - primary, f"{key}: inconsistent subsets")
    return {
        "stage": int(stage), "title": info["title"], "grid_sha256": sha(grid),
        "bounds_m": bounds, "bounds_m2": math.prod(bounds), "cells": len(reached),
        "walkable_m2": len(reached)*AREA,
        "undeclared_m2": sum(1 for f in blob if f & REACHED and not f & DECLARED)*AREA,
        "off_main_m2": len(reached - primary)*AREA,
        "off_main_declared_m2": sum(1 for f in blob if f & REACHED and f & DECLARED and not f & MAIN)*AREA,
        "off_main_gt6_m2": len(away)*AREA, "off_main_core6_m2": len(away & six)*AREA,
        "core3_m2": len(three)*AREA, "core6_m2": len(six)*AREA,
        "components": {"all": components(reached), "core3": components(three), "core6": components(six)},
        "floor_kinds": dict(Counter(row[0] for row in floors.values())),
        "floors_m": round(sum(row[1] for row in floors.values()), 2),
        "off_main_floors_m": round(sum(row[1] for row in floors.values() if not row[2]), 2),
        "routes": routes, "main_m": {k: round(v, 2) for k, v in main.items()},
        "main_rise_m": {k: dict(zip(("start", "end", "walked_up", "climbed_up"), (round(v, 2) for v in row)))
                        for k, row in rises.items()},
        "wall_rise_m": {k: round(v, 2) for k, v in tall.items()},
        "arenas": len(arenas), "arena_radii_m": arenas, "walls": len(ways), "ways": sum(ways.values()),
    }


def stages(fields):
    totals = {}
    for stage, keys in rosters(fields).items():
        rows = [fields[key] for key in keys]
        totals[stage] = {
            k: round(sum(row[k] for row in rows), 2)
            for k in rows[0] if k.endswith("_m2") or k in
            ("cells", "floors_m", "off_main_floors_m", "arenas", "walls", "ways")
        }
    return totals


def measure(root, inputs, expected, png, only=""):
    groups = {s: [k for k in keys if k in only] for s, keys in GROUPS.items()} if only else rosters(letters(inputs))
    keys = [k for group in groups.values() for k in group]
    runner = {key: sha(HERE/key) for key in ('grid.gd', 'run.py', 'chart.py')}
    with tempfile.TemporaryDirectory(prefix="saejae-space-") as tmp:
        work = Path(tmp)
        clone, out = work/"project", work/"output"
        out.mkdir()
        for key in inputs:
            (clone/key).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(root/key, clone/key)
        require(sources(clone, only) == inputs, "Runtime changed during copy")
        env = dict(os.environ, SPACE_DIR=str(out), SPACE_MAPS="".join(keys), SPACE_INTERIM=only,
                   HOME=tmp, XDG_CACHE_HOME=str(work/"cache"),
                   XDG_DATA_HOME=str(work/"data"), XDG_CONFIG_HOME=str(work/"config"))
        engine = os.environ.get("GODOT", "godot")
        version = subprocess.check_output([engine, "--version"], env=env, text=True, timeout=30).strip()
        run = subprocess.run([engine, "--headless", "--path", str(clone), "--script", str(HERE/"grid.gd")],
                             env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=1500)
        markers = [line for line in run.stdout.splitlines() if line.startswith("SPACE ")]
        require(not run.returncode and "ERROR:" not in run.stdout and markers == [f"SPACE {k}" for k in keys],
                f"Godot failed or skipped maps:\n{run.stdout[-3000:]}")
        require(set(p.name for p in out.iterdir()) == {k+ext for k in keys for ext in (".bin", ".json")},
                "Missing or unexpected grid output")
        fields = {k: field(out, stage, k) for stage, group in groups.items() for k in group}
        require(sources(root, only) == inputs == sources(clone, only), "Runtime changed during survey")
        report = {"engine": version, "runtime": fingerprint(inputs), "inputs": inputs, "tools": runner,
                  "cell_m": CELL, "fields": fields}
        report |= {"partial": keys} if only else {"stages": stages(fields)}
        if expected is not None:
            require(expected == report, "Survey changed. Compare engine, scripts and measurements.")
        if png:
            from chart import chart
            chart(out, report, png, without_neighbors)
    return report


def self_test():
    sample = {(x, y) for x in range(9) for y in range(9)}
    require((len(disk(3)), len(disk(6))) == (13, 49), "Wrong radius")
    require(erode(sample, 6) == {(4, 4)} and len(erode(sample, 3)) == 25, "Erosion failed")
    require(not erode(sample - {(3, 5)}, 6), "Hole lost")
    require(without_neighbors({(4, 0), (3, 3)}, {(0, 0)}, 6) == {(3, 3)}, "Distance boundary")
    require(components({(0, 0), (1, 1)}) == {"count": 2, "largest_m2": AREA}, "Diagonal joined")
    require(list(rosters("abcdefghi")) == list("123") and list(rosters("abcdefghijkl")) == list("1234")
            and rosters("abcdefghijklmno") == GROUPS, "Wrong stage coverage")
    for ids in ("abcdefgh", "abcdef", "jkl", "abcdefghij", "abcdefghijk", "abcdefghimno", "abcdefghijklm", "abcdefghip"):
        try:
            stages({k: {} for k in ids})
        except ValueError:
            continue
        raise ValueError(f"Missing field accepted: {ids}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=Path.cwd(), help="Godot repository root")
    parser.add_argument("--chart", type=Path, help="Optional fresh external PNG (Pillow and Noto Sans CJK)")
    parser.add_argument("--maps", nargs="+", default=[], choices=list("".join(GROUPS.values())), metavar="ID",
                        help="With --out only: interim record of these maps while their stage is unfinished. "
                             "Never accepted by --check or as a ledger survey")
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--check", type=Path, help="Recompute and compare against a complete record")
    action.add_argument("--out", type=Path, help="Create a new JSON file outside the repository")
    action.add_argument("--self-test", action="store_true", help="Run synthetic geometry tests only")
    args = parser.parse_args()
    self_test()
    if args.self_test:
        print("SPACE synthetic geometry and missing-map tests OK")
        return
    root = args.source.resolve()
    expected = None
    only = "".join(k for k in "".join(GROUPS.values()) if k in args.maps)
    require(not only or (args.out and not args.chart), "Use --maps with --out only")
    if args.chart:
        require(not args.chart.resolve().is_relative_to(root) and not args.chart.exists()
                and args.chart.suffix == ".png" and (not args.out or args.chart.resolve() != args.out.resolve()),
                "Use a fresh external .png path")
    inputs = sources(root, only)
    if args.check:
        expected = json.loads(args.check.read_text(encoding="utf-8"))
        require("partial" not in expected, "An interim --maps record is not a survey. Measure every map.")
        require(expected.get("runtime") == fingerprint(inputs) and expected.get("inputs") == inputs,
                "Runtime changed. Re-measure to a new file and review.")
        require(expected.get("stages") == stages(expected["fields"]), "Missing or inconsistent totals")
    else:
        require(not args.out.resolve().is_relative_to(root) and not args.out.exists(), "Use a fresh external path")
    report = measure(root, inputs, expected, args.chart, only)
    span = "interim " + " ".join(report["fields"]) if only else "a–" + max(report["fields"])
    if args.check:
        print("SPACE", span, "reproduced", report["runtime"])
    else:
        with args.out.open("x", encoding="utf-8") as f:
            json.dump(report, f, indent=2, ensure_ascii=False, sort_keys=True, allow_nan=False)
            f.write("\n")
        print("SPACE", span, "recorded", report["runtime"])


if __name__ == "__main__":
    main()
