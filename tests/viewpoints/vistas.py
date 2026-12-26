"""Rephotograph the same walkable views from a fresh game copy; do not modify art or saves."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def dump(path, payload):
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")


def verify_rows(rows):
    if not rows or len({r["id"] for r in rows}) != len(rows):
        raise ValueError("Empty views or duplicate ID")
    for r in rows:
        if r.get("shot", True) is not True:
            raise ValueError("This runner expects photos for every viewpoint")
        if not (r["map"].isascii() and r["map"].isalnum()
                and r["id"].startswith(r["map"]+"-") and Path(r["id"]).name == r["id"]):
            raise ValueError("Invalid map or shot")
        if not all(math.isfinite(r[k]) for k in ("x", "y", "z", "yaw_deg", "pitch_deg")):
            raise ValueError("Invalid coordinates")
        for area in r.get("reserve", []):
            l, t, right, bottom = area["rect"]
            if not (0 <= l < right <= 1 and 0 <= t < bottom <= 1 and area["why"].strip()):
                raise ValueError("Bad framing region for "+r["id"])


def draw(game, tmp, out, field, rows):
    cases = out/(field+".json")
    dump(cases, rows)
    env = dict(os.environ, HOME=str(tmp), XDG_DATA_HOME=str(tmp/"data"),
               XDG_CACHE_HOME=str(tmp/"cache"), XDG_CONFIG_HOME=str(tmp/"config"),
               DEST=str(out), FIELD=field, CASES=str(cases))
    cmd = ["godot", "--fixed-fps", "60", "--path", str(game), "--resolution", "1280x720",
           "--audio-driver", "Dummy", "--rendering-method", "gl_compatibility",
           "--script", str(HERE/"vista.gd")]
    run = subprocess.run(cmd, env=env, text=True, capture_output=True, timeout=600)
    log = run.stdout+"\n"+run.stderr
    (out/(field+".log")).write_text(log, encoding="utf-8")
    if run.returncode or "ERROR:" in log:
        raise RuntimeError("Inspect "+str(out/(field+".log")))
    data = read(out/(field+"-views.json"))
    if [v["id"] for v in data] != [v["id"] for v in rows]:
        raise ValueError("Capture list changed")
    for v in data:
        file = out/(v["id"]+".png")
        v["image_sha256"] = hashlib.sha256(file.read_bytes()).hexdigest()
    return data


def compare(rows, before, now):
    old = {r["id"]: r for r in before}
    if set(old) != {r["id"] for r in rows}:
        raise ValueError("Different viewpoints")
    changes = []
    for r in now:
        prev = old[r["id"]]
        for k in ["camera", "player", "requested"]:
            if math.dist(prev[k], r[k]) > 0.02:
                changes.append((r["id"], k))
        for k in ["yaw_deg", "pitch_deg", "aspect", "fov"]:
            if abs(prev[k]-r[k]) > 0.01:
                changes.append((r["id"], k))
        delta = sum(a != b for u, v in zip(prev["range_m"], r["range_m"], strict=True)
                    for a, b in zip(u, v, strict=True))
        if delta:
            changes.append((r["id"], "layer 1", delta))
        print(r["id"], "different PNG" if r["image_sha256"] != prev["image_sha256"]
              else "identical PNG", "layer 1 sample deltas", delta)
    if changes:
        raise ValueError("Check geometry or viewpoint changes: "+str(changes))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=HERE.parents[1])
    parser.add_argument("--cases", type=Path, default=HERE/"vistas.json")
    parser.add_argument("--before", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    opt = parser.parse_args()
    out = opt.out.resolve()
    rows = read(opt.cases)
    verify_rows(rows)
    out.mkdir(parents=True, exist_ok=False)
    results = []
    with tempfile.TemporaryDirectory() as name:
        tmp = Path(name)
        game = tmp/"game"
        game.mkdir()
        for key in ["project.godot", "main.tscn", "maps", "src", "fonts", "art", "pieces"]:
            path = opt.source/key
            if path.is_file():
                shutil.copyfile(path, game/key)
            elif path.is_dir():
                shutil.copytree(path, game/key)
        env = dict(os.environ, HOME=name, XDG_DATA_HOME=str(tmp/"data"),
                   XDG_CACHE_HOME=str(tmp/"cache"), XDG_CONFIG_HOME=str(tmp/"config"))
        imp = subprocess.run(["godot", "--headless", "--path", str(game), "--editor", "--import"],
                             env=env, text=True, capture_output=True, timeout=600)
        (out/"import.log").write_text(imp.stdout+"\n"+imp.stderr, encoding="utf-8")
        if imp.returncode or "ERROR:" in imp.stdout+imp.stderr:
            raise RuntimeError("Inspect "+str(out/"import.log"))
        for field in sorted({r["map"] for r in rows}):
            results += draw(game, tmp, out, field, [r for r in rows if r["map"] == field])
    dump(out/"vistas.json", results)
    if opt.before:
        compare(rows, read(opt.before), results)
    print("Inspect foreground, character, foliage, skyline, light and VFX by eye.")


if __name__ == "__main__":
    main()
