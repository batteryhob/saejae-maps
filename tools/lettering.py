"""Render only the game inscriptions. Use the original local TTFs documented in gwan/README.md."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile

from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parents[1]
YI = "0d39e0ed7e8e68e039d053851c35a7158aeac48296673382eee01123ebd0a42e"
YEON = "49ac2a11009f5f58307d377911eb45d210cf4c1d379d9eca38fb4cdad5491ef6"


def source(path, digest):
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError(f"{path}: check the font edition before rebuilding")
    return TTFont(path)


def names(script, constant):
    prefix = f"const {constant} := "
    return json.loads(next(s[len(prefix):] for s in (ROOT / script).read_text().splitlines() if s.startswith(prefix)))


def letter(font, char, x, baseline, size):
    """Align the optical center of each glyph, retaining the original baseline and stroke contrast."""
    key = font.getBestCmap()[ord(char)]
    glyph = font["glyf"][key]
    pen = SVGPathPen(font.getGlyphSet())
    glyph.draw(pen, font["glyf"])
    scale = size / font["head"].unitsPerEm
    left = x - scale * (glyph.xMin + glyph.xMax) / 2
    return f'<path transform="translate({left:g} {baseline}) scale({scale} -{scale})" d="{pen.getCommands()}"/>'


def plaques(font):
    titles = names("gwan/signboard.gd", "NAMES")
    if len(titles) != 4 or any(len(title) != 3 for title in titles.values()):
        raise ValueError("Check signboard.gdshaderinc row count and plaque spacing")
    for row, title in enumerate(titles.values()):
        for slot, char in enumerate(title):
            yield letter(font, char, 161 + slot * 319, row * 320 + 249, 290)


def guides(font):
    # Cell positions match Timber.label. Only digits and the unit are assembled in Godot.
    destinations = names("waymark/timber.gd", "DESTINATIONS")
    if len(destinations) != 5 or any(len(title) > 5 for title in destinations):
        raise ValueError("Check Timber.label atlas layout")
    for row, title in enumerate(destinations):
        for slot, char in enumerate(title):
            yield letter(font, char, 108 + slot * 200, row * 256 + 194, 227)
    for n in range(10):
        yield letter(font, str(n), 75 + (n % 6) * 150, 1280 + (n // 6) * 256 + 208, 236)
    yield letter(font, ".", 630, 1536 + 208, 242)
    yield letter(font, "리", 758, 1536 + 194, 216)


def render(out, width, height, paths):
    with tempfile.TemporaryDirectory() as work:
        svg = Path(work) / "sheet.svg"
        svg.write_text(f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}">'
                       '<rect width="100%" height="100%"/><g fill="white">' + "".join(paths) + '</g></svg>')
        subprocess.run(["inkscape", str(svg), "--export-png-color-mode=Gray_8",
                        "--export-filename=" + str(ROOT / out)], check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("yi_sun_shin_bold", type=Path)
    parser.add_argument("yeon_sung", type=Path)
    args = parser.parse_args()
    title_font = source(args.yi_sun_shin_bold, YI)
    route_font = source(args.yeon_sung, YEON)
    render("art/shared/inscriptions.png", 960, 1280, plaques(title_font))
    render("waymark/glyphs.png", 1024, 1792, guides(route_font))
