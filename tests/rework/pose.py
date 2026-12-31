"""재생 기록에 남은 카메라 자세를 그대로 써서 여러 사본을 나란히 찍는다.

자세는 tests/reaudit/cameras가 실제 패드 재생에서 얻은 값이다. 이 도구는 캐릭터와 HUD를 숨기고 카메라만 놓는
같은 폴더의 fixed.gd를 쓴다. 지형과 돌출부만 달라졌을 때 화면의 차이를 재는 데 쓰고, 주행 증거로는 쓰지 않는다.

--ledge를 주면 mark.gd가 광선으로 그 턱의 화소를 가려낸다. 차지한 넓이와 바로 바깥 12화소와의 밝기 차이를 적고,
같은 화면에 윤곽을 그린 사진을 따로 남긴다. 숫자는 보이는 크기와 대비일 뿐 사람이 알아본다는 뜻이 아니다.
--pick은 고른 화소가 월드의 어디인지, --see는 지정한 물체가 화면 어디에 놓이고 무엇에 가리는지 적는다.
"""
import argparse
import gzip
import json
from math import asin, atan2, degrees
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

import numpy as np
from PIL import Image

from quick import clone
from view import Screen, sheet

HERE = Path(__file__).resolve().parent
KIT = HERE.parent / 'reaudit/cameras'
RECORD = HERE.parents[1] / 'docs/reaudit/fieldwork/views.json.gz'


def poses(path):
    """{label: 자세}. 검수 폴더의 report.json이나 압축된 카메라 기록에서 찾는다."""
    if path.is_dir():
        path = path / 'report.json'
    raw = gzip.decompress(path.read_bytes()) if path.suffix == '.gz' else path.read_bytes()
    found = {}

    def walk(node):
        if isinstance(node, dict):
            if {'origin', 'basis', 'fov', 'label'} <= set(node):
                found.setdefault(node['label'], node)
            for value in node.values():
                walk(value)
        elif isinstance(node, list):
            for value in node:
                walk(value)
    walk(json.loads(raw))
    return found


def run(source, field, rows, out, display, ledges=(), picks=(), see=(), shot=True):
    """사본 하나를 열어 찍고 잰다. 자세는 모두 rows에 적힌 그대로다."""
    out.mkdir(parents=True, exist_ok=True)
    said = []
    with tempfile.TemporaryDirectory(prefix='rework-pose-') as name:
        root = Path(name)
        clone(source, root / 'game')
        for f in (KIT / 'fixed.gd', KIT / 'probe.gd', HERE / 'mark.gd', HERE / 'pick.gd'):
            shutil.copyfile(f, root / f.name)
        config = root / 'views.json'
        config.write_text(json.dumps(dict(field=field, views=rows, targets=[], out=str(out), ablate=False,
                                          ledges=list(ledges), picks=list(picks), see=list(see))))
        home = root / 'home'
        (home / 'run').mkdir(parents=True, mode=0o700)
        env = dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home / 'data'), XDG_CACHE_HOME=str(home / 'cache'),
                   XDG_CONFIG_HOME=str(home / 'cfg'), XDG_RUNTIME_DIR=str(home / 'run'), DISPLAY=display,
                   VISION_CONFIG=str(config), LIBGL_ALWAYS_SOFTWARE='1', LP_NUM_THREADS='4')
        env.pop('WAYLAND_DISPLAY', None)
        base = ['godot', '--path', str(root / 'game'), '--audio-driver', 'Dummy', '--fixed-fps', '60']
        jobs = []
        if shot:
            jobs.append(base + ['--disable-render-loop', '--display-driver', 'x11', '--resolution', '1280x720',
                                '--rendering-method', 'gl_compatibility', '--script', str(root / 'fixed.gd')])
        if ledges:
            jobs.append(base + ['--headless', '--script', str(root / 'mark.gd')])
        if picks or see:
            jobs.append(base + ['--headless', '--script', str(root / 'pick.gd')])
        for cmd in jobs:
            done = subprocess.run(cmd, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=900)
            bad = [l for l in done.stdout.splitlines() if 'ERROR' in l]
            if done.returncode or bad:
                print('\n'.join(bad[:20]) or done.stdout[-1500:])
                raise SystemExit(done.returncode or 1)
            said += [l for l in done.stdout.splitlines() if l.startswith(('PICK', 'SEE'))]
    return (json.loads((out / 'marks.json').read_text()) if ledges else None), said


def measure(shot, cells, step):
    """턱의 화소 수, 상자, 안팎의 밝기. 바깥은 턱에서 12화소 안쪽의 둘레다."""
    gray = np.asarray(shot.convert('L'), dtype=float)
    h, w = gray.shape
    mask = np.zeros((h, w), bool)
    for x, y in cells['top'] + cells['under']:
        mask[max(0, y - step // 2):y + step // 2, max(0, x - step // 2):x + step // 2] = True
    if not mask.any():
        return None, mask
    ring = mask.copy()
    for _ in range(12):
        grown = ring.copy()
        grown[1:] |= ring[:-1]
        grown[:-1] |= ring[1:]
        grown[:, 1:] |= ring[:, :-1]
        grown[:, :-1] |= ring[:, 1:]
        ring = grown
    ring &= ~mask
    ys, xs = np.nonzero(mask)
    inside, around = gray[mask], gray[ring]
    top = len(cells['top']) * step * step
    return dict(pixels=int(mask.sum()), top=top, box=[int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())],
                inside=round(float(inside.mean()), 1), spread=round(float(inside.std()), 1),
                around=round(float(around.mean()), 1)), mask


def outline(shot, mask):
    edge = mask.copy()
    edge[1:-1, 1:-1] &= ~(mask[:-2, 1:-1] & mask[2:, 1:-1] & mask[1:-1, :-2] & mask[1:-1, 2:])
    image = np.asarray(shot.convert('RGB')).copy()
    thick = edge.copy()
    thick[1:] |= edge[:-1]
    thick[:, 1:] |= edge[:, :-1]
    image[thick] = (255, 140, 0)
    return Image.fromarray(image)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--source', action='append', required=True, help='name=경로 또는 경로')
    p.add_argument('--poses', type=Path, default=RECORD)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--map', required=True)
    p.add_argument('--label', nargs='+', help='없으면 이 맵의 자세 이름을 모두 적고 끝낸다')
    p.add_argument('--ledge', nargs='+', default=[], help='화소를 가려낼 돌출부 id')
    p.add_argument('--pick', nargs='+', default=[], help='x,y 화소')
    p.add_argument('--see', nargs='+', default=[], help='보이는지 잴 id')
    p.add_argument('--no-shot', action='store_true')
    p.add_argument('--crop', nargs=4, type=int, metavar=('X0', 'Y0', 'X1', 'Y1'), help='모든 사진에서 이 자리만 잘라 크게 놓는다')
    p.add_argument('--sheet', default='sheet')
    args = p.parse_args()
    found = poses(args.poses)
    if not args.label:
        for label, row in found.items():
            if label.startswith(args.map):
                x, y, z = row['basis'][2]  # 카메라는 자기 -z를 본다
                print(f"{label:22} {[round(v, 2) for v in row['origin']]} yaw {degrees(atan2(x, z)):6.1f} pitch {degrees(asin(-y)):6.1f}"
                      f" fov {row['fov']:.0f}", 'full' if row.get('full') else '')
        return
    rows = [dict(found[label], full=False) for label in args.label]
    picks = [[float(v) for v in text.split(',')] for text in args.pick]
    sources = []
    for k, text in enumerate(args.source):
        key, _, path = text.rpartition('=')
        sources.append((key or str(k), Path(path).resolve()))
    out = args.out.resolve()
    marks = {}
    with Screen() as display:
        for key, source in sources:
            marks[key], said = run(source, args.map, rows, out / key, display, args.ledge, picks, args.see, not args.no_shot)
            for line in said:
                print(key, line)
    if args.no_shot:
        return
    plain, drawn, record = [], [], {}
    for n, label in enumerate(args.label):
        for key, _ in sources:
            file = out / key / f'{label}.png'
            shot = Image.open(file)
            for ledge in args.ledge:
                row, mask = measure(shot, marks[key]['views'][n]['cells'][ledge], marks[key]['step'])
                record.setdefault(label, {}).setdefault(key, {})[ledge] = row
                if row:
                    print(f"{label:16} {key:6} {ledge} 화소 {row['pixels']:6} (윗면 {row['top']:5}) 상자 {row['box']} "
                          f"안 {row['inside']}±{row['spread']} 바깥 {row['around']} 차이 {row['inside'] - row['around']:+.1f}")
                    shot = outline(shot, mask)
                else:
                    print(f'{label:16} {key:6} {ledge} 보이지 않음')
            if args.ledge:
                marked = out / key / f'{label}-mark.png'
                shot.save(marked)
                drawn.append((f'{label}  {key}', marked))
            plain.append((f'{label}  {key}', file))
    if args.ledge:
        (out / 'ledges.json').write_text(json.dumps(record, ensure_ascii=False, indent=1) + '\n')
    for name, page in ((args.sheet, plain), (args.sheet + '-mark', drawn)):
        if not page:
            continue
        if args.crop:
            cut = []
            for title, file in page:
                small = file.with_name(file.stem + '-crop.png')
                Image.open(file).crop(args.crop).save(small)
                cut.append((title, small))
            page = cut
        sheet(page, out / f'{name}.png')
        print(out / f'{name}.png')


if __name__ == '__main__':
    main()
