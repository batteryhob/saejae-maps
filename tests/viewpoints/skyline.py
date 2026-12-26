"""Measure the fork landmark in the camera probe and independently in a matching play frame."""
import argparse
import hashlib
import json
from pathlib import Path
from PIL import Image


def measure(row, path, left, right, back_z):
    # Discard the closer rock curtain. Its projection intrudes from the left.
    samples = [v for v in row["profile"] if left <= v[0] <= right and v[4] <= back_z]
    if len(samples) < 20:
        raise ValueError("Too few surface hits")
    choices = []
    for i, mid in enumerate(samples):
        if i < 9 or len(samples) - i < 10:
            continue
        a = min(samples[:i], key=lambda v: v[1])
        b = min(samples[i + 1:], key=lambda v: v[1])
        width = min(mid[0]-a[0], b[0]-mid[0])
        depth = mid[1] - max(a[1], b[1])
        if width >= 8 and depth > 0:
            choices.append((depth, width, [a, mid, b]))
    gap, _, points = max(choices, default=(0, 0, []))
    result = {"gap_px": gap, "profile_points": points, "sample_count": len(samples)}
    if path:
        image = Image.open(path).convert("L")
        if image.size != (1280, 720):
            raise ValueError("Expected 1280x720")
        upper = []
        for x, *_ in points:
            sky = image.getpixel((x, 20))
            top = next((y for y in range(20, 480) if image.getpixel((x, y)) <= sky-10), None)
            if sky < 190 or top is None:
                raise ValueError("Unexpected sky or no edge in "+str(path))
            upper.append([x, top, sky])
        result.update(image_sha256=hashlib.sha256(path.read_bytes()).hexdigest(), upper=upper,
                      image_gap_px=upper[1][1] - max(upper[0][1], upper[2][1]) if upper else None)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("profile", type=Path)
    parser.add_argument("--play", type=Path, help="directory containing up.png from sight-c")
    parser.add_argument("--fork", type=Path, help="directory containing earlyup.png and look.png")
    parser.add_argument("--left", type=int, default=370)
    parser.add_argument("--right", type=int, default=610)
    parser.add_argument("--back-z", type=float, default=-185)
    args = parser.parse_args()
    rows = json.loads(args.profile.read_text(encoding="utf-8"))
    if not rows:
        raise ValueError("Missing viewpoints")
    metrics = {}
    for row in rows:
        name = row["id"]
        if not row["on_floor"] or abs(row["aspect"]-16/9) > .001 or row["drift_m"] >= .15:
            raise ValueError("Unstable view "+name)
        source = args.play if name == "up" else args.fork
        image = source/(name+".png") if source else None
        metrics[name] = measure(row, image, args.left, args.right, args.back_z)
    print(json.dumps(metrics, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
