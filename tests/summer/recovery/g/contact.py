"""Summarize motion, ground contact and stone state in a qa-travel run."""

from pathlib import Path
import math, json, sys, collections

d = Path(sys.argv[1])
phase = d / "000-new"
steps = json.loads((d / "plan.json").read_text())["runs"][0]["steps"]
frames = collections.defaultdict(list)
prev = None
for line in (phase / "frames.jsonl").open():
    f = json.loads(line)
    if "pos" not in f:
        continue
    if prev is not None:
        f["m"] = math.dist(prev, f["pos"])
    prev = f["pos"]
    frames[f["step"]].append(f)
points = [
    (i, a["sample"])
    for i, a in enumerate(steps)
    if a.get("sample", "").endswith(("_start", "_turn", "_end"))
]
for j, (i, name) in enumerate(points):
    if name.endswith("_end") or j + 1 >= len(points) or not frames[i]:
        continue
    if name.endswith("_turn") and points[j + 1][1].endswith("_start"):
        continue
    k = points[j + 1][0]
    run = [f for t in range(i + 1, k) for f in frames[t]]
    if not run:
        continue
    air = [f for f in run if not f["on_floor"]]
    print(
        name,
        "steps",
        i + 1,
        k - 1,
        "complete",
        bool(frames[k]),
        "m",
        round(sum(f["m"] for f in run), 2),
        "ticks",
        len(run),
        "air",
        len(air),
        "walls",
        sum(bool(f["wall"]) for f in run),
        "states",
        dict(collections.Counter(f["state"] for f in run)),
        "carry",
        dict(collections.Counter(f["carried"] for f in run)),
        "maxSlope",
        round(max(f["slope"] for f in run if f["on_floor"]), 2),
        "floor",
        dict(collections.Counter(f["floor"] for f in run)),
    )
    if air:
        print("air starts", air[0]["tick"], [round(q, 3) for q in air[0]["pos"]])
for line in (phase / "events.jsonl").open():
    e = json.loads(line)
    if e["event"] in ["obstruction", "failure"]:
        print(line.strip())
