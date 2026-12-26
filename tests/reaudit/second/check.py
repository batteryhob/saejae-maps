#!/usr/bin/env python3
"""Replay or check paired S2 title-to-gate pad tests. Write JSON to stdout."""
from argparse import ArgumentParser
import copy
import gzip
import hashlib
import json
from math import dist
from pathlib import Path
import subprocess
import sys

KIT = Path(__file__).resolve().parent
CASES = ('first-main', 'first-walk', 'gate-main', 'gate-walk')
HZ = 60


def trace(path):
    """Allow archived QA traces compressed losslessly after recording."""
    return path.open('rb') if path.exists() else gzip.open(str(path) + '.gz', 'rb')


def digest(path):
    h = hashlib.sha256()
    with trace(path) as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def records(path):
    with trace(path) as stream:
        yield from map(json.loads, stream)


def first_pass(original):
    """Keep the original approach and exit. Use the actual first focus."""
    plan = copy.deepcopy(original)
    phase, = plan['runs']
    steps = phase['steps']
    here, = (i for i, c in enumerate(steps) if c.get('sample') == 'f_skirt_here')
    use, = (i for i, c in enumerate(steps) if c['op'] == 'use' and c['id'] == 'f_skirt')
    del steps[here + 1:use]
    steps[here + 1]['approach'] = False
    phase['minimum'] = {'open_gate': 1}
    return plan


def analyse(qa, root, name, plan):
    require, load = qa.require, qa.load
    direct = name.startswith('first-')
    r = qa.review(root)
    phase, = r['phases']
    folder = root / '000-new'
    argv = load(folder / 'argv.json')
    require(load(root / 'plan.json') == plan, 'Recording does not match ' + name)
    require(r['stage'] == 2 and r['pad'] and not r['render'] and not r['partial']
            and '--headless' in argv and argv[argv.index('--fixed-fps') + 1] == str(HZ),
            'Expected S2 headless fixed-rate pad run')
    require(phase['mode'] == 'new' and phase['arrivals'] == [['d','start'],['e','DE'],['f','EF']]
            and phase['portals'] == ['d>DE>e','e>EF>f'], 'Unexpected entry or portal order')
    walls = ['d_w1','e_w1','f_w1'] if name.endswith('main') else []
    require(list(phase['wall_ticks']) == walls and not any(c['slipped'] for c in phase['climbs']),
            'Unexpected climbs or slips')
    require(phase['gate'] == (['open'] if direct else ['shut','open']) and phase['boss_events'] == 1,
            'Gate checks or boss signal differ')
    require(phase['actions'] == [['f_skirt','taken',0]] and not phase['held_ticks']
            and not phase['saves'] and not phase['fox_audit'], 'Unplanned interaction')

    ticks = {}
    holds = dict.fromkeys('def', 0)
    final = None
    for event in records(folder / 'events.jsonl'):
        kind, data, tick = event['event'], event['data'], event['tick']
        key = None
        if kind == 'travel_started' and data['portal']:
            key = 'trigger_' + data['portal']
        elif kind == 'map_entered':
            key = 'entered_' + data['map']
        elif kind == 'crossed':
            key = 'crossed_' + data.split('>')[1]
        elif kind == 'changed' and data == ['taken','f_skirt']:
            key = 'skirt_taken'
        elif kind == 'gate_checked':
            key = data['state'] + '_checked'
        elif kind in ('quest_pickup', 'boss_reached', 'result'):
            key = kind
        elif kind == 'assert':
            final = data
        elif kind == 'end' and plan['runs'][0]['steps'][event['step']]['op'] == 'hold':
            holds[event['map']] += int(data['ticks'])
        if key:
            require(key not in ticks, 'Repeated event ' + key)
            ticks[key] = tick
    require(final and final['facts']['boss'] == 1 and not final['facts']['save']
            and not final['stones'] and final['marks']['taken'] == ['f_skirt']
            and all(not final['marks'][k] for k in ('found','met','opened')), 'Wrong final progress')
    keys = ['entered_d','trigger_DE','entered_e','crossed_DE','trigger_EF','entered_f','crossed_EF']
    if not direct:
        keys.append('shut_checked')
    keys.extend(['skirt_taken','quest_pickup','boss_reached','open_checked','result'])
    require(list(ticks) == keys and sorted(ticks.values()) == list(ticks.values()), 'Wrong event order')

    prev, focus, checkpoints = {}, [], {}
    metres = dict.fromkeys('def', 0.0)
    max_step = 0.0
    for f in records(folder / 'frames.jsonl'):
        if f.get('focus') == 'f_skirt' and prev.get('focus') != 'f_skirt':
            focus.append(f['tick'])
        if 'pos' in prev and 'pos' in f and f['map'] == prev['map']:
            delta = dist(prev['pos'], f['pos'])
            metres[f['map']] += delta
            max_step = max(max_step, delta)
        if f['tick'] in ticks.values():
            checkpoints[f['tick']] = sum(metres.values())
        prev = f
    total = sum(metres.values())
    require(max_step < 1 and abs(total - load(folder / 'result.json')['distance_m']) < 0.01,
            'Discontinuous movement or distance mismatch')
    require(len(focus) == (1 if direct else 2) and ticks['crossed_EF'] < focus[0]
            and focus[-1] < ticks['skirt_taken'], 'Missing or repeated skirt focus')
    if not direct:
        require(focus[0] < ticks['shut_checked'] < focus[1], 'Missing gate return')
    tails = load(folder / 'tail.json')
    require(set(tails) == set('def'), 'Missing tail probes')
    durations, start = {}, 0
    for m, key in zip('def', ['crossed_DE','crossed_EF','open_checked']):
        durations[m] = ticks[key] - start
        start = ticks[key]
    require(checkpoints[ticks['result']] == checkpoints[ticks['open_checked']],
            'Unexpected movement after the gate check')
    crests = {m:[round(v, 3) for c in phase['climbs'] if c['wall'] == m
                 for v in c['topped_m']] for m in walls}
    require(all(len(values) == 1 for values in crests.values()), 'Unexpected crest count')
    return dict(plan_sha256=r['plan_sha256'], frames_sha256=digest(folder / 'frames.jsonl'),
                events_sha256=digest(folder / 'events.jsonl'), ticks=ticks, focus_ticks=focus,
                segment_ticks=durations, hold_ticks=holds, climb_ticks=phase['wall_ticks'], crest_m={m:v[0] for m,v in crests.items()},
                map_m={m:round(v, 4) for m,v in metres.items()},
                event_m={k:round(checkpoints[t], 4) for k,t in ticks.items()},
                total_m=round(total,6), max_step_m=round(max_step,4),
                fox_framed_ticks=phase['tail_framed'],
                fox_nearest_m={m:round(v['nearest_m'],2) for m,v in tails.items()}), r


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, default=KIT.parents[2])
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument('--out', type=Path, help='Run all four plans here, outside the project.')
    mode.add_argument('--runs', nargs=4, type=Path, metavar=CASES, help='Check existing recordings.')
    args = parser.parse_args()
    base = args.source.resolve() / 'tests/spring/qa-travel'
    sys.path.insert(0, str(base))
    import review as qa
    qa.lines = records
    plans = {n:(KIT if n.startswith('first') else base / 'plans/cross') / (n+'.json') for n in CASES}
    for path in ('main', 'walk'):
        qa.require(qa.load(plans['first-'+path]) == first_pass(qa.load(plans['gate-'+path])),
                   'Unexpected edit in first-pass plan ' + path)

    cases, identities, drivers, checked = {}, set(), {}, set()
    for i, name in enumerate(CASES):
        if args.runs:
            root = args.runs[i]
        else:
            cmd = [sys.executable,'-B',str(base / 'play.py'),str(plans[name]),
                   '--source',str(args.source),'--out',str(args.out),'--stage','2','--pad','--tail']
            print('Running', name, file=sys.stderr, flush=True)
            out = subprocess.run(cmd, text=True, stdout=subprocess.PIPE)
            print(out.stdout, file=sys.stderr)
            out.check_returncode()
            root = Path(out.stdout.splitlines()[0])
        cases[name], run = analyse(qa, root, name, qa.load(plans[name]))
        identities.add((run['engine'],run['project_sha256']))
        drivers[name] = {k:v for k,v in qa.load(root/'manifest.json')['sha256'].items() if k != 'plan.json'}
        for filename, sha in drivers[name].items():
            if (filename, sha) in checked:
                continue
            live = (args.source / filename[len('project/'):]) if filename.startswith('project/') else base / filename
            qa.require(live.is_file() and digest(live) == sha, 'Source differs from recording ' + filename)
            checked.add((filename, sha))
    qa.require(len(identities) == 1, 'Mixed engine or project snapshots')
    engine, project = identities.pop()
    extra = {}
    for path in ('main','walk'):
        a, b = 'first-'+path, 'gate-'+path
        first, gate = cases[a], cases[b]
        qa.require(drivers[a] == drivers[b] and first['focus_ticks'][0] == gate['focus_ticks'][0]
                   and all(first['map_m'][m] == gate['map_m'][m]
                           and first['segment_ticks'][m] == gate['segment_ticks'][m] for m in 'de'),
                   'Control and first approach differ')
        delta = gate['ticks']['open_checked'] - first['ticks']['open_checked']
        extra[path] = dict(ticks=delta, seconds=round(delta/HZ,3),
                           metres=round(gate['total_m']-first['total_m'],4))
    print(json.dumps(dict(stage=2, physics_hz=HZ, engine=engine, project_sha256=project,
                          cases=cases, extra_backtrack=extra), indent=2, ensure_ascii=False))


if __name__ == '__main__':
    main()
