"""Read-only comparison of QA reports and Godot frame buffers. No image edits."""

import hashlib, json, sys
from pathlib import Path
from PIL import Image

QA = Path(__file__).resolve().parent
run = Path(sys.argv[1]).resolve()


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def load(p):
    return json.loads(p.read_text())


report = load(run / "report.json")
assert sha(run / "sha256.json") == report["manifest"]
assert all(sha(run / "game" / p) == v for p, v in load(run / "sha256.json").items())
assert all(sha(QA / p) == v for p, v in report["scripts"].items())
assert not (run / "game" / "art").exists(), "Overlays still mounted"
for fid, arms in report["fields"].items():
    assert set(arms.keys()) == {"plain", "water", "ground", "both", "swap", "restored"}, (
        fid + " incomplete"
    )
    orig = arms["plain"]
    img = {}
    for mode, data in arms.items():
        if mode in ["plain", "water", "restored"]:
            p = run / fid / (mode + ".png")
            assert sha(p) == data["png_sha256"]
            with Image.open(p) as raw:
                img[mode] = (
                    raw.get_flattened_data()
                    if hasattr(raw, "get_flattened_data")
                    else list(raw.getdata())
                )
    assert len(img["plain"]) == len(img["water"]) == len(img["restored"])
    differences = {
        mode: sum(a != b for a, b in zip(img["plain"], img[mode])) for mode in ("water", "restored")
    }
    detail = load(run / fid / "plain.json")
    print(
        fid,
        "pieces",
        orig["pieces"],
        "swapped",
        len(detail["selected"]),
        "ticks",
        orig["ticks"],
        "digests",
        len(set(d["sha256"] for d in arms.values())),
        "water counts",
        [v["water"]["count"] for v in arms.values()],
        "inactive body checks",
        sum(len(v["stray_bodies"]) for v in arms.values()),
        "changed pixels",
        differences,
        "/",
        len(img["plain"]),
    )
    print(
        "  cases",
        detail["cases"],
        "states",
        {k: v for k, v in detail["events"].items() if len(v) > 1},
    )
    if differences["restored"]:
        report["issues"].append([fid, "restored", "nonzero pixel difference"])
    if [
        arms[m]["water"]["count"] for m in ("plain", "water", "ground", "both", "swap", "restored")
    ] != [1, 1, 0, 0, 1, 1]:
        report["issues"].append([fid, "water", "unexpected surface count"])
print(
    "seconds",
    round(sum(d["seconds"] for arms in report["fields"].values() for d in arms.values()), 1),
)
print("issues", report["issues"])
sys.exit(1 if report["issues"] else 0)
