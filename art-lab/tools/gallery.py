"""Pack the fixed six-map study and D captures into a standalone review page."""
import argparse
import base64
import json
import shutil
import subprocess
from pathlib import Path

from entries import TICKS, compare, frames
from prepare import KIT, MAPS


def picture(path):
    header = path.read_bytes()[:24]
    if header[:8] != b"\x89PNG\r\n\x1a\n" or header[16:24] != (1280).to_bytes(4, "big") + (720).to_bytes(4, "big"):
        raise ValueError(f"Expected a 1280x720 Godot capture at {path}")
    command = shutil.which("magick") or shutil.which("convert")
    if not command:
        raise RuntimeError("ImageMagick with WebP support is required")
    image = subprocess.check_output([command, str(path), "-quality", "90", "-define", "webp:method=3", "webp:-"])
    if image[8:12] != b"WEBP":
        raise ValueError("Invalid WebP")
    return "data:image/webp;base64," + base64.b64encode(image).decode("ascii")


def camera(folder, names):
    data = json.loads((folder / "camera.json").read_text())
    if [v["row"][0] for v in data["views"]] != names or [q["id"] for q in data["quality"]] != names:
        raise ValueError("Unexpected D views")
    if any(q["brush"] or q["post_aa"] or q["msaa"] != 2 for q in data["quality"]):
        raise ValueError("Unexpected D camera effects")
    return data["views"], [q["fov"] for q in data["quality"]]


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("entries", type=Path, help="entries.py output")
    cli.add_argument("survey", type=Path, help="capture.py output")
    cli.add_argument("page", type=Path, help="New .html file")
    cli.add_argument("--prior-study", type=Path, help="Earlier study/ frames and logs for C, E and F")
    cli.add_argument("--prior-spring", type=Path, help="Earlier spring/ frames and camera.json")
    args = cli.parse_args()
    if args.page.suffix != ".html" or args.page.exists():
        raise ValueError("Choose a new .html file")
    raw, study = args.entries / "raw", args.entries / "study"
    compare(raw, study)
    if args.prior_study:
        for name in "cef":
            if frames(raw, name) != frames(args.prior_study, name):
                raise ValueError(f"Previous {name} has a different camera or actor")
    shots = {}
    for name in MAPS:
        folders = [raw, study]
        if args.prior_study and name in "cef":
            folders.append(args.prior_study)
        for tick in TICKS:
            key = f"{name}-{tick}"
            shots[key] = [picture(f / (key+".png")) for f in folders]
    names = [row[0] for row in json.loads((KIT / "qa/chosen.json").read_text())]
    folders = [args.survey / "raw", args.survey / "spring"]
    if args.prior_spring:
        folders.append(args.prior_spring)
    expected = camera(folders[0], names)
    if any(camera(f, names) != expected for f in folders[1:]):
        raise ValueError("Mismatched D game cameras")
    for key in names:
        shots[key] = [picture(f / (key+".png")) for f in folders]
    template = Path(__file__).with_suffix(".html").read_text(encoding="utf-8")
    page = template.replace("__DATA__", json.dumps(shots).replace("<", r"\u003c"))
    with args.page.open("x", encoding="utf-8") as file:
        file.write(page)
    print(f"{len(shots)} views, {sum(map(len, shots.values()))} images in {args.page}")


if __name__ == "__main__":
    main()
