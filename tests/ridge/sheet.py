#!/usr/bin/env python3
"""이미지를 한 장으로 모은다. 원본은 읽기만 하고 결과는 --out 에만 쓴다.

python3 -B tests/ridge/sheet.py --out OUT.jpg --cols 3 --width 640 --names 제목,제목 그림...
"""
import argparse
import pathlib
import sys

try:
    from PIL import Image, ImageDraw, ImageFont
except ImportError:
    sys.exit("Pillow가 필요하다")


def font(size):
    for path in ("fonts/NanumGothic-Bold.ttf",):
        if pathlib.Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def main():
    ask = argparse.ArgumentParser()
    ask.add_argument("images", nargs="+")
    ask.add_argument("--out", required=True)
    ask.add_argument("--cols", type=int, default=3)
    ask.add_argument("--width", type=int, default=640)
    ask.add_argument("--names", default="", help="쉼표로 나눈 제목. 비우면 파일 이름")
    ask.add_argument("--crop", default="", help="x0,y0,x1,y1 (원본 화소)")
    ask.add_argument("--quality", type=int, default=88)
    got = ask.parse_args()
    names = [n for n in got.names.split(",")] if got.names else []
    crop = tuple(int(v) for v in got.crop.split(",")) if got.crop else None
    cells = []
    for i, name in enumerate(got.images):
        path = pathlib.Path(name)
        picture = Image.open(path).convert("RGB")
        if crop:
            picture = picture.crop(crop)
        high = round(picture.height * got.width / picture.width)
        picture = picture.resize((got.width, high), Image.LANCZOS)
        title = names[i] if i < len(names) else "/".join(path.parts[-2:])
        cells.append((title, picture))
    bar = 26
    high = max(p.height for _, p in cells) + bar
    rows = -(-len(cells) // got.cols)
    sheet = Image.new("RGB", (got.cols * got.width, rows * high), (18, 20, 22))
    draw = ImageDraw.Draw(sheet)
    face = font(16)
    for i, (title, picture) in enumerate(cells):
        x, y = (i % got.cols) * got.width, (i // got.cols) * high
        sheet.paste(picture, (x, y + bar))
        draw.text((x + 6, y + 4), title, fill=(240, 240, 235), font=face)
    out = pathlib.Path(got.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out, quality=got.quality)
    print(out, sheet.size)


if __name__ == "__main__":
    main()
