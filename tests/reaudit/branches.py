"""Target the two S1 arena pads absent from the ten-route sample."""
import argparse
import json
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
from arenas import DOC, ROOT, geometry, measure, read, require

DRIVER = ROOT / "tests/spring/qa-travel"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--out", type=Path, help="External directory for new runs")
    source.add_argument("--runs", nargs=2, type=Path, metavar=("B", "C"))
    args = parser.parse_args()
    require(Path.cwd() == ROOT, "Run this command from the project root")
    survey = read(DOC/"space.json")
    first = read(DOC/"first.json")
    geometry_by_id = geometry(survey)
    qa = runpy.run_path(str(DRIVER/"review.py"))
    cases = {}
    for i, (target, plan) in enumerate([("b_a2","gate-left"), ("c_a3","reward-recovery-c")]):
        data = read(ROOT/f"tests/plans/{plan}.json")
        if i == 0:
            entry, = [s for s in data["runs"][0]["steps"] if s.get("id") == "b_f2"]
            entry["id"] = "b_f3"
        if args.out:
            require(not args.out.resolve().is_relative_to(ROOT), "Use an external output folder")
            args.out.mkdir(parents=True, exist_ok=True)
            with tempfile.TemporaryDirectory() as work:
                input_plan = Path(work)/"plan.json"
                input_plan.write_text(json.dumps(data))
                proc = subprocess.run([sys.executable, "-B", str(DRIVER/"play.py"), str(input_plan),
                    "--stage", "1", "--pad", "--tail", "--out", str(args.out)],
                    capture_output=True, text=True, timeout=1800, check=True)
                root = Path(proc.stdout.splitlines()[0])
        else:
            root = args.runs[i]
        require(data == read(root/"plan.json"), "Unexpected plan")
        r = qa["review"](root)
        require(r["project_sha256"] == first["project_sha256"] and r["engine"] == first["engine"]
                and r["stage"] == 1 and r["pad"] and not r["render"] and not r["partial"], "Wrong source")
        phase, = r["phases"]
        require(phase["mode"] == ("new","map")[i] and phase["boss_events"] == 1-i, "Wrong ending")
        record = measure(root/("000-"+phase["mode"]), geometry_by_id)
        require(record["arenas"][target]["inside_ticks"] > 0, "Missed "+target)
        cases[target] = dict(plan=plan, arrivals=phase["arrivals"], actions=phase["actions"],
                             ticks=phase["ticks"], gate=phase["gate"], **record)
    print(json.dumps(dict(runtime=survey["runtime"], cases=cases), ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
