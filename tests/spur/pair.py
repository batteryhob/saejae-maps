"""같은 입력을 두 지형에서 재생한 기록을 표본마다 견준다. 앞 폴더가 기준이다.

표본마다 몸의 자리 차이, 수관과 검사용 바위가 덮은 화면의 비율, 보인 자리의 수가 달라진 묶음을 적는다. 달라진 것이 없는 표본은 이름만 적는다.
'잃음'은 기준에서 보이던 묶음이 하나도 안 보이게 된 것, '줄어듦'은 일부가 남은 것이다.

python3 -B tests/spur/run.py tests/spur/pair.py ../work/spur/eyeE0/spur-e-wall ../work/spur/eyeE1/spur-e-wall --md
"""
import argparse
import json
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import eye  # noqa: E402
import run as shell  # noqa: E402


def compare(before, after):
    old, new = {s['tag']: s for s in before}, {s['tag']: s for s in after}
    rows = []
    for tag, a in old.items():
        b = new.get(tag)
        if b is None:
            rows.append(dict(tag=tag, missing=True))
            continue
        moved = math.dist(a['pos'], b['pos'])
        change = {k: (v[0], b['see'][k][0], v[2]) for k, v in a['see'].items() if v[0] != b['see'][k][0]}
        rows.append(dict(tag=tag, at=b['pos'], pitch=b['pitch'], yaw=b['yaw'], moved=round(moved, 2), arm=(a['arm'], b['arm']), veil=b.get('veil'), change=change,
                         lost=[k for k, v in change.items() if v[0] and not v[1]], less=[k for k, v in change.items() if v[0] > v[1] > 0], more=[k for k, v in change.items() if v[0] < v[1]]))
    return rows


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('before')
    p.add_argument('after')
    p.add_argument('--md', action='store_true', help='달라진 표본만 마크다운 표로 찍는다')
    p.add_argument('--json', type=Path)
    a = p.parse_args()
    shell.settle()
    watch = eye.load()
    rows = compare(eye.at(watch, a.before, None), eye.at(watch, a.after, None))
    if a.json:
        a.json.write_text(json.dumps(rows, ensure_ascii=False, indent=1) + '\n')
    if a.md:
        print('|표본|몸|수관|바위|잃음|줄어듦|늘어남|\n|---|---|---|---|---|---|---|')
    show = lambda r, key: ', '.join(f'{k} {r["change"][k][0]}→{r["change"][k][1]}/{r["change"][k][2]}' for k in r[key]) or '없음'
    for r in rows:
        if r.get('missing'):
            print(f"  {r['tag']}: 뒤 기록에 없음")
            continue
        v = r['veil'] or dict(crown=0, rock=0, body=0)
        if a.md:
            if r['change'] or v['crown'] > 0.05 or v['rock'] > 0.05:
                print(f"|{r['tag']}|({r['at'][0]:.1f}, {r['at'][1]:.1f}, {r['at'][2]:.1f})|{v['crown']:.0%}|{v['rock']:.0%}|{show(r, 'lost')}|{show(r, 'less')}|{show(r, 'more')}|")
            continue
        print(f"  {r['tag']:<18} 자리 차 {r['moved']:.2f} m 팔 {r['arm'][0]:.1f}→{r['arm'][1]:.1f} 수관 {v['crown']:.0%} 바위 {v['rock']:.0%} 몸 {v['body']:.0%}"
              + (f"  잃음 {show(r, 'lost')} | 줄어듦 {show(r, 'less')} | 늘어남 {show(r, 'more')}" if r['change'] else '  달라진 것 없음'))


if __name__ == '__main__':
    main()
