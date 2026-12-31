"""정한 자리에 사람을 세워 게임 카메라 그대로 찍는다. 같은 목록을 전후 두 사본에 돌려 같은 시점을 대조한다.

자리는 qa-eye/views.gd가 놓는다. 카메라의 거리, 충돌, 각도 한도는 모두 게임 코드가 정한다.
"""
import argparse
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

from PIL import Image, ImageDraw

from quick import clone, face

HERE = Path(__file__).resolve().parent
VIEWS = HERE.parent / 'spring/qa-eye/views.gd'


class Screen:
    """이 과정에서만 쓰는 가상 화면."""

    def __enter__(self):
        for number in range(90, 140):
            if not Path(f'/tmp/.X11-unix/X{number}').exists() and not Path(f'/tmp/.X{number}-lock').exists():
                break
        self.name = f':{number}'
        self.run = subprocess.Popen(['Xvfb', self.name, '-screen', '0', '1600x900x24', '-nolisten', 'tcp'],
                                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for _ in range(100):
            if Path(f'/tmp/.X11-unix/X{number}').exists():
                time.sleep(0.2)
                return self.name
            if self.run.poll() is not None:
                raise SystemExit('Xvfb가 시작하지 않았다')
            time.sleep(0.1)
        raise SystemExit('Xvfb 응답 없음')

    def __exit__(self, *_):
        self.run.terminate()
        self.run.wait(20)


def shoot(source, field, cases, out, display=None, timeout=1200):
    """사본을 만들어 열고 목록을 차례로 찍는다. display가 없으면 시선 판정만 남긴다."""
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='rework-view-') as name:
        root = Path(name)
        clone(source, root / 'game')
        listing = root / 'cases.json'
        listing.write_text(json.dumps(cases))
        home = root / 'home'
        (home / 'run').mkdir(parents=True, mode=0o700)
        env = dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home / 'data'), XDG_CACHE_HOME=str(home / 'cache'),
                   XDG_CONFIG_HOME=str(home / 'cfg'), XDG_RUNTIME_DIR=str(home / 'run'), FIELD=field, EYE_MAPS=field,
                   DEST=str(out), CASES=str(listing), LIBGL_ALWAYS_SOFTWARE='1', LP_NUM_THREADS='4')
        env.pop('WAYLAND_DISPLAY', None)
        cmd = ['godot', '--path', str(root / 'game'), '--audio-driver', 'Dummy', '--fixed-fps', '60', '--disable-render-loop']
        if display:
            env['DISPLAY'] = display
            cmd += ['--display-driver', 'x11', '--resolution', '1280x720', '--rendering-method', 'gl_compatibility']
        else:
            cmd += ['--headless']
        run = subprocess.run(cmd + ['--script', str(VIEWS)], env=env, text=True, stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT, timeout=timeout)
    bad = [l for l in run.stdout.splitlines() if 'ERROR' in l]
    if run.returncode or bad:
        print('\n'.join(bad[:20]) or run.stdout[-1500:])
        raise SystemExit(run.returncode or 1)
    return json.loads((out / f'{field}-views.json').read_text())


def sheet(rows, path, cell=(800, 450)):
    """[(제목, 파일)]을 한 장에 모은다."""
    columns = 2 if len(rows) > 1 else 1
    lines = math.ceil(len(rows) / columns)
    page = Image.new('RGB', (cell[0] * columns, (cell[1] + 24) * lines), (245, 245, 245))
    d = ImageDraw.Draw(page)
    for k, (title, file) in enumerate(rows):
        x, y = cell[0] * (k % columns), (cell[1] + 24) * (k // columns)
        d.text((x + 6, y + 2), title, fill=(20, 20, 20), font=face(15))
        if file.is_file():
            page.paste(Image.open(file).convert('RGB').resize(cell, Image.LANCZOS), (x, y + 24))
    page.save(path)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--source', type=Path, action='append', help='기본은 이 사본. 두 번 주면 나란히 놓는다')
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--map', required=True)
    p.add_argument('--at', action='append', default=[], help='id,x,z,yaw,pitch[,y]')
    p.add_argument('--cases', type=Path, help='views.gd 형식의 목록')
    p.add_argument('--see', action='append', default=[], help='id 또는 x:y:z. 모든 자리에서 이 점이 보이는지 잰다')
    p.add_argument('--sheet', default='sheet')
    p.add_argument('--no-shot', action='store_true')
    args = p.parse_args()
    cases = json.loads(args.cases.read_text()) if args.cases else []
    targets = [{'xyz': [float(v) for v in s.split(':')]} if ':' in s else {'id': s} for s in args.see]
    for text in args.at:
        key, *rest = text.split(',')
        v = [float(n) for n in rest]
        row = dict(id=key, x=v[0], z=v[1], yaw_deg=v[2], pitch_deg=v[3] if len(v) > 3 else -8.0)
        if len(v) > 4:
            row['y'] = v[4]
        cases.append(row)
    for row in cases:
        row.setdefault('targets', targets)
    sources = [s.resolve() for s in (args.source or [HERE.parents[1]])]
    out = args.out.resolve()
    rows = []

    def each(display):
        results = []
        for k, source in enumerate(sources):
            folder = out / f'{k}' if len(sources) > 1 else out
            results.append((folder, shoot(source, args.map, cases, folder, display)))
        return results
    if args.no_shot:
        results = each(None)
    else:
        with Screen() as display:
            results = each(display)
    for n, row in enumerate(cases):
        for folder, found in results:
            r = found[n]
            tag = f"{row['id']}  발 {r['player'][0]:.1f},{r['player'][1]:.1f},{r['player'][2]:.1f}  yaw {r['yaw_deg']:.0f} pitch {r['pitch_deg']:.0f}"
            if len(sources) > 1:
                tag = ('전  ' if folder.name == '0' else '후  ') + tag
            print(tag, '땅' if r['on_floor'] else '공중', f"밀림 {r['drift_m']:.2f}")
            for t in r['targets']:
                print('   ', t['id'], f"{t['distance_m']:.1f} m", '화면 안' if t['in_frame'] else '화면 밖',
                      '보임' if t['clear'] else f"가림 {t.get('collider', '?')} {t['gap_m']:.1f} m 앞")
            rows.append((tag, folder / f"{row['id']}.png"))
    if not args.no_shot:
        path = out / f'{args.sheet}.png'
        sheet(rows, path)
        print(path)


if __name__ == '__main__':
    main()
