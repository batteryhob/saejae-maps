"""같은 입력을 두 번 재생한 기록이 어디에서 얼마나 갈라지는지 찍는다. tests/skin_check.py의 바이트 대조가 어긋났을 때 쓴다.

python3 -B tests/rework/trace_diff.py 기록A 기록B
"""
from pathlib import Path
import argparse
import json


def flat(value, key=""):
    if isinstance(value, dict):
        for k, v in value.items():
            yield from flat(v, f"{key}.{k}" if key else k)
    elif isinstance(value, list):
        for i, v in enumerate(value):
            yield from flat(v, f"{key}[{i}]")
    else:
        yield key, value


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("a", type=Path)
    parser.add_argument("b", type=Path)
    opts = parser.parse_args()
    one = (opts.a / "frames.jsonl").read_text().splitlines()
    two = (opts.b / "frames.jsonl").read_text().splitlines()
    print("lines", len(one), len(two))
    first, apart, worst, keys = None, 0, {}, set()
    for i, (x, y) in enumerate(zip(one, two)):
        if x == y:
            continue
        apart += 1
        a, b = dict(flat(json.loads(x))), dict(flat(json.loads(y)))
        for k in a.keys() | b.keys():
            if a.get(k) == b.get(k):
                continue
            keys.add(k)
            if first is None:
                first = i
                print("first difference at line", i, {k: (a.get(k), b.get(k)) for k in a if a.get(k) != b.get(k)})
            if isinstance(a.get(k), (int, float)) and isinstance(b.get(k), (int, float)):
                gap = abs(a[k] - b[k])
                if gap > worst.get(k, (0,))[0]:
                    worst[k] = (gap, i, a[k], b[k])
    print("different lines", apart)
    for k in sorted(keys):
        print(k, worst.get(k, "not a number"))
    same = (opts.a / "result.json").read_text() == (opts.b / "result.json").read_text()
    print("result.json", "same" if same else "differs")


if __name__ == "__main__":
    main()
