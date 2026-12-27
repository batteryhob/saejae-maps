"""검수자의 입력을 재생해 얻은 카메라에서, 어느 길과 벽이 화면에 얼마나 드는지 전후로 센다.

tests/reaudit/cameras의 지정 표적은 기준판에 있던 몇 지점이라 새로 열린 길을 세지 않는다. 그래서 같은 화면을 4화소 간격으로 훑어
걸을 수 있는 바닥의 이름마다 화소를 센다. 두 사본은 저마다 재생에서 게임이 정한 자세를 쓴다. 지도를 펼친 화면은 뺀다.
화소는 화면에 드는 넓이일 뿐 사람이 알아본다는 뜻이 아니다. 입력 계획이 달라진 장면(lipcam.py)에는 same_input이 false로 남는다.

python3 -B tests/rework/seen.py --before 기준사본 촬영 [촬영 ...] --after 후보사본 촬영 [촬영 ...] --out docs/rework/seen.json
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from quick import clone

HERE = Path(__file__).resolve().parent
TELL = 800  # 이보다 적게 달라진 바닥은 화면에 찍지 않는다. 기록에는 모두 남긴다


def poses(folders):
    """{맵: {장면: (자세, 입력 계획의 해시)}}. 실제 재생에서 게임이 정한 것만 쓴다."""
    out, runtimes = {}, set()
    for folder in folders:
        report = json.loads((folder / 'report.json').read_text())
        if report['errors']:
            raise SystemExit(f'{folder}: 재생이 끝나지 않았다')
        runtimes.add(report['runtime'])
        for field, group in report['fields'].items():
            for run in group['runs'].values():
                for v in run['views']:
                    if not v.get('full'):
                        out.setdefault(field, {})[v['label']] = dict(label=v['label'], origin=v['origin'], basis=v['basis'], fov=v['fov']), run['plan']
    if len(runtimes) != 1:
        raise SystemExit('촬영마다 게임이 다르다')
    return out, runtimes.pop()


def sweep(source, field, rows):
    with tempfile.TemporaryDirectory(prefix='rework-seen-') as name:
        root = Path(name)
        clone(source, root / 'game')
        shutil.copyfile(HERE / 'seen.gd', root / 'seen.gd')
        (root / 'views.json').write_text(json.dumps(dict(field=field, views=rows, out=str(root / 'seen.json'))))
        env = dict(os.environ, VISION_CONFIG=str(root / 'views.json'), HOME=str(root / 'home'))
        for kind in ('DATA', 'CACHE', 'CONFIG'):
            env[f'XDG_{kind}_HOME'] = str(root / 'home' / kind.lower())
        (root / 'home').mkdir()
        run = subprocess.run(['godot', '--headless', '--path', str(root / 'game'), '--fixed-fps', '60', '--script', str(root / 'seen.gd')],
                             env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=1800)
        bad = [line for line in run.stdout.splitlines() if 'ERROR' in line]
        if run.returncode or bad:
            raise SystemExit('\n'.join(bad[:10]) or run.stdout[-1500:])
        return json.loads((root / 'seen.json').read_text())


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for name in ('--before', '--after'):
        p.add_argument(name, type=Path, nargs='+', required=True, metavar='사본 촬영')
    p.add_argument('--out', type=Path, required=True)
    a = p.parse_args()
    (was, baseline), (now, candidate) = poses(a.before[1:]), poses(a.after[1:])
    result = {}
    for field in sorted(now):
        labels = [k for k in now[field] if k in was[field]]
        old = sweep(a.before[0].resolve(), field, [was[field][k][0] for k in labels])
        new = sweep(a.after[0].resolve(), field, [now[field][k][0] for k in labels])
        result[field] = {}
        for label in labels:
            x, y = old[label], new[label]
            result[field][label] = dict(same_input=was[field][label][1] == now[field][label][1], before=x, after=y)
            size = {k: (x.get(k, {}).get('pixels', 0), y.get(k, {}).get('pixels', 0)) for k in x.keys() | y.keys()}
            moved = sorted((k for k, (m, n) in size.items() if abs(n - m) >= TELL), key=lambda k: size[k][0] - size[k][1])
            print(f'{label:<20}', '  '.join(f'{k} {size[k][0]:,}→{size[k][1]:,}' for k in moved) or '-', flush=True)
    a.out.parent.mkdir(parents=True, exist_ok=True)
    a.out.write_text(json.dumps(dict(baseline=baseline, candidate=candidate, step=4, frame=[1280, 720], fields=result), ensure_ascii=False,
                                separators=(',', ':')) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
