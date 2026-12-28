"""Join the three independently replayable controller plans into a new-game route."""
import argparse
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent


def campaign(walk_hi=False):
    steps = []
    for field in "ghi":
        path = "walk.json" if walk_hi and field in "hi" else "main.json"
        phase, = json.loads((HERE / field / path).read_text())["runs"]
        if phase["map"] != field or phase["entry"] != dict(g="start", h="GH", i="HI")[field]:
            raise ValueError(f"{field} has an unexpected entry")
        steps.extend(phase["steps"])
        if field in "gh":
            portal = "GH" if field == "g" else "HI"
            steps.append({"op": "portal", "id": portal, "to": portal[-1].lower()})
    if steps[-1] != {"op": "gate", "expect": "shut"}:
        raise ValueError("The isolated I replay must also test rejection when G or H is missing")
    steps[-1]["expect"] = "open"
    steps.append({"op": "hold", "ticks": 30, "sample": "finish",
                  "want": {"map": "i", "boss": 1, "stacked": 0, "carried": "",
                           "marks": {"taken": ["g_trace", "h_trace", "i_trace"]}}})
    return {"runs": [{"start": "new", "quest_only": True, "no_prayer": True,
                      "portals": ["g>GH>h", "h>HI>i"], "steps": steps}]}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--walk-hi", action="store_true", help="Follow the dry walking routes in H and I")
    json.dump(campaign(parser.parse_args().walk_hi), sys.stdout, ensure_ascii=False, indent=2)
