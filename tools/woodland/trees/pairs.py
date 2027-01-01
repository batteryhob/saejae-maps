"""look.gd로 찍은 두 폴더에서 이름이 같은 그림을 위아래로 붙인다. 위가 전, 아래가 후다.

python3 -B tools/woodland/trees/pairs.py 전 후 결과.jpg [--columns 8] [앞글자 …]
"""
import argparse
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('before', type=Path)
    parser.add_argument('after', type=Path)
    parser.add_argument('out', type=Path)
    parser.add_argument('starts', nargs='*', help='이 글자로 시작하는 그림만 붙인다')
    parser.add_argument('--columns', type=int, default=8)
    args = parser.parse_args()
    names = [f.name for f in sorted(args.before.glob('*.webp')) if (args.after / f.name).exists()
             and (not args.starts or f.name.startswith(tuple(args.starts)))]
    if not names:
        print('짝이 맞는 그림이 없다', file=sys.stderr)
        return 2
    wide, high = Image.open(args.before / names[0]).size
    rows = -(-len(names) // args.columns)
    sheet = Image.new('RGB', (args.columns * (wide + 4), rows * (2 * high + 10)), (120, 120, 140))
    font = ImageFont.load_default(18)
    for i, name in enumerate(names):
        x, y = i % args.columns * (wide + 4), i // args.columns * (2 * high + 10)
        for k, folder in enumerate((args.before, args.after)):
            sheet.paste(Image.open(folder / name).convert('RGB'), (x, y + k * (high + 2)))
        ImageDraw.Draw(sheet).text((x + 6, y + 4), name[:-5], (20, 20, 60), font=font)
    sheet.save(args.out, quality=88)
    print(f'{len(names)}쌍 {args.out}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
