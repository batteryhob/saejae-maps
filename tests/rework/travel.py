"""2스테이지 이동 묶음(tests/spring/qa-travel/suite.py)을 끊긴 자리부터 이어 돌리고, 나뉜 결과를 하나로 맞춘다.

python3 -B tests/rework/travel.py --source COPY --out DIR
계획은 하나하나 원래 도구가 돌리고 판정한다. 여기서는 아직 통과도 실패도 적히지 않은 계획만 골라 넘기고,
모든 계획이 한 번씩, 같은 판과 같은 엔진으로 통과했는지 본다. 한 번 실패한 계획은 다시 돌려 덮지 않는다.
"""
import argparse
from collections import Counter
import json
from pathlib import Path
import subprocess
import sys

SUITE = Path(__file__).resolve().parents[1] / 'spring/qa-travel'
GROUPS = ('d', 'e', 'f', 'cross')


def read(out):
    books = [json.loads(path.read_text(encoding='utf-8')) for path in sorted(out.glob('saejae-s2-*/summary.json'))]
    return len(books), [row for book in books for row in book['passed']], [row for book in books for row in book['failed']]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--source', type=Path, required=True)
    p.add_argument('--out', type=Path, required=True)
    a = p.parse_args()
    out = a.out.resolve()
    plans = [(group, path.stem) for group in GROUPS for path in sorted((SUITE / 'plans' / group).glob('*.json'))]
    _, passed, failed = read(out)
    seen = {row['plan'] for row in passed + failed}
    print(f'{len(seen)} of {len(plans)} plans already have a result', flush=True)
    for group in GROUPS:
        left = [stem for name, stem in plans if name == group and f'{name}-{stem}' not in seen]
        if left:
            subprocess.run([sys.executable, '-B', str(SUITE / 'suite.py'), '--source', str(a.source), '--out', str(out), '--group', group,
                            *(part for stem in left for part in ('--only', stem))])
    runs, passed, failed = read(out)
    count = Counter(row['plan'] for row in passed)
    builds = sorted({(row['project_sha256'], row['engine']) for row in passed})
    whole = count == Counter(f'{group}-{stem}' for group, stem in plans) and not failed and len(builds) == 1
    book = dict(complete=whole, plans=len(plans), passed=len(passed), failed=failed, runs=runs, builds=builds)
    (out / 'travel.json').write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
    print(f'{len(passed)}/{len(plans)} passed in {runs} runs, {len(failed)} failed, {len(builds)} build', 'PASS' if whole else 'FAIL')
    raise SystemExit(not whole)


if __name__ == '__main__':
    main()
