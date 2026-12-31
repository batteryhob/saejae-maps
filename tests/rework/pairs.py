"""이미 찍은 화면을 전후로 짝지어 한 장에 놓는다. 왼쪽이 전, 오른쪽이 후다. 화면은 새로 찍지 않고 손대지도 않는다.

python3 -B tests/rework/pairs.py --title "E 겹굽이벼랑" --out docs/rework/e-play.png --pair "설명" 전.png 후.png [--new "설명" 후.png ...]
--new는 기준판에서 닿을 수 없던 자리다. 짝이 없으므로 아래에 모아 두 장씩 놓는다. 전후의 자리가 다르면 설명에 적는다.
"""
import argparse
from pathlib import Path

from PIL import Image, ImageDraw

from quick import face

INK, GRAY, PAPER = 30, 95, 247


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--title', default='')
    p.add_argument('--pair', nargs=3, action='append', default=[], metavar=('TEXT', 'BEFORE', 'AFTER'))
    p.add_argument('--new', nargs=2, action='append', default=[], metavar=('TEXT', 'AFTER'))
    p.add_argument('--cell', type=int, nargs=2, default=[800, 450])
    a = p.parse_args()
    wide, tall = a.cell
    gap, line, head = 16, 38, 84 if a.title else 12
    lone = (len(a.new) + 1) // 2
    page = Image.new('L', (gap * 3 + wide * 2, head + (tall + line + gap) * (len(a.pair) + lone) + (50 if lone else 0)), PAPER)
    d = ImageDraw.Draw(page)

    def put(name, x, y):
        if not Path(name).is_file():
            raise SystemExit(f'없는 화면: {name}')
        page.paste(Image.open(name).convert('L').resize((wide, tall), Image.LANCZOS), (x, y))
    if a.title:
        d.text((gap, 30), f'{a.title}   플레이 시점 전후', fill=INK, font=face(28, True), anchor='lm')
        d.text((gap, 64), '왼쪽이 전(c999ca3), 오른쪽이 후. 따로 적지 않으면 같은 자리, 같은 방위, 같은 부앙에서 게임의 뒤쪽 카메라로 찍었다.', fill=GRAY, font=face(16), anchor='lm')
    y = head
    for text, *files in a.pair:
        d.text((gap, y + line / 2), text, fill=INK, font=face(18, True), anchor='lm')
        for n, name in enumerate(files):
            put(name, gap + n * (wide + gap), y + line)
        y += line + tall + gap
    if lone:
        d.line([gap, y + 8, gap * 2 + wide * 2, y + 8], fill=170)
        d.text((gap, y + 30), '새로 난 자리. 기준판에서는 걸어 닿을 수 없어 짝이 없다', fill=GRAY, font=face(18), anchor='lm')
        y += 50
    for n, (text, name) in enumerate(a.new):
        x = gap + n % 2 * (wide + gap)
        d.text((x, y + line / 2), text, fill=INK, font=face(18, True), anchor='lm')
        put(name, x, y + line)
        if n % 2:
            y += line + tall + gap
    a.out.parent.mkdir(parents=True, exist_ok=True)
    page.save(a.out, optimize=True)
    print(a.out, page.size, a.out.stat().st_size)


if __name__ == '__main__':
    main()
