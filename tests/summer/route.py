"""Join the three independently replayable controller plans into a new-game route."""
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent


def campaign():
    steps = []
    for field in "ghi":
        phase, = json.loads((HERE / field / "main.json").read_text())["runs"]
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
    json.dump(campaign(), sys.stdout, ensure_ascii=False, indent=2)
