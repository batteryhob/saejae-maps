"""Recheck the frozen six-field QA evidence. Success means HOLD reproduced."""
import argparse
import json
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
DOC = ROOT / "docs" / "reaudit"
SKILL = ROOT / ".agents" / "skills" / "saejae-level-review" / "scripts"
sys.path.insert(0, str(SKILL))
from stage import files, fingerprint, RUNTIME, sha, evidence
from experience import metrics, BASE


def require(ok, why):
    if not ok:
        raise ValueError(why)


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--grid", action="store_true", help="Also resample all six maps with Godot")
    args = parser.parse_args()
    require(Path.cwd() == ROOT, "Run this command from the project root")
    frozen = read(DOC/"evidence.json")
    for path, digest in frozen["files"].items():
        require(sha(ROOT/path) == digest, "Changed evidence or tool "+path)
    runtime = fingerprint(files(RUNTIME))
    grid, probes, approach = (read(DOC/(k+".json")) for k in ("space", "technical", "arenas"))
    require(runtime == grid["runtime"] == probes["runtime"] == approach["runtime"] == frozen["runtime"],
            "Re-measure the changed build")
    baseline = read(BASE)
    require(baseline["runtime"] == runtime and set(grid["fields"]) == set(probes["fields"])
            == set(approach["geometry"]) == set("abcdef"), "Missing maps or baseline")
    first, second = read(DOC/"first.json"), read(DOC/"second.json")
    require(first["project_sha256"] == second["project_sha256"], "Different travel builds")
    cross = read(DOC.parent/"spring/travel/cross.json")["verified"]
    expected = first["cases"] | {n:second["cases"][n] for n in ("first-main","first-walk")}
    expected.update({n:cross[n]["phases"][0] for n in ("reverse","stack-0","stack-3")})
    require(set(expected) == set(approach["cases"]) and len(expected) == 10, "Incomplete journeys")
    for name, run in approach["cases"].items():
        require(all(run[tag] == expected[name][tag] for tag in ("frames_sha256","events_sha256")),
                "Different events "+name)
        maps = "abc" if name in first["cases"] else "def"
        require(set(run["arenas"]) == {a for k in maps for a in approach["geometry"][k]},
                "Incomplete arena coverage "+name)
    branches = read(DOC/"branches.json")
    require(branches["runtime"] == runtime and set(branches["cases"]) == {"b_a2","c_a3"},
            "Missing targeted runs")
    entered = {a for run in list(approach["cases"].values()) + list(branches["cases"].values())
               for a, record in run["arenas"].items() if record["inside_ticks"] > 0}
    require(entered == {a for row in approach["geometry"].values() for a in row},
            "Missed a reserved arena")
    for k, row in grid["fields"].items():
        require(baseline["fields"][k] == metrics(row), k+" different baseline")
        require(set(approach["geometry"][k]) == set(row["arena_radii_m"]), k+" arena geometry")
    for stage, keys in [(1,"abc"),(2,"def")]:
        path = DOC.parent/"evidence"/f"stage{stage}-review.json"
        spec = read(path)
        require(not path.with_suffix(".lock.json").exists(), "Unexpected seal")
        require(runtime == spec["runtime"] and spec["stage"] == stage and spec["unverified"]
                and spec["playtest"] == "unmeasured", "Wrong decision scope")
        require([r["id"] for r in spec["fields"]] == list(keys), "Incomplete stage")
        for group in [r["gates"] for r in spec["fields"]]+[spec["common"]]:
            for tag, gate in group.items():
                require(gate["observation"] and gate["evidence"]
                        and all((ROOT/v).is_file() for v in gate["evidence"]), "Missing proof for "+tag)
            for tag in (("space","exploration","pacing") if "space" in group else ("progression","first_play")):
                require(group[tag]["verdict"] == "hold", "Premature pass on "+tag)
        try:
            evidence(spec)
        except ValueError:
            pass
        else:
            raise ValueError("Held ledger unexpectedly accepted")
        p = subprocess.run([sys.executable, "-B", str(SKILL/"stage.py"), "status", str(path)],
                           text=True, capture_output=True, timeout=110)
        require(p.returncode == 2 and "ART HOLD" in p.stdout, p.stderr or p.stdout)
        print(f"Stage {stage} {keys} ART HOLD")
    if args.grid:
        subprocess.run([sys.executable, "-B", "tests/reaudit/space/run.py", "--check",
                        str(DOC/"space.json")], check=True, timeout=600)
    print("Reproduced held review evidence. No art authorization.")


if __name__ == "__main__":
    main()
