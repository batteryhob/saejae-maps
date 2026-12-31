"""막아 둔 자리를 몸으로 넘어 본다. 시작 자리에서 정한 쪽으로 무작위로 달리고 뛰고 구르기를 되풀이한다(leap.gd).

--cases에 지정한 JSON의 한 항목은 다음과 같다.
  past    [nx, nz, d]. nx·x + nz·z가 d를 넘으면 넘은 것이다
  aim     달리는 쪽(시점과 같은 각도), spread 그 좌우로 흔드는 폭
  scan    [x0, z0, x1, z1, 간격]. 땅과 바위의 윗면을 훑어 넘는 데 필요한 가장 낮은 고개를 잰다
넘은 시도가 하나라도 있으면 종료값이 1이다. 넘지 못했다는 것은 이 시도 안에서만이다. 시도의 수와 자리를 함께 적는다.

python3 -B tests/river/run.py tests/river/leap.py --cases tests/river/leaps/d.json --source . --out OUT.json
python3 -B tests/river/leap.py --cases tests/summer/recovery/i-outlet.json --source GAME --out OUT.json
"""
import argparse
import heapq
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
from quick import clone  # noqa: E402

FLAT = math.tan(math.radians(40))


def saddle(scan, past):
    """시작 쪽 가장자리에서 넘은 쪽 가장자리까지 가는 길 가운데 가장 높은 곳이 가장 낮은 길. (고개 높이, 자리, 거기 닿기 전 6 m 안에서 설 수 있는 가장 높은 자리)"""
    x0, z0, x1, z1, step = scan['scan']
    w, h, ys = scan['wide'], scan['tall'], [y if y is not None else 1e9 for y in scan['ys']]
    side = [past[0] * (x0 + (n % w) * step) + past[1] * (z0 + (n // w) * step) for n in range(w * h)]
    first = min(side) + step
    queue, seen = [], {}
    for n in range(w * h):
        if side[n] <= first:
            heapq.heappush(queue, (ys[n], n, -1))
    last = None
    while queue:
        top, n, came = heapq.heappop(queue)
        if n in seen:
            continue
        seen[n] = came
        if side[n] > past[2]:
            last = n
            break
        for i in (-1, 0, 1):
            for j in (-1, 0, 1):
                a, b = n % w + i, n // w + j
                if (i or j) and 0 <= a < w and 0 <= b < h and b * w + a not in seen:
                    heapq.heappush(queue, (max(top, ys[b * w + a]), b * w + a, n))
    way, n = [], last
    while n >= 0:
        way.append(n)
        n = seen[n]
    high = max(way, key=lambda n: ys[n])
    before = way[::-1][:way[::-1].index(high)]

    def slope(n):
        a, b = n % w, n // w
        if not (0 < a < w - 1 and 0 < b < h - 1):
            return 9.0
        return math.hypot(ys[n + 1] - ys[n - 1], ys[n + w] - ys[n - w]) / (2 * step)
    near = [n for n in range(w * h) if side[n] < side[high] and math.hypot(n % w - high % w, n // w - high // w) * step <= 6.0 and slope(n) <= FLAT and ys[n] < ys[high]]
    stand = max(near, key=lambda n: ys[n]) if near else None

    def spot(n):
        return [round(x0 + (n % w) * step, 1), round(ys[n], 2), round(z0 + (n // w) * step, 1)]
    return dict(pass_at=spot(high), stand=spot(stand) if stand is not None else None, rise=round(ys[high] - ys[stand], 2) if stand is not None else None, steps=len(before))


def run(source, job, timeout):
    with tempfile.TemporaryDirectory(prefix='river-leap-') as name:
        root = Path(name)
        clone(source, root / 'game')
        path = root / 'job.json'
        path.write_text(json.dumps(job))
        env = dict(os.environ, HOME=str(root / 'home'), XDG_DATA_HOME=str(root / 'home/data'), XDG_CACHE_HOME=str(root / 'home/cache'),
                   XDG_CONFIG_HOME=str(root / 'home/config'), LEAP=str(path))
        (root / 'home').mkdir()
        done = subprocess.run(['godot', '--headless', '--fixed-fps', '60', '--path', str(root / 'game'), '--script', str(HERE / 'leap.gd'), '--',
                               '--stage=' + ('1' if job['map'] in 'abc' else '2')], env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
        if done.returncode or 'LEAP_DONE' not in done.stdout or 'ERROR' in done.stdout:
            raise SystemExit(done.stdout[-3000:])
        return [json.loads(line) for line in Path(str(path) + '.out').read_text().splitlines()]


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--cases', type=Path, required=True)
    p.add_argument('--only', nargs='+', default=[])
    p.add_argument('--source', type=Path, default=HERE.parents[1])
    p.add_argument('--trials', type=int, help='목록에 적은 시도 수를 바꾼다')
    p.add_argument('--timeout', type=int, default=3000)
    p.add_argument('--out', type=Path, required=True)
    a = p.parse_args()
    book, bad = {}, 0
    for name, job in json.loads(a.cases.read_text()).items():
        if a.only and name not in a.only:
            continue
        job = dict(job, trials=a.trials or job['trials'])
        rows = run(a.source.resolve(), job, a.timeout)
        scans = [r for r in rows if 'scan' in r]
        rows = [r for r in rows if 'trial' in r]
        through = [r for r in rows if r['passed']]
        bad += bool(through)
        book[name] = dict(job=job, trials=len(rows), passed=len(through), farthest=round(max(r['best'] for r in rows), 2), highest=round(max(r['top'] for r in rows), 2),
                          saddle=saddle(scans[0], job['past']) if scans else None, through=through[:20])
        r = book[name]
        print(f"{name}: {r['trials']}번 가운데 {r['passed']}번 넘음. 가장 멀리 {r['farthest']} (선 {job['past'][2]}), 가장 높이 {r['highest']}, 고개 {r['saddle']}")
        for t in through[:6]:
            path = ' '.join(f'({q[0]},{q[1]},{q[2]}){"" if q[3] else "*"}' for q in t['trail'][::3])
            print(f"   시도 {t['trial']} {t['from']} {t['ticks']}틱: {path}")
    a.out.parent.mkdir(parents=True, exist_ok=True)
    a.out.write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n')
    raise SystemExit(1 if bad else 0)


if __name__ == '__main__':
    main()
