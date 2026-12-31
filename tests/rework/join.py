"""이미 있는 그림을 제목과 함께 한 장에 나란히 놓는다."""
import argparse
from pathlib import Path

from view import sheet


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--cell', type=int, nargs=2, default=(800, 450))
    p.add_argument('images', nargs='+', help='제목=파일 또는 파일')
    a = p.parse_args()
    rows = []
    for text in a.images:
        title, _, file = text.rpartition('=')
        rows.append((title or Path(file).stem, Path(file)))
    a.out.parent.mkdir(parents=True, exist_ok=True)
    sheet(rows, a.out, tuple(a.cell))
    print(a.out)


if __name__ == '__main__':
    main()
