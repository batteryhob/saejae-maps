"""Audit arena approaches on ten replay traces. This does not simulate an enemy."""
import argparse
import gzip
import hashlib
import json
from math import hypot, dist
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]
DOC = ROOT / "docs" / "reaudit"


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def geometry(survey):
    out = {}
    for key in "abcdef":
        path = f"maps/{key}_data.gd"
        data = (ROOT / path).read_bytes()
        require(hashlib.sha256(data).hexdigest() == survey["inputs"][path], key+" stale geometry")
        pattern = (r'"id":\s*"(' + key + r'_a\d+)"[^{}]*?"floor":\s*"([^"]+)"[^{}]*?'
                   r'"center":\s*Vector3\(([^)]+)\),\s*"clear":\s*([0-9.]+)')
        out[key] = {name: dict(floor=floor, center=list(map(float, pos.split(','))), radius=float(radius))
                    for name, floor, pos, radius in re.findall(pattern, data.decode())}
        require({k: a["radius"] for k, a in out[key].items()}
                == survey["fields"][key]["arena_radii_m"], key+" arena inventory")
    return out


def open_trace(path):
    return path.open("rb") if path.exists() else gzip.open(str(path)+".gz", "rb")


def measure(folder, arenas):
    frames, events = hashlib.sha256(), hashlib.sha256()
    with open_trace(folder / "events.jsonl") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            events.update(chunk)
    last, rows, metres, tick = {}, {}, {}, 0
    with open_trace(folder / "frames.jsonl") as stream:
        for line in stream:
            frames.update(line)
            f = json.loads(line)
            tick += 1
            require(f["tick"] == tick, "Missing tick")
            if "pos" not in f:
                last = {}
                continue
            key, pos = f["map"], f["pos"]
            x, _, z = pos
            metres.setdefault(key, 0)
            if last.get("map") == key:
                metres[key] += dist(pos, last["pos"])
            last = f
            for name, arena in arenas[key].items():
                row = rows.setdefault(name, dict(nearest_xz_m=1e6, inside_ticks=0, first_tick=None))
                a, _, b = arena["center"]
                distance = hypot(x-a, z-b)
                row["nearest_xz_m"] = min(row["nearest_xz_m"], distance)
                if distance <= arena["radius"] and f["on_floor"] and f["floor"] == arena["floor"]:
                    row["inside_ticks"] += 1
                    if row["first_tick"] is None:
                        row["first_tick"] = tick
    require(abs(sum(metres.values()) - read(folder/"result.json")["distance_m"]) < .01, "Travel mismatch")
    for row in rows.values():
        row["nearest_xz_m"] = round(row["nearest_xz_m"], 2)
    return dict(arenas=rows, map_m={k:round(v,2) for k,v in metres.items()},
                frames_sha256=frames.hexdigest(), events_sha256=events.hexdigest())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--first", type=Path, default=DOC/"first.json")
    parser.add_argument("--second", type=Path, default=DOC/"second.json")
    parser.add_argument("--cross", type=Path, default=DOC.parent/"spring/travel/cross.json")
    parser.add_argument("runs", type=Path, nargs=10, help="Ten replay directories, order immaterial")
    args = parser.parse_args()
    survey = read(DOC/"space.json")
    geometry_by_id = geometry(survey)
    first, second = read(args.first), read(args.second)
    expected = first["cases"] | {k:v for k,v in second["cases"].items() if k.startswith("first-")}
    extra = read(args.cross)["verified"]
    for k in ("stack-0", "stack-3", "reverse"):
        require(first["project_sha256"] == second["project_sha256"] == extra[k]["game_sha256"],
                "Different game builds")
        expected[k] = extra[k]["phases"][0]
    cases = {}
    for root in args.runs:
        folder, = root.glob("000-*")
        run = measure(folder, geometry_by_id)
        key, = [k for k,v in expected.items() if all(v[n] == run[n] for n in ("frames_sha256","events_sha256"))]
        require(key not in cases, "Repeated case")
        require(set(run["map_m"]) == set("abc" if key in first["cases"] else "def"), "Missing field")
        cases[key] = run
    require(set(cases) == set(expected), "Missing replay")
    print(json.dumps(dict(runtime=survey["runtime"], geometry=geometry_by_id, cases=cases),
                     sort_keys=True, indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
