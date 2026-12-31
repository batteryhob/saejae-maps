"""Read-only aggregation. Pass path to six completed --pad replays, one run folder per plan."""

from pathlib import Path
import json, sys, re, hashlib

root = Path(sys.argv[1])
load = lambda p: json.loads(p.read_text())
audit = dict(profiles={}, incomplete=[], mismatches=[], maps={}, sources={})
def require(ok, description):
    if not ok:
        audit["mismatches"].append(description)


def span(data):
    return [round(min(data), 5), round(max(data), 5)] if data else []


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


for d in sorted(root.glob("*")):
    if not (d / "manifest.json").exists():
        continue
    if not (d / "results.json").exists():
        audit["incomplete"].append(d.name)
        continue
    manifest = load(d / "manifest.json")
    hashes = {k: v for k, v in manifest["sha256"].items() if k.startswith("project/")}
    digest = hashlib.sha256(json.dumps(hashes, sort_keys=True).encode()).hexdigest()
    audit["sources"][digest] = {
        k: v
        for k, v in hashes.items()
        if re.search("maps/[ghi]_data.gd|/player.gd|/marker.gd", k)
    }
    require(
        all(sha(d / k) == v for k, v in manifest["sha256"].items()),
        d.name + " frozen files diverged",
    )
    require(
        manifest["pad"] and manifest["stage"] == 3 and not manifest["partial"],
        d.name + " run options",
    )
    result = load(d / "results.json")[0]
    profile = audit["profiles"][d.name] = {
        "engine": manifest["godot"],
        "ticks": result["ticks"],
        "status": result["error"],
        "plan_hash": manifest["sha256"]["plan.json"],
        "events_hash": sha(d / "000-map/events.jsonl"),
    }
    require(
        not result["error"] and not result["engine_error"] and result["engine_exit"] == 0,
        d.name + ": " + result["error"],
    )
    events = [json.loads(line) for line in (d / "000-map/events.jsonl").open()]
    m = load(d / "plan.json")["runs"][0]["map"]
    area = audit["maps"].setdefault(m, {})
    for event in events:
        t = event["event"]
        c = event["data"]
        if t not in ("evasion", "exit_roundtrip", "clearing", "observe"):
            continue
        name = c.get("arena") or m + "_a" + c["id"][-1]
        row = area.setdefault(
            name, dict(sites=[], dodges=[], exits=[], visits=[], source=d.name)
        )
        if t == "clearing":
            row["sites"].append(c)
        if t == "evasion":
            row["dodges"].append(c)
        if t == "exit_roundtrip":
            row["exits"].append(c)
        if t == "observe":
            row["visits"].append(c["id"])
require(len(audit["sources"]) == 1, "one project fingerprint required")
require(len(audit["profiles"]) == 6, "six profiles required")
for m, n in zip("ghi", [4, 5, 3]):
    area = audit["maps"].get(m, {})
    for i in range(1, n + 1):
        name = m + "_a" + str(i)
        if name not in area:
            audit["incomplete"].append(name)
            continue
        r = area[name]
        require(len(r["sites"]) == 1, name + " needs one field audit")
        for site in r["sites"]:
            require(site["meters"] <= 8.5 and len(site["site"]) == 3, name + " missing candidate anchor")
            require(site["id"] in r["visits"], name + " original walk missed feature")
        ev = r["dodges"]
        require([d["index"] for d in ev] == list(range(16)), name + " dodge coverage")
        require(
            all(d["end_state"] == "ground" and d["advance"] > 0 for d in ev),
            name + " dodge stalled",
        )
        src = (root / r["source"] / ("project/maps/" + m + "_data.gd")).read_text()
        expected_exits = json.loads(re.search('"id": "' + name + r'".*?"exits": (\[.*?\])', src)[1])
        exits = r["exits"]
        require([d["exit"] for d in exits] == expected_exits, name + " exits")
        require(all(d["beyond"] > 0 for d in exits), name + " did not pass clear radius")
        require(
            all(d["returned"] and d["air"] == 0 and d["walls"] == 0 for d in exits + ev),
            name + " ground/wall/return",
        )
        r["summary"] = {
            "ticks": sum(d["end"] - d["start"] for d in exits + ev),
            "air": sum(d["air"] for d in exits + ev),
            "walls": sum(d["walls"] for d in exits + ev),
            "dodge_m": span([d["meters"] for d in ev]),
            "beyond_m": span([d["beyond"] for d in exits]),
            "exit_id_diff": [d for d in exits if d["exit"] != d["floor"]],
        }
rows = [r for m in audit["maps"].values() for r in m.values()]
audit["totals"] = {
    k: sum(len(r[k]) for r in rows) for k in ["sites", "dodges", "exits", "visits"]
}
audit["totals"].update({k: sum(r["summary"][k] for r in rows) for k in ["ticks", "air", "walls"]})
audit["movement"] = dict(
    dodge_m=span([d["meters"] for r in rows for d in r["dodges"]]),
    advance_m=span([d["advance"] for r in rows for d in r["dodges"]]),
    outside_clear_m=span([e["beyond"] for r in rows for e in r["exits"]]),
    exit_slope_deg=span([e["slope"] for r in rows for e in r["exits"]]),
    overlap_at_turn=[(d["exit"], d["floor"]) for r in rows for d in r["summary"]["exit_id_diff"]],
)
audit["pass"] = not audit["incomplete"] and not audit["mismatches"]
print(json.dumps(audit, ensure_ascii=False, indent=2))
sys.exit(0 if audit["pass"] else 1)
