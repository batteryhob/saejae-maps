"""Read-only aggregation of existing qa-travel manifests and event streams."""

from pathlib import Path
import math, json, sys

root = Path(sys.argv[1])
j = lambda p: json.loads(p.read_bytes())


def frames(phase):
    buckets = {}
    prev = {}
    for line in (phase / "frames.jsonl").open():
        frame = json.loads(line)
        s = prev.get("carried")
        if s and "pos" in frame and prev["map"] == frame["map"]:
            b = buckets.setdefault(
                s, dict(ticks=0, run_ticks=0, m=0, climb_ticks=0, wall={}, maps=[])
            )
            b["ticks"] += 1
            if frame["map"] not in b["maps"]:
                b["maps"].append(frame["map"])
            b["m"] += math.dist(prev["pos"], frame["pos"])
            if frame["state"] in ("climb", "mantle"):
                b["climb_ticks"] += 1
                w = frame.get("wall")
                if w:
                    r = b["wall"].setdefault(w, [10000, -10000])
                    y = frame["pos"][1]
                    r[0] = min(r[0], y)
                    r[1] = max(r[1], y)
            if (
                frame.get("hold", {}).get("run")
                and frame["on_floor"]
                and frame["state"] == "ground"
                and math.hypot(*frame["vel"][::2]) > 4.1
            ):
                b["run_ticks"] += 1
        prev = frame
    return buckets


m = j(root / "manifest.json")
out = {
    "profile": root.name,
    "settings": {k: v for k, v in m.items() if k != "sha256"},
    "plan": m["sha256"]["plan.json"],
    "phases": [],
}
saved = None
for phase in sorted(root.glob("0*-*")):
    if not (phase / "result.json").exists():
        continue
    report = j(phase / "result.json")
    report.pop("last_frame")
    report.update(name=phase.name, stones=frames(phase), events=[])
    for line in (phase / "events.jsonl").open():
        e = json.loads(line)
        v = e["event"]
        d = e["data"]
        if v in ["save_check", "resume_check"]:
            match = (d == saved if saved else None) if v == "resume_check" else None
            if v == "save_check":
                saved = d
            d = dict(
                prayer=d["prayer"],
                stones=d["stones"],
                foxes=d["marks"]["found"],
                fog={id: len(row) for id, row in d["fog"].items()},
                same_as_last_save=match,
            )
        elif v == "after_action":
            d = {k: d[k] for k in ["id", "state", "carried", "stacked"]}
        elif v == "assert":
            d = {k: d[k] for k in ["facts", "pins", "stones"]}
        elif v not in ("fox_audit", "crossed", "failure"):
            continue
        report["events"].append(dict(map=e["map"], tick=e["tick"], event=v, data=d))
    out["phases"].append(report)
print(json.dumps(out, indent=2, ensure_ascii=False))
