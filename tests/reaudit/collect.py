"""Combine independent technical logs after successful execution. Never authorizes art."""
import json
from pathlib import Path
import sys

DOC = Path(__file__).resolve().parents[2] / "docs" / "reaudit"


def require(ok, msg):
    if not ok:
        raise ValueError(msg)


def load(path):
    return json.loads(path.read_text(encoding="utf-8"))


def collect(root):
    grid = load(DOC/"space.json")
    swap = load(root/"handoff/handoff.json")
    spring = root/"spring-ground"
    runs = load(spring/"runs.json")
    require(grid["inputs"] == swap["source_sha256"], "S1 snapshot mismatch")
    require(all(runs["snapshot_sha256"].get(k) == v for k,v in grid["inputs"].items()),
            "S2 snapshot mismatch")
    fields = {k:{} for k in "abcdef"}
    def lines(name):
        return (root/name).read_text(encoding="utf-8").splitlines()
    for name in ("network.py.log", "slope.log"):
        folder = Path(lines(name)[0])
        for path in sorted(folder.glob("*.jsonl")):
            mode, key = path.stem.split("-")
            rows = [json.loads(l) for l in path.read_text().splitlines()]
            require(rows and all(r["ok"] and not r["lost"] for r in rows), "Failed "+mode)
            require(path.stem+" "+str(len(rows))+" PASS" in lines(name), "Missing log "+mode)
            fields[key][mode] = dict(rows=len(rows), ids=sorted({r["id"] for r in rows}),
                air=[(r["id"], r.get("direction"),r["air"]) for r in rows if r.get("air")])
    for key in "abc":
        r = swap["fields"][key]
        require(len(set(r["trace_sha256"].values())) == 1 and len(r["trace_sha256"]) == 3,
                key+" swap changed")
        require(set(fields[key]) >= {"floor","joins","walls","tops"}, "Missing segments")
        require(set(r["yards"]) == set(grid["fields"][key]["arena_radii_m"]), "Missing arena")
        fields[key].update(traces=r["trace_sha256"], yards={k:{x:y[x] for x in
            ("samples","steep","blocked_above","max_slope")} for k,y in r["yards"].items()})
    for key in "def":
        require(runs["fields"][key] == {"ground":0,"audit":0,"art":0}, key+" incomplete")
        audit = load(spring/(key+"-coverage.json"))
        art = load(spring/(key+"-art/summary.json"))
        ground = load(spring/(key+"-ground/results.json"))
        require(art["ok"] and art["restored_sources"] and not art["differing_fields"], "Swap mismatch")
        require(all(a==b for a,b in audit["recorded_vs_expected"].values()), "Missing segment")
        require(not audit["missing"] and not audit["failed_runs"] and not audit["unlinked_geometry"],
                "Segment probe failure")
        require(all(v["ok"] and v["finished"] and not v["errors"] for v in ground.values()),
                "Incomplete ground run")
        fields[key] = {k:audit[k] for k in ("recorded_vs_expected", "rim_routes", "sample_warnings",
            "directional_checks", "join_ownership_review", "direct_obstacle_checks")}
        fields[key]["ground"] = {m:{k:r[k] for k in ("rows","air_ticks","metres","markers")}
                                  for m,r in ground.items()}
        fields[key]["replacement"] = {m:{k:v for k,v in art["runs"][m].items()
            if k not in ("args","elapsed","frame_stats")} for m in ("space","canopy")}
        fields[key]["untested_invalid"] = art["untested_invalid"]
    checks = lines("check.py.log")[1:]
    require(len(checks) == 7 and all(" PASS " in row for row in checks), "Unit run incomplete")
    contracts = [l for l in lines("run.py.log") if l.startswith(("TITLE ","STAGE_"))]
    require(len(contracts) == 4 and all("failures=0" in l for l in contracts[1:]), "Contract checks")
    return dict(runtime=grid["runtime"], fields=fields, units=checks, contracts=contracts,
                plan_inventory_only=lines("suite.py.log"))


if __name__ == "__main__":
    print(json.dumps(collect(Path(sys.argv[1])), indent=2, sort_keys=True, ensure_ascii=False))
