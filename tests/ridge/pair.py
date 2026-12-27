"""같은 자리의 화면을 판마다 한 줄씩 나란히 놓는다. 그림은 줄이기만 하고 고치지 않는다.

../river/tests/river/pair.py에서 가져왔다.

python3 -B tests/ridge/run.py tests/ridge/pair.py --out OUT.jpg --column "공개 기준=DIR" --column "이번 수정=DIR" --row "ford-after=첫 여울을 건넌 뒤" ...
"""
import argparse
import json
from pathlib import Path
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rework'))
from quick import face  # noqa: E402


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--column', action='append', required=True, metavar='이름=폴더')
    p.add_argument('--row', action='append', required=True, metavar='그림=설명')
    p.add_argument('--title', default='')
    p.add_argument('--note', default='')
    p.add_argument('--wide', type=int, default=640)
    p.add_argument('--map', default='d')
    a = p.parse_args()
    columns = [c.split('=', 1) for c in a.column]
    rows = [r.split('=', 1) for r in a.row]
    w, h, gap = a.wide, round(a.wide * 9 / 16), 10
    head = 34 + (26 if a.title else 0) + (22 if a.note else 0)
    page = Image.new('RGB', (gap + len(columns) * (w + gap), head + len(rows) * (h + 30) + gap), (255, 255, 255))
    d = ImageDraw.Draw(page)
    y = 8
    if a.title:
        d.text((gap, y), a.title, fill=(25, 25, 25), font=face(18, True))
        y += 28
    if a.note:
        d.text((gap, y), a.note, fill=(102, 102, 102), font=face(13))
        y += 22
    book = {}
    for k, (name, folder) in enumerate(columns):
        d.text((gap + k * (w + gap), y), name, fill=(25, 25, 25), font=face(15, True))
        listing = Path(folder) / f'{a.map}-views.json'
        book[name] = {r['id']: r for r in json.loads(listing.read_text())} if listing.is_file() else {}
    y = head
    for key, text in rows:
        for k, (name, folder) in enumerate(columns):
            x, file = gap + k * (w + gap), Path(folder) / f'{key}.png'
            r = book[name].get(key)
            tag = f"{text}. 발 ({r['player'][0]:.1f}, {r['player'][1]:.1f}, {r['player'][2]:.1f}) 방향 {r['yaw_deg']:.0f}°" if r else text
            d.text((x, y + 5), tag, fill=(60, 60, 60), font=face(13))
            if file.is_file():
                page.paste(Image.open(file).convert('RGB').resize((w, h), Image.LANCZOS), (x, y + 26))
        y += h + 30
    a.out.parent.mkdir(parents=True, exist_ok=True)
    page.save(a.out, quality=86)
    print(a.out, page.size)


if __name__ == '__main__':
    main()
