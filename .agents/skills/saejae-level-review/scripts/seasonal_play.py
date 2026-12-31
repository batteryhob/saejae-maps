"""Compare genuine nine.gd walks and measure.gd motion captures, not art style."""
import argparse
import hashlib
import json
from pathlib import Path
import re


GROUPS = ("abc", "def", "ghi", "jkl", "mno")
MOTION = "".join(GROUPS)
BUILDINGS = ("grotto", "gwan", "hongye", "jeongja", "seokdeung", "seonghwang")
SHOT = re.compile(r"^NINE (\S+) .*?floor=(\d+) distance=([\d.]+) at=\(([^)]+)\) instances=")


def require(ok, detail):
    if not ok:
        raise ValueError(detail)


def lines(log):
    data = log.read_text(encoding="utf-8").splitlines()
    require(not any(re.match(r"^(?:SCRIPT |SHADER )?ERROR:", ln) for ln in data), f"errors in {log}")
    return data


def png(path, size):
    from PIL import Image, ImageStat
    with Image.open(path) as src:
        require(src.format == "PNG" and src.size == size, f"invalid PNG {path}")
        src.verify()
    with Image.open(path) as src:
        rgb = src.convert("RGB")
    # Guard broken/flat frames. This does not distinguish weather or judge composition.
    thumb = rgb.resize((160, 90))
    require(ImageStat.Stat(thumb.convert("L")).stddev[0] >= 5 and
            thumb.getcolors(499) is None, f"blank or near-solid frame {path}")
    return hashlib.sha256(rgb.tobytes()).hexdigest()


def sources(root):
    """Fingerprint a clean runtime copy. Ignore generated imports, UID sidecars and caches."""
    sha = hashlib.sha256()
    # Keep the old section order for comparison captures made before buildings.
    parts = ("art", "main.tscn", "maps", "src", "fonts", "project.godot")
    if (root/"art/a/a_cave.tscn").is_file() or any((root/name).exists() for name in BUILDINGS):
        parts += ("pieces", *BUILDINGS)
    elif (root/"pieces").is_dir():
        parts += ("pieces",)
    for part in parts:
        p = root/part
        require(p.exists(), f"missing runtime section {p}")
        paths = sorted(p.rglob("*")) if p.is_dir() else [p]
        for f in paths:
            # Godot extracts embedded GLB pigments as <model>_<material>.jpg on import.
            if (part in BUILDINGS and f.suffix == ".jpg"
                    and f.stem.partition("_")[2] in ("Giwa", "Granite", "Pine", "Maru", "Celadon")
                    and f.with_name(f.stem.split("_", 1)[0] + ".glb").is_file()):
                continue
            if f.is_file() and f.suffix not in (".uid", ".import"):
                sha.update(f.relative_to(root).as_posix().encode() + b"\0")
                sha.update(hashlib.sha256(f.read_bytes()).digest())
    return sha.hexdigest()


def stamp(destination, runtime):
    value = sources(runtime)
    path = destination/"sources.sha256"
    if path.exists():
        require(path.read_text().strip() == value, f"stale source stamp {path}")
    else:
        with path.open("x") as f:
            f.write(value + "\n")


def walks(folder, groups=GROUPS):
    result = {}
    for group in groups:
        log = lines(folder / (group+".log"))
        expect = set(group)
        # A partial recheck (e.g. H or DK) still visits the second route of each map.
        expect.update(k + "-forest" for k in group if k in "ghi")
        expect.update(k + "-high" for k in group if k in "jklmno")
        require(log.count(f"NINE {group} failures=0") == 1, f"incomplete nine.gd run {group}")
        for line in log:
            match = SHOT.match(line)
            if not match:
                continue
            tag, floor, distance, foot = match.groups()
            require(tag in expect, f"unexpected or repeated walk {tag}")
            expect.remove(tag)
            require(int(floor) == 120 and 2 < float(distance) < 6, f"invalid walk {tag}")
            result[tag] = dict(ticks=int(floor), distance=float(distance),
                               foot=[float(v) for v in foot.split(",")],
                               capture=png(folder / (tag+".png"), (1280, 720)))
        require(not expect, f"missing walks {expect}")
    return result


def motion(root, field):
    name = field+"-walk"
    directory = root / field
    log = lines(root / (field+".log"))
    prefix = f"END {name} "
    records = [json.loads(s[len(prefix):]) for s in log if s.startswith(prefix)]
    require(len(records) == 1, f"missing/repeated run {name}")
    count, frames, distance, floor, ticks = records[0][:5]
    require(count == 15 and floor == ticks == 60 and 2 < distance < 6, f"movement {name}")
    track = [json.loads(s) for s in (directory/(name+".jsonl")).read_text().splitlines()]
    require([r[0] for r in track] == list(range(count)) and all(r[6] for r in track),
            f"missing/off-ground frame {name}")
    images = sorted(directory.glob(name+"-*.png"))
    require(frames >= 6 and frames <= count and
            [p.name for p in images] == [f"{name}-{i:03}.png" for i in range(frames)],
            f"non-contiguous motion frames {name}")
    hashes = [png(p, (768, 432)) for p in images]
    require(len(set(hashes)) == frames, f"repeated motion frame {name}")
    steps = json.loads((directory / (name+".steps")).read_bytes())
    require(steps and sorted(steps) == steps, f"missing or out-of-order steps {name}")
    return track, steps, hashes


def compare(before, after, groups=GROUPS):
    left, right = [walks(q, groups) for q in (before, after)]
    for tag in left:
        a, b = left[tag], right[tag]
        require(a["foot"] == b["foot"] and a["distance"] == b["distance"], f"walk changed {tag}")
        b["same_image"] = a["capture"] == b["capture"]
    return right


def review(root, before, after):
    digest = {}
    for when, source in [("before", before), ("after", after)]:
        digest[when] = sources(source)
        for kind in ("screens", "motion"):
            path = root/kind/when/"sources.sha256"
            require(path.read_text().strip() == digest[when], f"wrong source for {path}")
    require(digest["before"] != digest["after"], "same version for both captures")
    paths = compare(root/"screens/before", root/"screens/after")
    moves = {}
    for m in MOTION:
        a, b = [motion(root/"motion"/v, m) for v in ("before", "after")]
        require(a[:2] == b[:2], f"player, camera, contact or footsteps changed {m}")
        require(len(b[2]) == 15, f"incomplete motion capture {m}")
        moves[m] = dict(samples=len(b[0]), step_times=b[1], recorded=len(b[2]),
                        same_images=[i for i, (x, y) in enumerate(zip(a[2], b[2])) if x == y])
    return dict(runtime_sha256=digest, walks=paths, motion=moves,
                weather_and_style="requires visual inspection")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--stamp", type=Path, help="stamp an individual capture directory for this project")
    parser.add_argument("--before", type=Path)
    parser.add_argument("--after", type=Path)
    args = parser.parse_args()
    try:
        if args.stamp:
            stamp(args.folder, args.stamp)
        elif args.before and args.after:
            print(json.dumps(review(args.folder, args.before, args.after), indent=2, allow_nan=False))
        else:
            parser.error("provide --stamp or both --before and --after")
    except (OSError, ValueError, IndexError, TypeError) as error:
        parser.error(str(error))
