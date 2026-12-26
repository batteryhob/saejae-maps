"""Measure the screen footprint of a pickup on the actual input path, with 3-way controls.

Requires Godot 4.7.2, a display, Python 3.10+ and Pillow. Use the beside-test
item_view.gd. With --source pointing at a frozen build, --tests may specify
the folder with transit.gd, play.py and adapter.gd. Output uses a fresh save.
"""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import sys
from PIL import Image, ImageChops

HERE = Path(__file__).resolve().parent


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def shot(label):
    return {"op": "hold", "ticks": 32, "shot": label}


def steer(axis, n):
    return {"op": "hold", "ticks": n, "hold": {"look_" + axis: 1.0}}


def turns(steps):
    # A second walk, with extra stick input. Turn to face the shelf earlier,
    # then return to the original heading. Look around only at the branch.
    out = []
    for step in steps:
        out.append(step)
        if step.get("shot") == "approach":
            out += [steer("right", 23), shot("facing"), steer("left", 23), shot("reset")]
        if step.get("shot") == "branch":
            out += [steer("left", 5), shot("left"), steer("right", 10), shot("right"),
                    steer("left", 5), shot("center"), steer("up", 5), shot("up")]
            return out
    raise SystemExit("Turn test needs approach and branch shots")


def analyse(folder, row):
    def read(mode):
        with Image.open(folder / f"{row['name']}-{mode}.png") as im:
            if im.size != (1280, 720):
                raise ValueError(f"Unexpected size {im.size}")
            return im.convert("RGB")
    shown = read("shown")
    hidden = read("hidden")
    if ImageChops.difference(shown, read("restored")).getbbox() is not None:
        raise ValueError(f"Unstable control at {row['name']}")
    diff = ImageChops.difference(shown, hidden)
    # Count any RGB change separately from a useful diagnostic contrast.
    channels = diff.split()
    mask = ImageChops.lighter(ImageChops.lighter(channels[0], channels[1]), channels[2])
    box = mask.getbbox()
    delta = ImageChops.difference(shown.convert("L"), hidden.convert("L"))
    high = delta.point(lambda v: 255 if v >= 24 else 0)
    active = sum(mask.histogram()[1:])
    x, y, w, h = row["projected_xywh"]
    measured = None
    if box:
        l, t, r, b = box
        measured = [l, t, r-l, b-t]
    # Toggling Skin also toggles its contact shadow. Limit the main count
    # to the projected mesh bounds and keep any spill in a separate field.
    bounds = (max(0, math.floor(x)), max(0, math.floor(y)),
              min(1280, math.ceil(x+w)), min(720, math.ceil(y+h)))
    inside = contrast = peak = 0
    if bounds[2] > bounds[0] and bounds[3] > bounds[1]:
        inside = sum(mask.crop(bounds).histogram()[1:])
        contrast = high.crop(bounds).histogram()[255]
        peak = delta.crop(bounds).getextrema()[1]
    row.update(control=0, changed=active, within=inside, outside=active-inside, delta24=contrast,
               max_delta=peak, affected_xywh=measured)
    return row


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=HERE.parent)
    parser.add_argument("--tests", type=Path, default=HERE)
    parser.add_argument("--plan", type=Path, default=HERE / "plans/sight-b.json")
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--item", default="b_loot4")
    parser.add_argument("--centre", type=float, default=0.19)
    parser.add_argument("--shots", nargs="+", default=["approach", "choice", "branch", "reveal", "reward"])
    parser.add_argument("--turns", action="store_true", help="Extra steering inputs only (sight-b protocol).")
    a = parser.parse_args()
    tests = a.tests.resolve()
    sys.path.insert(0, str(tests))
    from play import validate, dump
    plan = json.loads(a.plan.read_text())
    validate(plan)
    run, = plan["runs"]
    if run["start"] != "map":
        parser.error("Use a single map plan")
    field = run["map"]
    if a.turns:
        run["steps"] = turns(run["steps"])
        a.shots = ["facing", "branch", "left", "right", "up"]
    names = [s.get("shot") for s in run["steps"] if s.get("shot")]
    if len(set(names)) != len(names) or not set(a.shots).issubset(names):
        parser.error("Unknown or duplicate shot")
    dest = a.out.resolve()
    folder = dest / "000-map"
    folder.mkdir(parents=True)
    src, game = a.source.resolve(), dest / "project"
    game.mkdir()
    for part in ["src", "maps", "project.godot", "main.tscn", "art", "pieces", "fonts"]:
        p = src / part
        if p.is_file():
            shutil.copyfile(p, game / part)
        elif p.is_dir():
            shutil.copytree(p, game / part, ignore=shutil.ignore_patterns(".git", ".godot"))
    for script in [HERE / "item_view.gd", tests / "transit.gd", tests / "adapter.gd"]:
        shutil.copyfile(script, dest / script.name)
    dump(folder / "run.json", run)
    profile = dest / "profile"
    profile.mkdir()
    env = dict(os.environ, HOME=str(profile), XDG_DATA_HOME=str(profile / "data"),
               XDG_CACHE_HOME=str(profile / "cache"), XDG_CONFIG_HOME=str(profile / "config"),
               QA_ITEM=a.item, QA_CENTRE=str(a.centre), QA_TAGS=",".join(a.shots))
    auth = Path.home() / ".Xauthority"
    if auth.is_file():
        env.setdefault("XAUTHORITY", str(auth))
    cmd = ["godot", "--path", str(game), "--fixed-fps", "60", "--audio-driver", "Dummy",
           "--disable-render-loop", "--rendering-method", "gl_compatibility", "--resolution", "1280x720",
           "--script", str(dest / "item_view.gd"), "--", "--log=" + str(folder), "--entry=" + run["entry"]]
    log = folder / "engine.log"
    with log.open("w") as stream:
        r = subprocess.run(cmd, env=env, cwd=folder, stdout=stream, stderr=subprocess.STDOUT, timeout=900)
    if r.returncode or "ERROR:" in log.read_text():
        raise SystemExit(f"Run failed, see {log}")
    events = list(map(json.loads, (folder / "events.jsonl").read_text().splitlines()))
    rows = [analyse(folder, e["data"]) for e in events if e["event"] == "item_view"]
    assert {r["name"] for r in rows} == set(a.shots)
    out = {"item": a.item, "map": field, "size": [1280, 720], "turns": a.turns, "probe_y": a.centre,
           "data_sha256": sha(game / "maps" / (field + "_data.gd")), "plan_sha256": sha(a.plan),
           "frames_sha256": sha(folder / "frames.jsonl"), "shots": rows}
    dump(dest / "report.json", out)
    for row in rows:
        print(row["name"], "yaw / pitch", round(row["yaw"], 1), round(row["pitch"], 1),
              "changed", row["changed"], "within", row["within"], "delta24", row["delta24"], "bbox", row["affected_xywh"],
              "inside", row["inside"], "blocked", row["blocked"])
    if a.turns:
        b = next(v for v in rows if v["name"] == "branch")
        if any(math.dist(v["player"], b["player"]) > 0.1 for v in rows if v["name"] in ("left", "right", "up")):
            raise SystemExit("Player moved during camera test")
    return 0


if __name__ == "__main__":
    sys.exit(main())
