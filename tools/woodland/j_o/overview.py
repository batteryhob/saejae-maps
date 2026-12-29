"""배치를 위에서 본 그림. 수종의 빛깔, 군락의 테두리, 길과 시선을 한 장에 겹친다. 게임 화면이 아니라 구성 검토용이다."""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import map_coordinates

INK = {"maple": (214, 48, 28), "gold": (246, 190, 30), "oak": (190, 112, 38), "zelkova": (226, 96, 46), "hornbeam": (232, 160, 70),
       "willow": (196, 200, 70), "pine": (22, 84, 52), "birch": (250, 250, 250), "cherry": (240, 150, 170)}
BARE = {"zelkova": (120, 72, 60), "hornbeam": (150, 100, 80)}
CROWN = {"maple": 5.3, "gold": 4.5, "oak": 5, "zelkova": 7, "hornbeam": 4.8, "willow": 5.5, "pine": 5.4, "birch": 3.2, "cherry": 5}
LOW = {"silver": (226, 214, 150), "grass": (120, 150, 80), "fern": (70, 130, 70), "clubmat": (60, 110, 60), "rockfern": (80, 140, 90),
       "flower": (250, 250, 250), "hosta": (90, 150, 90)}


def terrain(data, grid, scale):
    raw = np.fromfile(grid, "<f4")
    ox, oz, nx, nz, cell = raw[:5]
    height = raw[5:].reshape(int(nz), int(nx))
    bx, bz, bw, bh = data["bounds"]
    w, h = int(bw * scale), int(bh * scale)
    x = (bx + (np.arange(w) + .5) / scale - ox) / cell
    z = (bz + (np.arange(h) + .5) / scale - oz) / cell
    y = map_coordinates(height, np.meshgrid(z, x, indexing="ij"), order=1, mode="nearest")
    gz, gx = np.gradient(y, 1 / scale)
    light = np.clip((.8 - .45 * gx * -1 - .45 * gz) / np.sqrt(1 + gx * gx + gz * gz), .2, 1.2)
    return light, np.hypot(gx, gz)


def draw(data, grid, work, scale=2.4, winter=False, marks=True):
    light, slope = terrain(data, grid, scale)
    base = np.array([232, 236, 242]) if winter else np.array([206, 208, 170])
    rgb = base * light[..., None] * .86
    rgb[slope > 1.19] = rgb[slope > 1.19] * .74
    im = Image.fromarray(np.clip(rgb, 0, 255).astype("u1"))
    pen = ImageDraw.Draw(im, "RGBA")
    bx, bz = data["bounds"][:2]
    at = lambda x, z: ((x - bx) * scale, (z - bz) * scale)
    tint = {"trail": (176, 128, 66, 150), "gully": (120, 124, 150, 130), "stream": (90, 160, 220, 190), "shelf": (170, 110, 150, 130)}
    for row in data["floors"]:
        if "poly" in row:
            pen.polygon([at(p[0], p[1]) for p in row["poly"]], fill=(196, 160, 100, 140))
            continue
        for a, b in zip(row["pts"], row["pts"][1:]):
            pen.line([at(a[0], a[2]), at(b[0], b[2])], fill=tint.get(row["kind"], (176, 128, 66, 150)), width=max(2, int((a[3] + a[4]) * scale)))
    for row in data["links"]:
        pen.line([at(row["from"][0], row["from"][2]), at(row["to"][0], row["to"][2])], fill=(110, 50, 20, 255), width=max(2, int(row["w"] * scale)))
    for row in data["walls"]:
        pen.line([at(p[0], p[1]) for p in row["line"]], fill=(190, 20, 20, 255), width=3)
    for row in data["arenas"]:
        x, z = at(row["center"][0], row["center"][2])
        r = row["clear"] * scale
        pen.ellipse([x - r, z - r, x + r, z + r], outline=(230, 60, 30, 255), width=2)
    for row in data["solids"]:
        for a in row["at"]:
            x, z = at(a[0], a[2])
            r = max(row["size"][0], row["size"][2]) * .5 * scale
            pen.ellipse([x - r, z - r, x + r, z + r], fill=(20, 70, 40, 255) if row["kind"] == "pine" else (80, 80, 84, 255))
    siting = json.loads((work / "siting.json").read_text())
    edge = json.loads((work / "edge.json").read_text())
    for key, x, z, size, _ in siting["stones"]:
        X, Z = at(x, z)
        r = max(.8, .5 * size * scale)
        pen.ellipse([X - r, Z - r, X + r, Z + r], fill=(206, 30, 40, 255) if key == "berry" else (96, 92, 96, 220))
    for key, x, _, z, size, _ in edge["herbs"]:
        X, Z = at(x, z)
        r = .6 * size * scale
        pen.ellipse([X - r, Z - r, X + r, Z + r], fill=LOW.get(key.split("_")[0], (90, 140, 80)) + (230,))
    rows = [(r[0].split("_")[0], r[1], r[2], r[3]) for r in siting["trees"]] + [(r[0], r[1], r[2], r[3]) for r in edge["young"]]
    for kind, x, z, size in sorted(rows, key=lambda r: r[3]):
        X, Z = at(x, z)
        r = CROWN[kind] * size * scale
        ink = BARE.get(kind, INK[kind]) if winter else INK[kind]
        pen.ellipse([X - r, Z - r, X + r, Z + r], fill=ink + (120,), outline=(30, 24, 20, 200))
        pen.ellipse([X - 1.5, Z - 1.5, X + 1.5, Z + 1.5], fill=(20, 14, 10, 255))
    font = ImageFont.load_default()
    if marks:
        groups = json.loads((work / "groups.json").read_text())
        for name, wood, x, z, rx, rz, turn, count in groups["patches"]:
            if not name:
                continue
            t = np.linspace(0, 2 * np.pi, 48)
            a = np.radians(turn)
            u, v = rx * np.cos(t), rz * np.sin(t)
            pen.line([at(x + p * np.cos(a) - q * np.sin(a), z + p * np.sin(a) + q * np.cos(a)) for p, q in zip(u, v)],
                     fill=(40, 40, 200, 160) if wood != "open" else (255, 255, 255, 200), width=1)
            pen.text(at(x - 6, z), f"{wood} {count}", fill=(20, 20, 160, 255), font=font)
        for ax, az, bx2, bz2, r in groups["holds"]:
            pen.line([at(ax, az), at(bx2, bz2)], fill=(255, 0, 220, 160), width=max(2, int(2 * r * scale)))
    for row in data["beats"]:
        x, z = at(row["pos"][0], row["pos"][2])
        pen.ellipse([x - 4, z - 4, x + 4, z + 4], outline=(20, 40, 220, 255), width=2)
    for kind, a, b in data["_lines"]:
        if kind == "sight":
            pen.line([at(a[0], a[2]), at(b[0], b[2])], fill=(30, 60, 230, 120), width=1)
    for gx in range(int(bx // 50 * 50) + 50, int(bx + data["bounds"][2]), 50):
        pen.text((at(gx, bz)[0], 1), str(gx), fill=(0, 0, 0, 255), font=font)
    for gz in range(int(bz // 50 * 50) + 50, int(bz + data["bounds"][3]), 50):
        pen.text((1, at(bx, gz)[1]), str(gz), fill=(0, 0, 0, 255), font=font)
    return im


if __name__ == "__main__":
    base, work, out = map(Path, sys.argv[1:4])
    m = work.name
    data = json.loads((base / f"{m}.json").read_text())
    im = draw(data, base / f"{m}.grid", work, float(sys.argv[4]) if len(sys.argv) > 4 else 2.4, m in "mno")
    im.save(out)
    print(out, im.size)
