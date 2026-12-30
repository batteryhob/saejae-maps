"""Summarize panorama.gd terrain sweeps as a Markdown table of candidate sites."""
import argparse
import json
import math
from pathlib import Path


def width(columns, step, field, minimum=1):
    """Longest uninterrupted arc, including sectors crossing north."""
    run = longest = 0
    for col in columns + columns:
        run = run + step if col[field] >= minimum else 0
        longest = max(longest, run)
    return min(360, longest)


def validate(data, key, sites):
    pose = data["pose"]
    if data["map"] != key or len(pose) != 5 or not all(map(math.isfinite, pose)) or pose[4] <= 0:
        raise ValueError(f"{key}: invalid map or pose")
    if sites is not None and sites[key]["pose"] != pose:
        raise ValueError(f"{key}: pose differs from the requested sites file")
    cols = data["columns"]
    step = data["step_deg"]
    span = data["best"]["fan_deg"]
    low, high = data["pitch_min_deg"], data["pitch_max_deg"]
    if not (0 < step <= span <= 360 and 360 % step == span % step == 0
            and low < 0 < high and low % step == high % step == 0):
        raise ValueError(f"{key}: invalid angular grid")
    heights = (high - low) // step + 1
    if len(cols) * step != 360 or data["best"]["samples"] != heights * (span // step):
        raise ValueError(f"{key}: incomplete sweep")
    for index, col in enumerate(cols):
        counts = [col[field] for field in ("sky", "mid", "far", "valley", "open")]
        if not (col["yaw"] == (index * step + 180) % 360 - 180
                and all(type(n) is int and n >= 0 for n in counts)
                and max(col["far"], col["valley"]) <= col["mid"] <= heights - col["sky"]
                and col["valley"] <= -low // step and col["open"] <= 1
                and all(math.isfinite(col[f]) and col[f] >= 0 for f in ("depth", "rise", "drop"))):
            raise ValueError(f"{key}: invalid sample at column {index}")
    for field, attr in (("open", "open_horizon_deg"), ("mid", "visible_60m_deg"),
                        ("far", "visible_140m_deg"), ("valley", "valley_deg")):
        if width(cols, step, field) != data[attr]:
            raise ValueError(f"{key}: inconsistent {attr}")


def valley(data):
    """Favor downhill views over high ridges, then center the view and prefer depth."""
    cols = data["columns"]
    step = data["step_deg"]
    count = data["best"]["fan_deg"] // step
    circle = cols + cols

    def score(fan):
        central = fan[count // 3:2 * count // 3]
        yaw = (fan[0]["yaw"] + (count - 1) * step / 2 + 180) % 360 - 180
        return (sum(c["valley"] for c in fan), sum(c["valley"] for c in central),
                sum(c["far"] for c in fan), yaw)

    fan = max((circle[i:i + count] for i in range(len(cols))), key=score)
    hits, _, _, yaw = score(fan)
    if not hits:
        return ["—", 0, "—", "—"]
    return [f"{yaw:+g}", hits, round(max(c["depth"] for c in fan)),
            round(max(c["drop"] for c in fan))]


def table(folder, maps, sites):
    if not maps or len(set(maps)) != len(maps) or any(k not in "abcdefghijklmno" for k in maps):
        raise ValueError("Provide unique lowercase map IDs from a to o")
    lines = ["|맵|기준점 X, Y, Z (m)|수평°|중경°|원경°|하향 ≥1개 (°)|하향 ≥2개 (°)|계곡 방향°|광선 수|거리 m|낙차 m|",
             "|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|"]
    for key in maps:
        data = json.loads((folder / f"{key}.json").read_bytes())
        validate(data, key, sites)
        origin = ", ".join(str(x) for x in data["pose"][:3])
        row = [key.upper(), origin, data["open_horizon_deg"], data["visible_60m_deg"],
               data["visible_140m_deg"], data["valley_deg"],
               width(data["columns"], data["step_deg"], "valley", 2), *valley(data)]
        lines.append("|" + "|".join(map(str, row)) + "|")
    return "\n".join(lines)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="panorama.gd output directory")
    parser.add_argument("--maps", default="abcdefghijklmno", help="expected map IDs, e.g. fg")
    parser.add_argument("--sites", type=Path, help="check the measured poses against this sites file")
    args = parser.parse_args()
    try:
        expected = json.loads(args.sites.read_bytes()) if args.sites else None
        print(table(args.folder, args.maps, expected))
    except (OSError, KeyError, TypeError, ValueError, OverflowError) as error:
        parser.exit(1, f"Invalid panorama results: {error}\n")
