"""Audit matched views.gd camera setups. The ray test covers solid terrain only."""
import argparse
import json
from pathlib import Path

from seasonal_play import MOTION, lines, png, require, sources


def read(path):
    return json.loads(path.read_bytes())


def check(field, plan, capture):
    tag = plan["id"]
    require(capture["id"] == tag and capture["field"] == field, f"wrong camera {tag}")
    require(capture["on_floor"] and 0 <= capture["drift_m"] < 0.1, f"feet {tag}")
    for i, key in enumerate("xyz"):
        if key in plan:
            require(abs(plan[key] - capture["requested"][i]) < 0.001, f"position {tag}")
    for key in ("yaw_deg", "pitch_deg"):
        require(abs((plan[key]-capture[key]+180) % 360-180) < 0.001, f"angle {tag}")
    require([q["id"] for q in capture["targets"]] == plan.get("targets", []), f"targets {tag}")
    for t in capture["targets"]:
        require(t["in_frame"] and t["clear"], f"terrain blocks {t['id']} at {tag}")


def inspect(root, cases, when, field):
    d = root/(field+"-"+when)
    plan = read(cases/(field+".json"))
    rows = read(d/(field+"-views.json"))
    log = [json.loads(s[5:]) for s in lines(d/"screen.log") if s.startswith("VIEW ")]
    require(rows == log and len(plan) == len(rows) > 0, f"incomplete views {d}")
    result = {}
    for spec, row in zip(plan, rows):
        check(field, spec, row)
        name = spec["id"]
        require(name not in result, f"duplicate camera {name}")
        result[name] = (row, png(d/(name+".png"), (1280, 720)))
    return result


def compare_views(root, cases, original, current_runtime):
    versions = {"before": sources(original), "after": sources(current_runtime)}
    require(versions["before"] != versions["after"], "same version for both captures")
    for when, sha in versions.items():
        require((root/when/"sources.sha256").read_text().strip() == sha, f"wrong source {when}")
    result = {}
    for field in MOTION:
        before, after = [inspect(root, cases, group, field) for group in ("before", "after")]
        for name, (view, image) in before.items():
            current, digest = after[name]
            require(view == current, f"camera, pose or target geometry changed {name}")
            require(name not in result, f"duplicate view {name}")
            result[name] = dict(camera_record=view, same_image=image == digest,
                                before=image, after=digest)
    return dict(runtime_sha256=versions, views=result)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("fixed", type=Path)
    parser.add_argument("--before", type=Path, required=True)
    parser.add_argument("--after", type=Path, required=True)
    parser.add_argument("--cases", type=Path, default=Path("docs/seasons/cases"))
    args = parser.parse_args()
    print(json.dumps(compare_views(args.fixed, args.cases, args.before, args.after), indent=2, allow_nan=False))
