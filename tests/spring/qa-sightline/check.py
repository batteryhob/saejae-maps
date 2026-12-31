#!/usr/bin/env python3
"""Replay direct S2 routes headlessly with gamepad events and layer-1 probes."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
TRAVEL = HERE.parent / "qa-travel"
sys.path.insert(0, str(TRAVEL))
import play


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def run(plan, folder, source, field):
    play.validate(plan, 2)
    if play.required_maps(plan, 2, True) != [field] or len(plan["runs"]) != 1:
        raise ValueError("Use one direct map run on the selected field")
    folder.mkdir()
    game = folder / "project"
    play.freeze(source, folder, plan, pad=True)
    shutil.copyfile(HERE / "observe.gd", folder / "observe.gd")
    play.dump(folder / "manifest.json", {"stage": 2, "pad": True, "render": False, "sha256": play.fingerprint(folder)})
    data = folder / "000-map"
    data.mkdir()
    config = dict(plan["runs"][0], fields=play.FIELDS[2], stage=2, first_map="d", tail=True)
    play.dump(data / "run.json", config)
    home = folder / "profile"
    home.mkdir(mode=0o700)
    env = dict(os.environ, HOME=str(home), TMPDIR=str(home), XDG_DATA_HOME=str(home / "data"),
               XDG_CACHE_HOME=str(home / "cache"), XDG_CONFIG_HOME=str(home / "config"),
               XDG_RUNTIME_DIR=str(home), XDG_STATE_HOME=str(home / "state"))
    for key in ("DISPLAY", "WAYLAND_DISPLAY", "XAUTHORITY"):
        env.pop(key, None)
    cmd = ["godot", "--headless", "--fixed-fps", "60", "--path", str(game),
           "--script", str(folder / "observe.gd"), "--", "--stage=2", "--log=" + str(data),
           "--entry=" + config["entry"]]
    log = data / "engine.log"
    with log.open("w") as stream:
        r = subprocess.run(cmd, env=env, cwd=data, stdout=stream, stderr=subprocess.STDOUT, timeout=900)
    if r.returncode or "ERROR:" in log.read_text() or read(data / "result.json")["error"]:
        raise RuntimeError(f"Replay failed: {log}")
    events = [json.loads(line) for line in (data / "events.jsonl").read_text().splitlines()]
    targets = read(data / "sightline.json")
    if not targets or not any(row["samples"] for row in targets.values()):
        raise RuntimeError("No targets observed")
    for step in config["steps"]:
        item = targets.get(step.get("id"))
        if step["op"] == "use" and item and item["kind"] == "loot" and item["end"] != "taken":
            raise RuntimeError("Missing pickup")
    return {"tail": read(data / "tail.json")[field], "targets": targets,
            "fox": [e["data"] for e in events if e["event"] == "fox_audit"],
            "items": [[e["tick"], e["data"]["id"], e["data"]["state"]]
                      for e in events if e["event"] == "after_action"]}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--map", choices=list("def"), default="e")
    parser.add_argument("--source", type=Path)
    parser.add_argument("--out", type=Path)
    parser.add_argument("--plan", type=Path, nargs="+")
    args = parser.parse_args()
    source = play.find_project(args.source)
    base = TRAVEL / "plans" / args.map
    paths = args.plan
    if not paths:
        fox = {"d": "fox-midboss", "e": "fox-artisan", "f": "fox"}[args.map]
        paths = [base / "main.json", base / "walk.json", base / (fox + ".json")]
        if args.map == "e":
            paths += [HERE / (name + ".json") for name in ("fruit-west", "fruit-east", "herb", "ginseng")]
        elif args.map == "d":
            paths += [base / (name + ".json") for name in (
                "streams", "field-loot", "ledge-w1", "ledge-w2", "wall-3", "carry-1-save")]
            paths += [HERE / (name + ".json") for name in ("fruit-shelf", "fruit-ford", "fruit-stroll")]
        elif args.map == "f":
            paths += [base / (name + ".json") for name in ("carry-1-save", "carry-2")]
            paths += [HERE / (name + ".json") for name in (
                "f-pass-main", "f-pass-walk", "f-sansam", "f-cliff-fruit", "f-north-gully", "f-cliff-herb")]
    if len(set(p.stem for p in paths)) != len(paths):
        parser.error("Use distinct plan file names")
    if any(not p.is_file() for p in paths):
        parser.error("Missing input " + ", ".join(p.name for p in paths if not p.is_file()))
    if args.out and args.out.resolve().is_relative_to(HERE.parent):
        parser.error("Choose an external output folder")
    root = play.output_root(args.out, source)
    out = Path(tempfile.mkdtemp(dir=root, prefix="sightline-"))
    print(out, flush=True)
    report = {}
    for path in paths:
        print(path.name, flush=True)
        report[path.stem] = run(read(path), out / path.stem, source, args.map)
        play.dump(out / "summary.json", report)
    print("Completed", len(report), "pad routes")


if __name__ == "__main__":
    main()
