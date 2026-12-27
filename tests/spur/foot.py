"""한쪽 낙차의 벼랑을 따라 여러 자리에서 뛰어내리고, 아래에서 벼랑에 붙어 달리고 뛴다. 판정은 qa-ground의 test_drop() 그대로다.

검사 하나는 벼랑의 한 줄만 본다. 그 한 줄에 맞춘 고침인지 가리려고 턱을 따라 자리를 옮겨 가며 같은 판정을 되풀이한다.
벼랑 밑에 선 자리가 선언한 가장자리에서 얼마나 안(음수)이나 밖(양수)인지도 적는다. 통과와 반례를 모두 남긴다.

아래층은 첫째로 적은 바닥 하나다. 엄격 통과는 그 id로 끝난 시도만 센다. '이웃'은 다른 조건을 모두 지키고 둘째 이후에 적은 바닥에서 끝난 시도다.
어느 바닥에도 들지 않은 시도는 실패로 남는다. 되돌림은 판정과 따로 적는다.

python3 -B tests/spur/run.py tests/spur/foot.py --source ../work/spur/base --out ../work/spur/foot-base \\
    f_f19:f_f1+f_p8:left:0:44:2 f_f17:f_p6:nose
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
from quick import clone

GROUND = HERE.parent / 'spring/qa-ground/segments.gd'


def parse(text, known):
    """위층:아래층+아래층:left|right:처음:끝:간격 또는 위층:아래층:nose"""
    upper, lowers, side, *rest = text.split(':')
    row = dict(upper=upper, lowers=[v for v in lowers.split('+') if v in known], side=-1 if side == 'right' else 1)
    if side == 'nose':
        return row | dict(nose=[-40, -30, -20, -10, 0, 10, 20, 30, 40])
    start, end, step = (float(v) for v in (rest or [0, 999, 2]))
    return row | {'from': start, 'to': end, 'step': step}


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--source', type=Path, default=HERE.parents[1])
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--map', default='f')
    p.add_argument('--trials', nargs='+', default=['drop', 'walk', 'run', 'jump'], choices=['drop', 'walk', 'run', 'jump'])
    p.add_argument('--no-carry', action='store_true', help='돌을 들지 않는다')
    p.add_argument('runs', nargs='+', help='위층:아래층[+아래층]:left|right:처음:끝:간격, 또는 위층:아래층:nose')
    a = p.parse_args()
    source, out = a.source.resolve(), a.out.resolve()
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    clone(source, out / 'game')
    shutil.copyfile(GROUND, out / 'segments.gd')
    shutil.copyfile(HERE / 'foot.gd', out / 'foot.gd')
    data = (source / f'maps/{a.map}_data.gd').read_text(encoding='utf-8')
    known = [v for text in a.runs for v in text.split(':')[1].split('+') if f'"id": "{v}"' in data]
    job = dict(field=a.map, carry=not a.no_carry, trials=a.trials, runs=[parse(v, known) for v in a.runs])
    home = out / 'home'
    home.mkdir()
    env = dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home / 'data'), XDG_CONFIG_HOME=str(home / 'config'),
               XDG_CACHE_HOME=str(home / 'cache'), JOB=json.dumps(job), REPORT=str(out / 'foot.jsonl'))
    for name in ('DISPLAY', 'WAYLAND_DISPLAY'):
        env.pop(name, None)
    run = subprocess.run(['godot', '--headless', '--fixed-fps', '60', '--path', str(out / 'game'), '--script', str(out / 'foot.gd'),
                          '--', '--stage=' + ('1' if a.map in 'abc' else '2')],
                         env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=3600)
    (out / 'foot.log').write_text(run.stdout, encoding='utf-8')
    for name in ('home', 'game'):
        shutil.rmtree(out / name)
    if 'FOOT_DONE' not in run.stdout or 'ERROR' in run.stdout:
        print(run.stdout[-3000:])
        raise SystemExit(1)
    rows = [json.loads(line) for line in (out / 'foot.jsonl').read_text(encoding='utf-8').splitlines()]
    for upper in dict.fromkeys(r['id'] for r in rows):
        mine = [r for r in rows if r['id'] == upper]
        print(f"{upper}  {'자리':>6} {'낙차':>5} | " + ' | '.join(f'{t:^34}' for t in a.trials))
        for key in dict.fromkeys((r['u'], r['turn']) for r in mine):
            here = {r['trial']: r for r in mine if (r['u'], r['turn']) == key}
            if 'none' in here:
                print(f'       {key[0]:6.1f}  아래층 없음')
                continue
            text = []
            for t in a.trials:
                r = here[t]
                back = f" 되돌림 {'예' if r['recovery']['back'] else '아니오'} {r['recovery']['ticks']}틱" if 'recovery' in r else ''
                word = '통과' if r['ok'] else '이웃' if r['landed'] else '실패'
                text.append(f"{word} {r['settled']:2d}/10 {r['end_floor'] or '이름 없음':>6} {r['outside_m']:+.2f}{back}")
            spot = f'{key[0]:6.1f}' if key[1] is None else f'{key[1]:+5.0f}°'
            print(f"       {spot} {next(iter(here.values()))['drop_m']:5.2f} | " + ' | '.join(f'{v:<34}' for v in text))
        for t in a.trials:
            of = [r for r in mine if r['trial'] == t]
            good = sum(r['ok'] for r in of)
            more = '' if t in ('drop', 'walk') else f", 되돌아 나온 자리 {sum(r['recovery']['back'] for r in of)}/{len(of)}, 위층에 닿은 자리 {sum(r['touched_upper'] for r in of)}"
            near = sum(r['landed'] for r in of)
            print(f'  {t:5} 엄격 통과 {good}/{len(of)}, 적은 착지 바닥 가운데 하나에서 끝난 자리 {near}/{len(of)}{more}')


if __name__ == '__main__':
    main()
