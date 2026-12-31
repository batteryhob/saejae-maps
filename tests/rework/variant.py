"""이 사본을 저장소 밖에 그대로 얼리거나, 데이터의 몇 줄만 바꾼 비교용 사본을 만든다. 작업 중인 파일은 건드리지 않는다.

바꿀 것은 JSON 파일에 [{"file": "maps/e_data.gd", "old": "…", "new": "…"}]로 적는다. old는 한 번만 나와야 한다.

python3 -B tests/rework/variant.py --tests --out COPY
"""
import argparse
import json
from pathlib import Path
import shutil

from quick import clone

HERE = Path(__file__).resolve().parent


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--source', type=Path, default=HERE.parents[1])
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--edits', type=Path, help='없으면 그대로 얼린다')
    p.add_argument('--tests', action='store_true', help='시험 도구도 함께 복제한다')
    args = p.parse_args()
    out = args.out.resolve()
    if out.is_relative_to(HERE.parents[1]):
        raise SystemExit('사본은 저장소 밖에 둔다')
    if out.exists():
        shutil.rmtree(out)
    clone(args.source.resolve(), out, import_assets=False)
    if args.tests:
        shutil.copytree(args.source / 'tests', out / 'tests', ignore=shutil.ignore_patterns('__pycache__'))
        # Freeze the helper alongside the QA scripts from the same revision.
        helper = Path('.agents/skills/saejae-level-review/scripts/runtime_files.py')
        if (args.source / helper).is_file():
            (out / helper).parent.mkdir(parents=True)
            shutil.copyfile(args.source / helper, out / helper)
    for row in json.loads(args.edits.read_text()) if args.edits else []:
        file = out / row['file']
        text = file.read_text()
        if text.count(row['old']) != 1:
            raise SystemExit(f"{row['file']}: 바꿀 글이 {text.count(row['old'])}번 나온다\n{row['old'][:200]}")
        file.write_text(text.replace(row['old'], row['new']))
    print(out)


if __name__ == '__main__':
    main()
