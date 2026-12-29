#!/usr/bin/env python3
"""Replay five S1 routes or verify their isolated traces. Run from the repository root."""
from argparse import ArgumentParser
from collections import Counter
import hashlib
import json
from math import dist
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile

CASES = ('gate-left', 'gate-right', 'high-left', 'round-trip', 'stones-loop')
HZ = 60
DRIVER = Path('tests/spring/qa-travel')
OPTIONS = {'a_f23', 'b_f10', 'b_f20', 'c_f24'}
GOALS = {'a_fox1': {'a_stone1', 'a_artisan'}, 'b_fox1': {'b_stone1', 'b_stone2'},
         'c_fox1': {'c_stone1', 'c_midboss'}}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def optional_contact(name, steps, frame):
    """Only the main A trail crossing the pool can share this label."""
    step = frame['step']
    if (name != 'high-left' or frame['map'] != 'a' or frame['floor'] != 'a_f23'
            or not 0 <= step < len(steps) or steps[step]['op'] != 'floor'
            or steps[step].get('id') != 'a_f5' or frame['state'] != 'ground'
            or frame['focus'] or frame['paused'] or not frame['on_floor']):
        raise ValueError(f"Unexpected optional floor at tick {frame['tick']}: {frame['floor']}")
    return [frame['tick'], *frame['pos'], frame['slope']]


def check_overlap(project, contacts):
    """Measure live contacts against the exact project in the playback folder."""
    if not contacts:
        raise ValueError('Missing overlap samples')
    with tempfile.TemporaryDirectory() as work:
        path = Path(work) / 'contacts.json'
        path.write_text(json.dumps({'high-left': contacts}, allow_nan=False))
        cmd = ['godot', '--headless', '--path', str(project.resolve()), '--script',
               str(Path(__file__).with_name('overlap.gd').resolve()), '--', str(path.resolve())]
        p = subprocess.run(cmd, text=True, capture_output=True, timeout=120)
        lines = [line for line in p.stdout.splitlines() if line.startswith('{')]
        if p.returncode or 'ERROR:' in p.stderr + p.stdout or len(lines) != 1:
            raise ValueError('Unverified optional floor: ' + (p.stderr + p.stdout)[-500:])
        result = json.loads(lines[0])['high-left']
        if not all(result[key] == len(contacts) for key in ('samples', 'shared', 'grounded', 'f23')):
            raise ValueError('Incomplete overlap check')
        return result


def summarize(qa, name, folder):
    load, records, require = qa['load'], qa['lines'], qa['require']
    report = qa['review'](folder)
    source = Path('tests/plans') / (name + '.json')
    plan = load(source)
    require(plan == load(folder / 'plan.json'), 'Plan mismatch for ' + name)
    require(report['stage'] == 1 and report['pad'] and not report['render'] and not report['partial'],
            'Expected complete S1 headless pad run')
    phase = report['phases'][0]
    root = folder / ('000-' + phase['mode'])
    argv = load(root / 'argv.json')
    require('--headless' in argv and argv[argv.index('--fixed-fps') + 1] == str(HZ),
            'Wrong physics or render mode')
    steps = plan['runs'][0]['steps']
    require(phase['portals'] == plan['runs'][0]['portals'], 'Unexpected portal order')
    hits = {}
    holds = Counter()
    crossed = []
    for event in records(root / 'events.jsonl'):
        kind, data, at = event['event'], event['data'], event['tick']
        key = ''
        if kind == 'travel_started' and data['from']:
            key = 'trigger_' + data['portal']
        elif kind == 'map_entered':
            key = 'entered_' + data['map']
        elif kind == 'crossed':
            key = 'crossed_' + data.split('>')[1]
            crossed.append(at)
        elif kind == 'gate_checked':
            key = data['state'] + '_checked'
        elif kind in ('boss_reached', 'result'):
            key = kind
        elif kind == 'after_action':
            key = data['id']
        elif kind == 'end' and steps[event['step']]['op'] == 'hold':
            holds[event['map']] += int(data['ticks'])
        if key:
            while key in hits:
                key += '_again'
            hits[key] = at

    contacts = []
    legs = []
    metres = Counter()
    focus = Counter()
    previous = {}
    marks = {}
    max_step = 0
    ticks = set(hits.values())
    for frame in records(root / 'frames.jsonl'):
        if 'pos' in frame:
            pos, field = frame['pos'], frame['map']
            if not legs or legs[-1]['map'] != field:
                legs.append(dict(map=field, metres=0.0, xz_m=0.0, start=pos, floors=[], walls=Counter()))
            leg = legs[-1]
            leg['end'] = pos
            if 'pos' in previous and previous['map'] == field:
                step = dist(pos, previous['pos'])
                max_step = max(max_step, step)
                metres[field] += step
                leg['metres'] += step
                leg['xz_m'] += dist(pos[::2], previous['pos'][::2])
            if frame['state'] == 'climb':
                leg['walls'][frame['wall']] += 1
            floor = frame['floor']
            if (name in CASES[:3] and not frame['paused'] and frame['on_floor']
                    and floor in OPTIONS):
                contacts.append(optional_contact(name, steps, frame))
            if floor and frame['on_floor'] and floor not in leg['floors']:
                leg['floors'].append(floor)
            focus[frame['focus']] += 1
        if frame['tick'] in ticks:
            marks[frame['tick']] = round(sum(metres.values()), 4)
        previous = frame

    result = load(root / 'result.json')
    total = sum(metres.values())
    require(abs(total - result['distance_m']) < 0.01 and max_step < 1, 'Position trace mismatch')
    require(abs(sum(s['xz_m'] for s in legs) - result['distance_xz']) < 0.01, 'XZ trace mismatch')
    require([s['map'] for s in legs] == [m for m, entry in phase['arrivals']], 'Missing map trace')
    require(len(legs) == len(crossed) + 1, 'Missing portal event')
    durations = Counter()
    start = 0
    for leg, end in zip(legs, crossed + [hits['result']]):
        leg['ticks'] = end - start
        durations[leg['map']] += leg['ticks']
        start = end
        leg['chord_m'] = round(dist(leg['start'], leg['end']), 3)
        leg['xz_chord_m'] = round(dist(leg['start'][::2], leg['end'][::2]), 3)
        leg['net_rise_m'] = round(leg['end'][1] - leg['start'][1], 3)
        for key in ('metres', 'xz_m'):
            leg[key] = round(leg[key], 4)
        for key in ('start', 'end'):
            leg[key] = [round(x, 3) for x in leg[key]]

    tail = load(root / 'tail.json')
    require(set(tail) == set('abc'), 'Missing tail samples')
    if name in CASES[:3]:
        walls = ['a_w2', 'b_w1', 'c_w1'] if name == 'high-left' else ['a_w1', 'c_w1']
        require(phase['mode'] == 'new' and list(phase['wall_ticks']) == walls
                and all(not c['slipped'] for c in phase['climbs']), 'Unexpected wall route')
        require(phase['gate'] == ['open'] and phase['boss_events'] == 1
                and hits['boss_reached'] <= hits['open_checked'] == hits['result'], 'Wrong gate')
        require(plan['runs'][0]['no_collection'] and plan['runs'][0]['no_prayer']
                and not phase['saves'] and not phase['fox_audit'] and not phase['held_ticks']
                and all(mark == 'lesson' for mark, value in phase['marks']), 'Optional action used')
        labels = sorted(OPTIONS.intersection(phase['floor_sequence']))
        require(labels == (['a_f23'] if contacts else []), 'Missing optional floor samples')
        overlap = check_overlap(folder / 'project', contacts) if contacts else None
    elif name == 'round-trip':
        require([s['map'] for s in legs] == list('abcba') and not phase['boss_events']
                and not phase['held_ticks'] and ['a_lever1', 'open', 0] in phase['actions']
                and any(cmd['op'] == 'bridge' and cmd['id'] == 'a_l1' for cmd in steps)
                and legs[-1]['floors'][-1] == 'a_p1', 'Return route failed')
    elif name == 'stones-loop':
        require(len(phase['fox_audit']) == 3 and
                {fox: set(goals) for fox, goals, cells in phase['fox_audit']} == GOALS,
                'Wrong fox goals')
        require(report['phases'][1]['resume_checks'] == 1 and phase['actions'][-1][-1] == 4
                and set(phase['held_ticks']) == {'a_stone1', 'b_stone1', 'b_stone2', 'c_stone1'},
                'Incomplete carry or resume')
    out = dict(plan=source.as_posix(), plan_sha256=report['plan_sha256'],
               frames_sha256=digest(root / 'frames.jsonl'), events_sha256=digest(root / 'events.jsonl'),
               ticks=hits, segment_ticks=durations, hold_ticks=holds, climb_ticks=phase['wall_ticks'],
               crest_m={c['wall']: round(c['topped_m'][0], 3) for c in phase['climbs'] if len(c['topped_m']) == 1},
               min_contacts={c['wall']: c['min_verified_contacts'] for c in phase['climbs']},
               map_m={m: round(v, 4) for m,v in metres.items()},
               event_m={k: marks[t] for k,t in hits.items()}, total_m=round(total, 6),
               max_step_m=round(max_step, 4), fox_framed_ticks=phase['tail_framed'],
               fox_nearest_m={m: round(v['nearest_m'], 2) for m,v in tail.items()},
               fox_first_framed={m: v.get('first_framed') for m,v in tail.items()},
               fox_focus_ticks={m: v['focus'] for m,v in tail.items()},
               segments=legs, saves=len(phase['saves']),
               resume_checks=sum(p['resume_checks'] for p in report['phases']),
               focus_ticks={k:focus[k] for k in ('a_artisan', 'b_loot4', 'c_loot2')})
    if name in CASES[:3]:
        out['optional_floor_labels'] = labels
        out['shared_ground'] = overlap
    for key in ('mode', 'commands', 'portals', 'boss_events', 'gate', 'held_ticks', 'run_carry_ticks',
                'waist_ticks', 'carry_metres', 'fox_audit', 'actions', 'marks'):
        out[key] = phase[key]
    if len(report['phases']) > 1:
        resumed = folder / '001-resume'
        out['resume'] = dict(ticks=report['phases'][1]['ticks'],
                             frames_sha256=digest(resumed / 'frames.jsonl'),
                             events_sha256=digest(resumed / 'events.jsonl'))
    return out, report


def main():
    parser = ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument('--out', type=Path, help='Parent folder for five new isolated runs')
    group.add_argument('--runs', nargs=len(CASES), type=Path, help='Recordings in order ' + ', '.join(CASES))
    args = parser.parse_args()
    sys.path.insert(0, str(DRIVER))  # review.py imports its sibling play.py. run_path does not add its folder
    qa = runpy.run_path(str(DRIVER / 'review.py'))
    cases = {}
    sources = set()
    for i, name in enumerate(CASES):
        if args.out:
            args.out.mkdir(parents=True, exist_ok=True)
            cmd = [sys.executable, '-B', str(DRIVER / 'play.py'), 'tests/plans/' + name + '.json',
                   '--stage', '1', '--pad', '--tail', '--out', str(args.out)]
            proc = subprocess.run(cmd, text=True, stdout=subprocess.PIPE)
            if proc.returncode:
                raise SystemExit(proc.stdout)
            folder = Path(proc.stdout.splitlines()[0])
        else:
            folder = args.runs[i]
        cases[name], report = summarize(qa, name, folder)
        sources.add((report['project_sha256'], report['engine']))
    qa['require'](len(sources) == 1, 'Mixed game or engine versions')
    project, engine = sources.pop()
    print(json.dumps(dict(stage=1, physics_hz=HZ, engine=engine, project_sha256=project, cases=cases),
                     ensure_ascii=False, indent=2))


if __name__ == '__main__':
    main()
