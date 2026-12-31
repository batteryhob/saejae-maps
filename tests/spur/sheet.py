"""재생에서 남긴 게임 화면을 같은 자로 나란히 놓는다. 화면은 다시 그리거나 고치지 않고 크기만 줄인다.

열은 재생 폴더, 줄은 표본 이름이다. 한 열에 표본이 없으면 빈 칸에 까닭을 적는다.
표본 이름을 열마다 다르게 쓰려면 '이름=이름'으로 적는다. 폴더를 하나만 주면 --wrap 열로 이어 놓는다.

python3 -B tests/spur/run.py tests/spur/sheet.py --title 제목 --out OUT.png --col 전=REPLAY --col 후=REPLAY \\
    --row dry_corner "골을 나온 모서리. 가는 쪽 기본 화면"
"""
import argparse
from pathlib import Path
import sys

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
from quick import face  # noqa: E402

INK, SOFT, PAPER, EDGE = (25, 25, 25), (102, 102, 102), (255, 255, 255), (194, 194, 194)


def find(folder, tag):
    found = sorted(Path(folder).glob(f'000-map/*-{tag}.png')) or sorted(Path(folder).glob(f'{tag}.png'))  # 뒤는 rework/view.py가 남긴 고정 자리 화면
    return found[0] if found else None


def break_text(draw, text, font, wide):
    lines, line = [], ''
    for word in text.split(' '):
        if line and draw.textlength(f'{line} {word}', font=font) > wide:
            lines.append(line)
            line = word
        else:
            line = f'{line} {word}'.strip()
    return lines + [line]


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--title', required=True)
    p.add_argument('--note', default='')
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--col', action='append', required=True, metavar='이름=폴더')
    p.add_argument('--row', action='append', nargs=2, required=True, metavar=('표본', '설명'))
    p.add_argument('--width', type=int, default=640)
    p.add_argument('--wrap', type=int, default=0, help='열이 하나일 때 한 줄에 놓을 칸의 수')
    a = p.parse_args()
    cols = [c.split('=', 1) for c in a.col]
    wide, tall, gap = a.width, round(a.width * 9 / 16), 16
    small, plain, bold = face(15), face(16), face(22, True)
    probe = ImageDraw.Draw(Image.new('RGB', (8, 8)))
    cells = []
    for tags, text in a.row:
        names = tags.split('=')
        for k, (name, folder) in enumerate(cols):
            cells.append((find(folder, names[k] if len(names) > 1 else names[0]), name, text, k))
    across = a.wrap or len(cols)
    lines = [cells[n:n + across] for n in range(0, len(cells), across)]
    page = gap + across * (wide + gap)
    notes = break_text(probe, a.note, plain, page - gap * 2) if a.note else []
    heads = [max(len(break_text(probe, f'{t}', plain, (wide if a.wrap or len(cols) == 1 else page - gap * 2))) for _, _, t, _ in line) for line in lines]
    high = 64 + len(notes) * 24 + sum(tall + 34 + 24 * n for n in heads) + gap
    im = Image.new('RGB', (page, high), PAPER)
    d = ImageDraw.Draw(im)
    d.text((gap, 14), a.title, font=bold, fill=INK)
    y = 52
    for text in notes:
        d.text((gap, y), text, font=plain, fill=SOFT)
        y += 24
    y += 6
    for line, count in zip(lines, heads):
        alone = a.wrap or len(cols) == 1
        if not alone:  # 전후를 견줄 때는 설명 한 줄이 두 칸을 함께 덮는다
            for n, text in enumerate(break_text(d, line[0][2], plain, page - gap * 2)):
                d.text((gap, y + n * 24), text, font=plain, fill=INK)
        for k, (path, name, text, _) in enumerate(line):
            x = gap + k * (wide + gap)
            if alone:
                for n, part in enumerate(break_text(d, text, plain, wide)):
                    d.text((x, y + n * 24), part, font=plain, fill=INK)
            top = y + count * 24
            if path:
                im.paste(Image.open(path).convert('RGB').resize((wide, tall), Image.LANCZOS), (x, top))
            else:
                d.text((x + wide / 2, top + tall / 2), '이 지형에는 없는 자리다', font=plain, fill=SOFT, anchor='mm')
            d.rectangle([x, top, x + wide - 1, top + tall - 1], outline=EDGE)
            if not alone:
                box = d.textbbox((x + 8, top + 8), name, font=small)
                d.rectangle([box[0] - 5, box[1] - 4, box[2] + 5, box[3] + 4], fill=PAPER)
                d.text((x + 8, top + 8), name, font=small, fill=INK)
        y += count * 24 + tall + 34
    a.out.parent.mkdir(parents=True, exist_ok=True)
    im.save(a.out)
    print(a.out, im.size)


if __name__ == '__main__':
    main()
