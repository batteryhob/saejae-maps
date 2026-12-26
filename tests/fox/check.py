#!/usr/bin/env python3
"""External fox / fog / map QA. Python 3.9+ and Godot 4.7.2, Linux."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent
GOALS = {'a': 'a_stone1', 'b': 'b_artisan', 'c': 'c_prayer'}


def expect(test, reason):
    if not test:
        raise RuntimeError(reason)


def read(file):
    return json.loads(file.read_bytes())


def execute(src, dest, route):
    """One temporary project and profile per route. Reuse the profile for Continue."""
    plan = read(ROOT / 'plans' / (route + '.json'))
    game = dest / 'project'
    game.mkdir(parents=True)
    expect((src / 'project.godot').is_file(), 'Expected a Godot source directory')
    for name in ('main.tscn', 'project.godot', 'maps', 'src', 'fonts', 'art', 'pieces'):
        item = src / name
        if item.is_file():
            shutil.copyfile(item, game / name)
        elif item.is_dir():
            shutil.copytree(item, game / name, ignore=shutil.ignore_patterns('.git', '.godot', '*.tmp'))
    for name in ('transit', 'adapter', 'observe'):
        origin = ROOT / 'observe.gd.in' if name == 'observe' else ROOT.parent / (name + '.gd')
        text = origin.read_text()
        (dest / (name + '.gd')).write_text(text.replace('@BASE@', (dest / 'transit.gd').as_posix()))
    home = dest / 'profile'
    (home / 'runtime').mkdir(parents=True, mode=0o700)
    env = os.environ.copy()
    for key in ('DISPLAY', 'WAYLAND_DISPLAY', 'XAUTHORITY'):
        env.pop(key, None)
    env['HOME'] = str(home)
    for key in ('data', 'cache', 'state', 'config', 'runtime'):
        env['XDG_' + key.upper() + ('_DIR' if key == 'runtime' else '_HOME')] = str(home / key)
    for i, phase in enumerate(plan['runs']):
        folder = dest / ('%03d-%s' % (i, phase['start']))
        folder.mkdir()
        (folder / 'run.json').write_text(json.dumps(phase))
        args = ['godot', '--fixed-fps', '60', '--path', str(game), '--headless',
                '--script', str(dest / 'observe.gd'), '--', '--log=' + str(folder)]
        if phase['start'] == 'map':
            args.append('--entry=' + phase['entry'])
        logfile = folder / 'engine.log'
        with logfile.open('w') as stream:
            code = subprocess.run(args, cwd=folder, env=env, stdout=stream, stderr=subprocess.STDOUT,
                                  timeout=1400).returncode
        expect(code == 0, logfile.read_text()[-2000:])


def trace(folder):
    res = read(folder / 'result.json')
    expect(not res['error'], res['error'])
    expect('ERROR' not in (folder / 'engine.log').read_text(), 'Godot error in ' + str(folder))
    events = [json.loads(line) for line in (folder / 'events.jsonl').read_bytes().splitlines()]
    def records(kind):
        return [e['data'] for e in events if e['event'] == kind]
    frames = {s['tag']: s for s in records('sample')}
    pushes = records('button')
    for key in (4, 10):
        levels = [e['pressed'] for e in pushes if e['button'] == key]
        expect(levels and levels == [True, False] * (len(levels)//2), 'Missing View or RB release')
    for k, s in frames.items():
        expect(s['atlas_visible'], 'Atlas inactive ' + k)
        expect(s['full'] == s['paused'] == k.startswith('full_'), 'Wrong atlas mode ' + k)
        expect([p['id'] for p in s['atlas']] == s['pins'], 'Stale atlas pins ' + k)
        expect(len(s['pins']) == len(set(s['pins'])), 'Duplicate pin ' + k)
        for mark in s['atlas']:
            if mark['id'] == s['goal']:
                expect(math.dist(mark['pos'], s['goal_pos']) < 0.01, 'Pin position wrong ' + k)
    return frames, records, [e['at_tick'] for e in pushes if e['button'] == 10 and e['pressed']]


def fog(s):
    return {int(i) for i in s['journey']['fog'][s['fox'][0]]}


def verify(dest, route):
    m, known = route[0], route.startswith('bseen')
    fox, goal = m + '_fox1', GOALS[m]
    first = dest / ('000-new' if m == 'a' else '000-map')
    samples, rows, rb = trace(first)
    old, new, again = [samples[k] for k in ('before', 'found', 'again')]
    expect(old['fox'] == fox and old['goal'] == goal, 'Wrong map or target')
    expect(old['state'] == 'hidden' and old['frame']['focus'] == fox and old['prompt'] == '살펴보기', 'No prompt')
    expect(new['state'] == 'found' and new['prompt'] == '', 'Still interactive')
    expect(old['frame']['pos'] == new['frame']['pos'] == again['frame']['pos'], 'Actor moved')
    before = [t for t in rb if old['tick'] < t <= new['tick']]
    repeat = [t for t in rb if new['tick'] < t <= again['tick']]
    expect(len(before) == len(repeat) == 1, 'RB timing')
    expect(rows('changed').count(['found', fox]) == 1, 'Expected a single discovery')
    expect(new['journey'] == again['journey'] and new['pins'] == again['pins'], 'Repeat changed state')
    for key in ('stones', 'carried', 'stacked'):
        expect(old['journey'][key] == new['journey'][key], 'Inventory changed ' + key)
    for key in old['journey']['marks']:
        if key != 'found':
            expect(old['journey']['marks'][key] == new['journey']['marks'][key], 'Unrelated mark changed ' + key)
    expect([fox] == new['journey']['marks']['found'], 'Bad fox mark')
    expect(not old['journey']['marks']['found'], 'Already discovered')
    expect(set(old['pins']) | {goal} == set(new['pins']), 'Unexpected pin change')
    for point, shown in [('before', known), ('found', True)]:
        for prefix in ('', 'full_', 'mini_'):
            s = samples[prefix + point]
            expect((goal in s['pins']) == s['goal_clear'] == shown, 'Pin or fog disagreement')
    delta = fog(new) - fog(old)
    expect(fog(old) <= fog(new) and bool(delta) != known, 'Fog regression')
    occupancy = geometry(new, delta)
    notices = [e for e in rows('notice') if '억새여우' in e]
    expect(len(notices) == 1 and ('이미' in notices[0]) == known, 'Wrong notice')
    expect(notices[0].replace('{map}', 'View') in new['talk_text'], 'HUD notice missing')
    data = dict(name=route, fox=fox, pin=goal, rb=rb, hud=new['talk_text'], goal_cell=new['goal_cell'],
                before=len(fog(old)), after=len(fog(new)), delta=sorted(delta), objects=occupancy,
                offset_xz=[round(new['goal_pos'][i]-new['frame']['pos'][i], 2) for i in (0, 2)],
                duplicate=False, samples=len(samples))
    if known:
        return data
    loaded, log, presses = trace(dest / '001-resume')
    save, resumed = rows('save_check'), log('resume_check')
    expect(save == resumed and len(save) == 1 and save[0]['prayer'] == m + '_prayer', 'Wrong save')
    for snap in (samples, loaded):
        for suffix in ('saved', 'restored'):
            if suffix not in snap:
                continue
            for prefix in ('', 'full_', 'mini_'):
                s = snap[prefix + suffix]
                expect(s['state'] == 'found' and s['goal_clear'] and goal in s['pins'], 'Lost marker')
                expect(fog(new) <= fog(s), 'Lost revealed fog')
    s, r = samples['saved'], loaded['restored']
    expect(fog(s) <= fog(r) and set(s['pins']) <= set(r['pins']), 'Resume lost progress')
    revisit = 'revisit' in loaded
    if revisit:
        a, b = loaded['revisit'], loaded['repeated']
        expect(a['tick'] < presses[-1] <= b['tick'], 'No revisit input')
        expect(a['journey'] == b['journey'] and a['pins'] == b['pins'] and goal in b['pins'], 'Revisit change')
        expect(not any('억새여우' in e for e in log('notice')), 'Repeated notification')
    data.update(saved=len(fog(s)), restored=len(fog(r)), revisit=revisit, resume_rb=presses,
                samples=len(samples)+len(loaded), save_sha256=hashlib.sha256(json.dumps(save[0], sort_keys=True).encode()).hexdigest())
    return data


def intersects(p, q, center):
    """Independent segment clipping against a 10 m cell, ignoring point contacts."""
    lo, hi = 0.0, 1.0
    for a, b, v in zip(p, q, center):
        if a == b:
            if not v - 5 <= a < v + 5:
                return False
        else:
            left, right = sorted(((v-5-a)/(b-a), (v+5-a)/(b-a)))
            lo, hi = max(lo, left), min(hi, right)
    return lo < hi


def geometry(s, delta):
    ox, oz, _, _ = s['bounds']
    def cell(v):
        return math.floor((v[0]-ox)/10) + 256*math.floor((v[2]-oz)/10)
    goal = s['goal_pos']
    expect(cell(goal) == s['goal_cell'], 'Goal cell mismatch')
    centers = [(ox + i%256*10 + 5, oz + i//256*10 + 5) for i in delta]
    for x, z in centers:
        expect(math.hypot(x-goal[0], z-goal[2]) <= 22.001, 'Cell outside 22 m radius')
    for wall in s['walls']:
        for a, b in zip(wall['line'], wall['line'][1:]):
            length = math.dist(a[:2], b[:2])
            nx, nz = (b[0]-a[0])/length, (b[1]-a[1])/length
            count = max(1, int(length/5 + 0.5))
            segments = [(a[:2], b[:2])]
            for i in range(count):
                d = length*(i+0.5)/count
                x, z = a[0] + d*nx, a[1] + d*nz
                segments.append(((x, z), (x - 3.5*nz, z + 3.5*nx)))
            for p, q in segments:
                expect(not any(intersects(p, q, c) for c in centers), 'Wall exposure ' + wall['id'])
    return [p['id'] for p in s['props'] if cell(p['pos']) in delta]


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    source = ap.add_mutually_exclusive_group(required=True)
    source.add_argument('--project', type=Path)
    source.add_argument('--audit', type=Path, help='Inspect existing traces instead of replaying')
    ap.add_argument('routes', nargs='*', default=['a15', 'b15', 'c15', 'bseen15'])
    args = ap.parse_args()
    for route in args.routes:
        expect(route in {'a15', 'b15', 'c15', 'bseen15'}, 'Unknown route')
        if args.audit:
            report = verify(args.audit / route, route)
        else:
            with tempfile.TemporaryDirectory(prefix='fox-qa-') as dest:
                path = Path(dest).resolve()
                execute(args.project.resolve(), path, route)
                report = verify(path, route)
        print(json.dumps(report, ensure_ascii=False), flush=True)


if __name__ == '__main__':
    main()
