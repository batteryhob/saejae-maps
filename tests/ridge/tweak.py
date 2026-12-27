"""앞 비교 판의 편집본에서 몇 군데만 바꿔 다음 판의 편집본을 만든다. 맵은 건드리지 않는다.

편집본은 tests/rework/variant.py --edits가 읽는 [{"file", "old", "new"}]이고, 바꿀 것은 [["옛 글", "새 글"], ...]이다.
옛 글은 편집본의 new 전체에서 꼭 한 번 나와야 한다. 여러 번 나오거나 없으면 멈춘다.
"add"로 시작하는 줄 ["add", {"file", "old", "new"}]은 새 편집을 붙인다. ["drop", "글"]은 그 글이 든 편집을 뺀다.

python3 -B tests/ridge/run.py tests/ridge/tweak.py BASE.json SWAPS.json OUT.json
"""
import json
from pathlib import Path
import sys


def main():
    base, swaps, out = map(Path, sys.argv[1:4])
    rows = json.loads(base.read_text())
    for swap in json.loads(swaps.read_text()):
        if swap[0] == 'add':
            rows.append(swap[1])
            continue
        if swap[0] == 'drop':
            hits = [r for r in rows if swap[1] in r['new']]
            if len(hits) != 1:
                raise SystemExit(f'{len(hits)}번 나온다: {swap[1][:80]}')
            rows.remove(hits[0])
            continue
        old, new = swap
        count = sum(r['new'].count(old) for r in rows)
        if count != 1:
            raise SystemExit(f'{count}번 나온다: {old[:80]}')
        for r in rows:
            r['new'] = r['new'].replace(old, new)
    out.write_text(json.dumps(rows, ensure_ascii=False, indent=1) + '\n')
    print(out, len(rows))


if __name__ == '__main__':
    main()
