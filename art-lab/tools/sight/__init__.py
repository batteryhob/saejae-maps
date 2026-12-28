"""Re-run the map handoff's camera contract independently of the art ledger.

reference.json records the clean game's 357 sight observations by target.
The 71 vertical sweeps were also checked against docs/final/camera.json.
Regenerate the reference only from a reviewed map handoff, never from art.
"""
import json
from pathlib import Path


HERE = Path(__file__).resolve().parent
REFERENCE = json.loads((HERE / "reference.json").read_text(encoding="utf-8"))


def _matches(value, expected):
    # Allow sub-millimetre physics rounding. Frames, colliders and flags are exact.
    if isinstance(expected, float):
        return type(value) in (float, int) and abs(value - expected) < 0.0001
    if type(value) is not type(expected):
        return False
    if isinstance(expected, dict):
        return value.keys() == expected.keys() and all(_matches(value[k], v) for k, v in expected.items())
    if isinstance(expected, list):
        return len(value) == len(expected) and all(_matches(a, b) for a, b in zip(value, expected))
    return value == expected


def compare(report, name):
    """Reject swapped or dropped targets, even when all aggregate counts agree."""
    expected = REFERENCE[name]
    if report.get("id") != name or report.get("observer_only") is not True:
        raise ValueError(f"{name}: wrong camera survey")
    seen, missed = 0, []
    checked = set()
    for row in report["records"]:
        key = row["label"]
        if key in checked or key not in expected:
            raise ValueError(f"{name}: duplicate or unknown sight target {key}")
        checked.add(key)
        if row.get("matched") is not True:
            raise ValueError(f"{key}: changed eye ray")
        ref = expected[key]
        for field in ref.keys() | {"vertical"}:
            if not _matches(row.get(field), ref.get(field)):
                raise ValueError(f"{key}: changed camera {field}: {row.get(field)} vs {ref.get(field)}")
        if row["desired"] == "see":
            seen += 1
            if row["in_frame"] and row["observer"]["clear"]:
                continue
            hits = [[r["first_tick"], action, r["first_pitch_deg"], r["longest"], key]
                    for action, r in row["vertical"].items() if r["first_tick"] > 0]
            if not hits:
                raise ValueError(f"{key}: hidden after both tilt sweeps")
            missed.append(min(hits))
    if checked != expected.keys():
        raise ValueError(f"{name}: missing sight targets {sorted(expected.keys() - checked)}")
    if report.get("mismatches") != 0:
        raise ValueError(f"{name}: camera contract failed")
    return dict(contract=len(checked), mismatches=0, see=seen, hide=len(checked) - seen,
                initial=seen - len(missed), extra=len(missed), unseen=0, slowest=max(missed, default=None))


def check(project, work, godot, name):
    """Run one external Godot probe with the standard prepare.godot runner."""
    if name not in REFERENCE:
        raise ValueError(f"Missing reviewed camera reference for {name}")
    work = Path(work).resolve()
    home = work / name
    home.mkdir(parents=True, exist_ok=True)
    report = work / f"{name}-sight.json"
    report.unlink(missing_ok=True)
    log = godot(project, home, "--disable-render-loop", "--fixed-fps", "60",
                "--script", HERE / "sweep.gd", "--", name, report,
                "--stage=1" if name in "abc" else "--stage=2")
    (work / f"{name}.log").write_text(log, encoding="utf-8")
    if not report.is_file():
        raise ValueError(f"{name}: missing camera report")
    return compare(json.loads(report.read_text(encoding="utf-8")), name)
