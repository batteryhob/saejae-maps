"""Compare old and candidate camera_sweep + on_site observations, preserving authored beat IDs."""

import argparse
import json
from pathlib import Path
import math

FOCUS = {"g_b2-g_fox", "g_b3-g_fox1", "g_b7-g_artisan", "g_b11-g_f7", "i_b6-i_w2"}
LIFT = {"h_b8-h_w4_p1", "h_b10-h_w2_p1"}


def load(p):
    return json.loads(p.read_bytes())


def inspect(root, control):
    held = []
    summary = {}
    seen = set()
    for field in "ghi":
        name = f"{field}-sight.json"
        old = load(control / name)["records"]
        new = load(root / name)["records"]
        onsite = load(root / f"{field}-camera.json")
        current = {row["label"]: row for row in new}
        if len(current) != len(new) or set(current) != {r["label"] for r in old}:
            raise ValueError(f"{field} changed the sample set")
        details = {}
        for prev in old:
            key = prev["label"]
            row = current[key]
            if any(row[k] != prev[k] for k in ("desired", "target", "from")):
                raise ValueError(f"{key} changed beat, target ID or intent")
            drift = math.dist(prev["to"], row["to"])
            if math.dist(prev["to"][::2], row["to"][::2]) > 0.001:
                held.append([key, "target moved horizontally"])
            if not row["matched"]:
                held.append([key, "contract"])
            if prev["desired"] == "hide" and key not in onsite:
                continue
            probe = onsite[key]
            if probe["from"] != prev["from"] or probe["to"] != prev["to"]:
                raise ValueError(f"{key} must replay original coordinates")
            samples = probe["views"]
            if key in FOCUS | LIFT:
                seen.add(key)
                if [v["offset"] for v in samples] != [0, 12, -12]:
                    raise ValueError(f"{key} missing headings")
            if prev["desired"] == "see" and not probe["old_point_eye"]["clear"]:
                held.append([key, "original ray"])
            for view in samples:
                if not view["floor"]:
                    held.append([key, "not grounded"])
                if prev["desired"] == "see":
                    if not view["eye"]["clear"]:
                        held.append([key, "settled eye", view["offset"]])
                    visible = view["default"]["visible"] or view.get("up_tick", -1) > 0
                    if not visible:
                        held.append([key, "camera", view["offset"]])
                if "tail" in view:
                    tail = view["tail"]
                    if tail["samples"] != 21 or tail["state"] != "hidden":
                        raise ValueError(f"{key} invalid fox state")
                    if (tail["framed"] > 0) != (prev["desired"] == "see"):
                        held.append([key, "tail", view["offset"], tail["framed"]])
            details[key] = dict(
                drift_m=round(drift, 4),
                gap_before=prev["contract"]["gap"],
                gap_after=row["contract"]["gap"],
                headings=[v["offset"] for v in samples],
                default=[v["default"]["visible"] for v in samples],
                first_up_tick=[v.get("up_tick") for v in samples],
                framed_tail=[v["tail"]["framed"] for v in samples if "tail" in v],
            )
        summary[field] = dict(
            samples=len(old), mismatches=sum(not r["matched"] for r in new), views=details
        )
    if seen != FOCUS | LIFT:
        raise ValueError("Missing controls")
    return {"fields": summary, "review": held}


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("out", type=Path)
    p.add_argument(
        "--control", type=Path, default=Path(__file__).resolve().parents[2] / "docs/summer/qa"
    )
    args = p.parse_args()
    result = inspect(args.out, args.control)
    print(json.dumps(result, indent=2))
    raise SystemExit(int(bool(result["review"])))
