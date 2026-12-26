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
GOALS = {
    'a': {'a_stone1': 'stone', 'a_artisan': 'npc'},
    'b': {'b_stone1': 'stone', 'b_stone2': 'stone'},
    'c': {'c_stone1': 'stone', 'c_midboss': 'midboss'},
}


def expect(test, reason):
    if not test:
        raise RuntimeError(reason)


def read(file):
    return json.loads(file.read_bytes())


def sample(name, delay):
    """Observe the minimap, open the real atlas with View, then close it."""
    view = {'op': 'hold', 'ticks': 1, 'hold': {'map': 1}}
    return [
        {'op': 'hold', 'ticks': delay, 'sample': name},
        view, {'op': 'hold', 'ticks': 10, 'sample': 'full_' + name},
        view, {'op': 'hold', 'ticks': 10, 'sample': 'mini_' + name},
    ]


def plan(route):
    path = read(ROOT / 'plans' / (route + '.json'))
    fox = route + '_fox1'
    start = {'start': 'new'} if route == 'a' else {
        'start': 'map', 'map': route, 'entry': 'AB' if route == 'b' else 'BC'}
    steps = [
        *sample('spawn', 200),
        *path['to_fox'],
        {'op': 'go', 'at': fox, 'r': 1.15, 'run': False},
        *sample('before', 30),
        {'op': 'use', 'id': fox, 'approach': False},
        *sample('found', 16),
        {'op': 'hold', 'ticks': 1, 'hold': {'interact': 1}},
        {'op': 'hold', 'ticks': 20, 'sample': 'again'},
        *path['to_prayer'],
        {'op': 'use', 'id': route + '_prayer', 'run': False},
        *sample('saved', 32),
    ]
    return [dict(start, no_collection=True, steps=steps),
            dict(start='resume', no_collection=True, steps=sample('restored', 200))]


def profile(dest):
    (dest / 'runtime').mkdir(parents=True, mode=0o700)
    env = os.environ.copy()
    for key in ('DISPLAY', 'WAYLAND_DISPLAY', 'XAUTHORITY'):
        env.pop(key, None)
    env['HOME'] = str(dest)
    for key in ('data', 'cache', 'state', 'config', 'runtime'):
        env['XDG_' + key.upper() + ('_DIR' if key == 'runtime' else '_HOME')] = str(dest / key)
    return env


def run(game, script, args, folder, env, atlas=False):
    display = ['--headless']
    if atlas:
        env = dict(env, DISPLAY=os.environ['DISPLAY'])
        display = ['--display-driver', 'x11', '--audio-driver', 'Dummy', '--disable-render-loop',
                   '--resolution', '1440x810', '--rendering-method', 'gl_compatibility']
    cmd = ['godot', '--fixed-fps', '60', '--path', str(game), *display,
           '--script', str(script), *args]
    logfile = folder / 'engine.log'
    with logfile.open('w') as stream:
        code = subprocess.run(cmd, cwd=folder, env=env, stdout=stream, stderr=subprocess.STDOUT,
                              timeout=900).returncode
    result = logfile.read_text()
    expect(code == 0 and 'ERROR:' not in result, result[-2000:])


def execute(src, dest, route, atlas=False):
    """One temporary project and profile per route. Reuse the profile for Continue."""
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
    env = profile(dest / 'profile')
    for i, phase in enumerate(plan(route)):
        folder = dest / ('%03d-%s' % (i, phase['start']))
        folder.mkdir()
        (folder / 'run.json').write_text(json.dumps(phase))
        args = ['--', '--log=' + str(folder)]
        if phase['start'] == 'map':
            args.append('--entry=' + phase['entry'])
        run(game, dest / 'observe.gd', args, folder, env, atlas and i == 0)
        if atlas and i == 0:
            for tag in ('approach', 'search', 'full_before', 'full_found'):
                expect((folder / (tag + '.png')).is_file(), 'Missing capture ' + tag)
    prior = dest / 'prior'
    env = profile(prior / 'profile')
    env['FOX_TEST_FIELD'] = route
    run(game, ROOT.parent / 'fox_pins.gd', [], prior, env)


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
            if mark['id'] in s['targets']:
                position = s['positions'][mark['id']]
                expect(math.dist(mark['pos'], position) < 0.01, 'Pin position wrong ' + k)
    return frames, records, [e['at_tick'] for e in pushes if e['button'] == 10 and e['pressed']]


def fog(s):
    return {int(i) for i in s['journey']['fog'][s['fox'][0]]}


def check_targets(records, tag, goals, visible):
    for prefix in ('', 'full_', 'mini_'):
        s = records[prefix + tag]
        expect(sorted(s['targets']) == sorted(goals), 'Wrong targets at ' + tag)
        on_map = {p['id']: p['kind'] for p in s['atlas'] if p['id'] in goals}
        expect(on_map == (goals if visible else {}), 'Unexpected pins at ' + s['tag'])
        if tag in ('before', 'found'):
            ox, oz = s['bounds'][:2]
            for obj in goals:
                x, _, z = s['positions'][obj]
                cell = math.floor((x - ox) / 10) + 256 * math.floor((z - oz) / 10)
                expect(cell not in fog(s), 'Target cell was cleared ' + obj)


def verify(dest, route):
    fox, goals = route + '_fox1', GOALS[route]
    first = dest / ('000-new' if route == 'a' else '000-map')
    samples, rows, rb = trace(first)
    spawn, old, new, again = [samples[k] for k in ('spawn', 'before', 'found', 'again')]
    expect(old['fox'] == fox, 'Wrong map')
    approach, search = samples['approach'], samples['search']
    expect(approach['tick'] < search['tick'] < old['tick'], 'Missing detour')
    for snap in (approach, search):
        expect(snap['state'] == 'hidden' and snap['frame']['focus'] != fox, 'Premature fox prompt')
    expect(approach['sight']['in_frame'], 'Approach camera not aimed toward the fox')
    expect(approach['sight']['blocked'], 'Fox visible through the terrain on approach')
    expect(search['sight']['in_frame'] and not search['sight']['blocked'], 'Fox not visible in pocket')
    expect(old['state'] == 'hidden' and old['frame']['focus'] == fox and old['prompt'], 'No prompt')
    expect(new['state'] == 'found' and not new['prompt'], 'Still interactive')
    expect(old['frame']['pos'] == new['frame']['pos'] == again['frame']['pos'], 'Actor moved')
    before = [t for t in rb if old['tick'] < t <= new['tick']]
    repeat = [t for t in rb if new['tick'] < t <= again['tick']]
    expect(len(before) == len(repeat) == 1, 'RB timing')
    expect(rows('changed').count(['found', fox]) == 1, 'Expected a single discovery')
    expect(new['journey'] == again['journey'] and new['pins'] == again['pins'], 'Repeat changed state')
    expect(not old['journey']['marks']['found'], 'Already discovered')
    expected = old['journey'].copy()
    expected['marks'] = dict(expected['marks'], found=[fox])
    expect(expected == new['journey'], 'Fox changed terrain, inventory or unrelated marks')
    expect(set(old['pins']) | goals.keys() == set(new['pins']), 'Unexpected pin change')
    expect(route + '_prayer' not in new['pins'], 'Prayer disclosed remotely')
    expect(fog(spawn) < fog(old), 'Walking did not clear fog')
    for tag in ('before', 'found'):
        check_targets(samples, tag, goals, tag == 'found')
        for prefix in ('', 'full_', 'mini_'):
            s = samples[prefix + tag]
            expect(s['journey']['fog'] == old['journey']['fog'], 'Fog changed at ' + s['tag'])
    notices = [e for e in rows('notice') if '억새여우' in e]
    expect(len(notices) == 1, 'Expected one fox notification')
    expect(notices[0].replace('{map}', 'View') in new['talk_text'], 'HUD notice missing')

    loaded, log, presses = trace(dest / '001-resume')
    save, resumed = rows('save_check'), log('resume_check')
    expect(save == resumed and len(save) == 1 and save[0]['prayer'] == route + '_prayer', 'Wrong save')
    for snaps, tag in [(samples, 'saved'), (loaded, 'restored')]:
        check_targets(snaps, tag, goals, True)
        s = snaps[tag]
        expect(s['state'] == 'found' and fog(new) < fog(s), 'Lost discovery or stale exploration')
        expect(route + '_prayer' in s['pins'], 'Visiting prayer did not mark it')
    saved, restored = samples['saved'], loaded['restored']
    expect(fog(saved) <= fog(restored) and set(saved['pins']) <= set(restored['pins']), 'Resume lost progress')
    ox, oz = restored['bounds'][:2]
    x, _, z = restored['frame']['pos']
    for i in fog(restored) - fog(saved):
        cx, cz = ox + i%256*10 + 5, oz + i//256*10 + 5
        expect(math.hypot(cx-x, cz-z) <= 30.001, 'Resume cleared distant terrain')
    for m in set(GOALS) - {route}:
        expect(not restored['journey']['fog'][m], 'Visited another map on reload')
    expect(not any('억새여우' in e for e in log('notice')), 'Repeated notification')
    prior = (dest / 'prior/engine.log').read_text()
    expect('ERROR:' not in prior and f'prior {route} ' in prior and 'errors=0' in prior,
           'Prior collection failed')
    path_m = [step['metres'] for step in rows('end')]
    prayer = saved['positions'][route + '_prayer']
    portal = saved['positions'][{'a': 'AB', 'b': 'BC', 'c': 'BOSS'}[route]]
    rays = rows('tail_ray')
    clear = [r for r in rays if not r['blocked']]
    expect(rays, 'Missing tail ray records')
    return dict(name=route, fox=fox, targets=goals, rb=rb, hud=new['talk_text'],
                approach=approach['sight'], search=search['sight'],
                to_approach_m=round(sum(path_m[:approach['step']]), 2),
                to_search_m=round(sum(path_m[:search['step']]), 2),
                eye_samples=len(rays), eye_clear=len(clear), first_clear=clear[0] if clear else None,
                to_fox_m=round(sum(path_m[:old['step']]), 2), to_prayer_m=round(sum(path_m), 2),
                prayer_exit_gap_m=round(math.dist(prayer, portal), 2),
                spawn=len(fog(spawn)), before=len(fog(old)), after=len(fog(new)),
                delta=sorted(fog(new) - fog(old)),
                saved=len(fog(saved)), restored=len(fog(restored)), resume_rb=presses,
                prior=prior.strip().splitlines()[-1], samples=len(samples)+len(loaded),
                save_sha256=hashlib.sha256(json.dumps(save[0], sort_keys=True).encode()).hexdigest())


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    source = ap.add_mutually_exclusive_group(required=True)
    source.add_argument('--project', type=Path)
    source.add_argument('--audit', type=Path, help='Inspect existing traces instead of replaying')
    ap.add_argument('--keep', type=Path, help='New directory for traces, one subdirectory per map')
    ap.add_argument('--atlas', action='store_true', help='Save two player and two map views using X11')
    ap.add_argument('routes', nargs='*', default=list(GOALS))
    args = ap.parse_args()
    if args.atlas and not (args.keep and os.environ.get('DISPLAY')):
        ap.error('--atlas requires --keep and an X11 DISPLAY')
    if args.keep:
        if args.audit:
            ap.error('Use --keep with --project')
        args.keep.mkdir(parents=True)
    for route in args.routes:
        expect(route in GOALS, 'Unknown route')
        if args.audit:
            report = verify(args.audit / route, route)
        elif args.keep:
            path = args.keep.resolve() / route
            execute(args.project.resolve(), path, route, args.atlas)
            report = verify(path, route)
        else:
            with tempfile.TemporaryDirectory(prefix='fox-qa-') as dest:
                path = Path(dest).resolve()
                execute(args.project.resolve(), path, route)
                report = verify(path, route)
        print(json.dumps(report, ensure_ascii=False), flush=True)


if __name__ == '__main__':
    main()
