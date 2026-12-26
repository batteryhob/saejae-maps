"""Reproduce the *shortlist*, not an aesthetic judgement. Godot 4.7 / Python 3.10+."""
import argparse
import json
import math
import os
from pathlib import Path
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent


def samples(route, path, step):
    prev = None
    with path.open(encoding="utf-8") as f:
        for line in f:
            frame = json.loads(line)
            if (frame.get("state") != "ground" or not frame.get("on_floor")
                    or not frame.get("floor") or not frame["map"]):
                continue
            if (prev and prev["map"] == frame["map"] and prev["floor"] == frame["floor"]
                    and math.dist(prev["pos"], frame["pos"]) < step):
                continue
            prev = frame
            yield " ".join(map(str, [route, frame["map"], frame["tick"], frame["floor"],
                                     *[round(t, 3) for t in frame["pos"]], round(frame["cam_yaw"], 2)]))


def directions(s, values):
    def band(t):
        return 0 if t < 15 else (1 if t < 55 else (2 if t < 135 else 3))

    def ray(i):
        return values[i % 72]

    def distance(t):
        return t if t > 0 else 540

    # These are sampling preferences of the stage one experiment, not requirements.
    for index in range(72):
        mid = [j for i in range(-2, 3) for j in ray(index+i)[:3]]
        side = [j for i in (-8, -7, 7, 8) for j in ray(index+i)[:3]]
        top = [ray(index+i)[4] for i in range(-3, 4)]
        if any(0 < k < 7 for k in ray(index+36)[2:4]):
            continue
        if mid.count(-1) > 5 or min(map(distance, mid)) < 24:
            continue
        far = sum(q >= 100 for q in mid)
        near = sum(2 < q < 75 for q in side)
        layers = len({band(t) for t in side+mid if t > 0})
        reach = sum(math.log2(min(distance(t), 300)/20) for t in mid)/len(mid)
        score = reach + far*0.095 + near*0.033 + layers*0.24 + top.count(-1)*0.055
        yield score, index*5-180, s, ray(index)


def choose(field, data):
    rankings = sorted([candidate for line in data.read_text().splitlines()
                       for candidate in directions(*json.loads(line))], reverse=True)
    spots = []
    for _, degrees, s, _ in rankings:
        p = list(map(float, s[4:7]))
        if any(math.dist(p, x) < 36 for x in spots):
            continue
        spots.append(p)
        yield dict(map=field, id=f"{field}-s{len(spots)}", route=s[0], tick=int(s[2]), x=p[0],
                   y=p[1], z=p[2], yaw_deg=degrees, pitch_deg=-9, floor=s[3])
        if len(spots) >= 6:
            break


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--maps", nargs=3, default=list("abc"))
    parser.add_argument("--trace", nargs=3, action="append", required=True, metavar=("NAME","STEP_M","FILE"))
    opt = parser.parse_args()
    out = opt.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    positions = out/"reached.txt"
    with positions.open("x", encoding="utf-8") as f:
        print("route map tick floor x y z direction_yaw", file=f)
        for name, step, path in opt.trace:
            if " " in name or not float(step) > 0:
                parser.error("Use a single word and a positive spacing")
            for row in samples(name, Path(path), float(step)):
                print(row, file=f)
    views = []
    for n in opt.maps:
        if not n.isalnum():
            parser.error("Expected a map ID")
        target = out/(n+"-depth.jsonl")
        with tempfile.TemporaryDirectory() as home:
            env = dict(os.environ, HOME=home, XDG_DATA_HOME=home+"/data",
                       XDG_CACHE_HOME=home+"/cache", XDG_CONFIG_HOME=home+"/config",
                       FIELD=n, LIST=str(positions), OUT=str(target))
            cmd = ["godot","--headless","--path",".","--script",str(HERE/"sweep.gd")]
            run = subprocess.run(cmd, env=env, text=True, capture_output=True, timeout=360)
            if run.returncode or "ERROR:" in run.stderr+run.stdout:
                raise RuntimeError(run.stdout+run.stderr)
        items = list(choose(n, target))
        if not items:
            raise ValueError("No matching ground positions in "+n)
        print(n, len(items), "candidates")
        views.extend(items)
    (out/"candidates.json").write_text(json.dumps(views, indent=2)+"\n", encoding="utf-8")


if __name__ == "__main__":
    main()
