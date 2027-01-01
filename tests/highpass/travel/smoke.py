#!/usr/bin/env python3
"""Prove the stage 4 and 5 driver on the real J-O: 13 sound routes must pass, 6 defects must be caught.

Routes are the plans in tests/autumn and tests/winter, whole or cut short. A defect is one change to such a
plan or to one game file.
"""
from argparse import ArgumentParser
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import hashlib
import json
import re
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
QA = HERE.parents[1] / 'spring' / 'qa-travel'
sys.dont_write_bytecode = True
sys.path[:0] = [str(HERE), str(QA)]
import play
import review
import route

# One defect each: file, text that must be there exactly once, replacement. The game has to keep running with it.
DEFECTS = {
    'gate-one': ('src/props/gate.gd', 'return row["requires"].filter(func(need: String) -> bool: return not _met(need))',
                 'return [] if row["requires"].any(_met) else row["requires"]'),
    'ending': ('src/view/hud.gd', '5스테이지 탐험은 여기까지다.', '4스테이지 탐험은 여기까지다.'),
}
GATE = r'S{0} gate belongs to {1} and requires (.+) and nothing else\. Found \1 in {1}, quest complete {2}, plan expects {3}'


def runs(stage, name):
    path = route.TESTS / route.STAGES[stage]['folder'] / (name + '.json')
    return json.loads(path.read_text(encoding='utf-8'))['runs']


def cut(run, item):
    """The run up to and including its first command on this object."""
    ends = [n for n, step in enumerate(run['steps'], 1) if step.get('id') == item]
    if not ends:
        raise SystemExit(f'The plan for {run["map"]} no longer has a command on {item}.')
    return dict(run, steps=run['steps'][:ends[0]])


def to_gate(stage, expect):
    """The shortest real walk to the gate: L with one of its two errands, O with nothing at all."""
    if stage == 4:
        run, = runs(4, 'l/walk')
    else:
        steps = [s for s in runs(5, 'o/stone2')[1]['steps'] if s['op'] != 'assert']  # from the prayer spot
        run = dict(start='map', map='o', entry='o_prayer', quest_only=True, no_prayer=True,
                   steps=[dict(op='hold', ticks=20), *steps])
    return dict(run, steps=[*run['steps'][:-1], dict(run['steps'][-1], expect=expect)])


def stone_trip(stage, name):
    """Three processes on one profile. Pray with the stone in hand, leave it past the door, fetch and stack it."""
    near, far = route.STAGES[stage]['fields'][:2]
    door, fox, stone, plinth, prayer = route.door(near, far), *(near + k for k in ('_fox1', '_stone1', '_plinth', '_prayer'))
    first, again = runs(stage, name)
    first = cut(first, prayer)
    at = next(n for n, s in enumerate(first['steps']) if s.get('id') == plinth)
    stack, pray = first['steps'][at], first['steps'][-1]
    stand = first['steps'][at - 1]  # where the plinth is approached from
    stand = dict(stand, **{'from': stand['to']}) if stand['op'] == 'floor' else stand
    out = [s for s in again['steps'] if s['op'] != 'assert']
    edge = next(s for s in out if s['op'] == 'floor')
    # Just inside each door, both ways, on the floors the joined routes use.
    enter = next(s for s in route.runs_in(route.find_plan(stage, near, 'reverse'))[0]['steps'] if s['op'] == 'floor')
    back = [dict(enter, to=edge['from']), *(s for s in reversed(out) if s['op'] == 'go'), stand]
    inward = next(s for s in route.runs_in(route.find_plan(stage, far, 'main'))[0]['steps'] if s['op'] == 'floor')
    outward = [s for s in route.runs_in(route.find_plan(stage, far, 'reverse'))[0]['steps'] if s['op'] == 'floor'][-1]
    inward, outward = dict(inward, to=0.12), dict(outward, **{'from': 0.12})

    def state(at, map, **more):
        return dict(op='hold', ticks=25, want=dict(map=map, save=True, marks=dict(found=[fox]), stones={stone: at},
                    carried=stone if at == 'carried' else '', stacked=int(at == 'plinth'), **more))

    there, home = dict(op='portal', id=door, to=far), dict(op='portal', id=door, to=near)
    trips = [f'{near}>{door}>{far}', f'{far}>{door}>{near}']
    title = {k: v for k, v in first.items() if k not in ('map', 'entry', 'name')}
    return [
        dict(title, start='new', portals=[], steps=[route.leave(s) if s is stack else s for s in first['steps']]
             + [state('carried', near, prayer=prayer, hidden=[stone])]),
        dict(start='resume', portals=trips, steps=[
            state('carried', near, entry=prayer, hidden=[stone]), *out, there, inward,
            state('carried', far, entry=door, hidden=[stone]), dict(op='drop'), state('ground', far, pins=[stone]), outward, home,
            *back, state('ground', near, entry=door, hidden=[stone]), route.leave(stack), pray, state('ground', near, prayer=prayer)]),
        dict(start='resume', portals=trips, steps=[
            state('ground', near, entry=prayer, hidden=[stone]), *out, there, inward,
            state('ground', far, entry=door, pins=[stone]), dict(op='use', id=stone, run=False, r=1.1),
            state('carried', far, hidden=[stone]), outward, home,
            *back, stack, pray, state('plinth', near, prayer=prayer, hidden=[stone], pieces={plinth: '1', fox: 'found'})])]


def cases():
    """name -> stage, judged commands in order, runs, defect, error of the last command (None: must pass)"""
    walks = dict(j='walk.json', l='walk.json')
    wrong, = (cut(r, 'l_leaf1') for r in runs(4, 'l/arenas'))
    wrong['steps'][-1]['target'] = 'l_dummy3'  # stands in the clearing of l_leaf2
    return {
        's4-gate': (4, 'l_help gate:shut', [to_gate(4, 'shut')], None, None),
        's5-gate': (5, 'gate:open', [to_gate(5, 'open')], None, None),
        's4-arena': (4, 'l_fox1 observe:l_leaf1 observe:l_leaf2 | clearing:l_leaf1 clearing:l_leaf2',
                     [cut(runs(4, 'l/fox')[0], 'l_leaf2'), cut(runs(4, 'l/arenas')[0], 'l_leaf2')], None, None),
        's5-arena': (5, 'o_fox1 | clearing:o_snow1 clearing:o_snow2 | observe:m_snow5',
                     [runs(5, 'o/fox')[0], cut(runs(5, 'o/snow')[0], 'o_snow2'), cut(runs(5, 'm/back')[0], 'm_snow5')], None, None),
        's4-fox': (4, 'k_fox1 | k_midboss', [cut(runs(4, 'k/west')[0], 'k_fox1'), cut(runs(4, 'k/mouth')[0], 'k_midboss')], None, None),
        's5-fox': (5, 'n_fox1 n_midboss', [cut(runs(5, 'n/stone')[0], 'n_midboss')], None, None),
        's4-saves': (4, 'j_fox1 j_stone1 j_prayer | JK drop JK j_prayer | JK j_stone1 JK j_plinth j_prayer',
                     stone_trip(4, 'j/save'), None, None),
        's5-saves': (5, 'm_fox1 m_stone1 m_prayer | MN drop MN m_prayer | MN m_stone1 MN m_plinth m_prayer',
                     stone_trip(5, 'm/stone'), None, None),
        's4-forward': (4, 'j_story JK KL l_help gate:open', route.forward(4)['runs'], None, None),
        's5-forward': (5, 'MN NO gate:open', route.forward(5)['runs'], None, None),
        's4-no-story': (4, 'JK KL l_help gate:shut', route.forward(4, walks, ['j_story'])['runs'], None, None),
        's4-no-help': (4, 'j_story JK KL gate:shut', route.forward(4, walks, ['l_help'])['runs'], None, None),
        's5-round': (5, 'NO MN MN NO gate:open', route.round_trip(5)['runs'], None, None),
        # The judge has to stop on the last command of these.
        'bad-plan-open': (4, 'l_help gate:open', [to_gate(4, 'open')], None, GATE.format(4, 'l', 'false', 'open')),
        'bad-plan-shut': (5, 'gate:shut', [to_gate(5, 'shut')], None, GATE.format(5, 'o', 'true', 'shut')),
        'bad-loot': (5, 'm_gotgam4', [dict(cut(runs(5, 'm/artisan')[0], 'm_gotgam4'), quest_only=True)], None,
                     'unexpected optional collection'),
        'bad-gate-one': (4, 'l_help gate:shut', [to_gate(4, 'shut')], 'gate-one', 'shut gate feedback missing'),
        'bad-ending': (5, 'gate:open', [to_gate(5, 'open')], 'ending', r'S5 completion text missing in HUD: .*4스테이지 탐험은 여기까지다\..*'),
        'bad-site': (4, 'clearing:l_leaf1', [wrong], None, 'enemy candidate does not belong to this clearing'),
    }


def judged(plan):
    """What a plan makes the driver judge, so that an edited map plan cannot quietly empty a case."""
    say = dict(use=lambda s: s['id'], portal=lambda s: s['id'], drop=lambda s: 'drop', gate=lambda s: 'gate:' + s.get('expect', 'open'),
               clearing=lambda s: 'clearing:' + s['id'], observe=lambda s: 'observe:' + s['id'])
    return ' | '.join(' '.join(say[s['op']](s) for s in run['steps'] if s['op'] in say) for run in plan['runs'])


def broken(source, folder, defect):
    """The same game with one defect. Only src is copied, play.py reads the rest through links."""
    path, old, new = DEFECTS[defect]
    text = (source / path).read_text(encoding='utf-8')
    if text.count(old) != 1:
        raise SystemExit(f'{defect}: the text to break is no longer in {path}. Update DEFECTS.')
    folder.mkdir()
    for item in play.project_parts(source):
        if item != 'src':
            (folder / item).symlink_to(source / item)
    shutil.copytree(source / 'src', folder / 'src')
    (folder / path).write_text(text.replace(old, new), encoding='utf-8')
    return folder


def digest(text):
    return hashlib.sha256(text.encode()).hexdigest()


def caught(plan, reports, error):
    """The driver itself stopped on the last command for the expected reason. A crash proves nothing."""
    last = reports[-1]
    review.require(not last['engine_error'], 'engine error instead of a verdict')
    review.require(last['engine_exit'] == 2 and 'audit' in last, f'the driver did not finish, exit {last["engine_exit"]}')
    review.require(len(reports) == len(plan['runs']) and last['step'] == len(plan['runs'][-1]['steps']) - 1,
                   f'stopped at step {last["step"]}, before the defect')
    review.require(re.fullmatch(error, last['error']), 'stopped for another reason')


def run(name, case, games, root, keep):
    """Play and judge one case. Whatever goes wrong fails this case and leaves the others alone."""
    stage, _, phases, defect, error = case
    plan = dict(runs=phases)
    file = root / 'cases' / (name + '.json')
    row, folder = dict(name=name, ok=False), None
    try:
        play.dump(file, plan)
        command = [sys.executable, '-B', str(QA / 'play.py'), str(file), '--stage', str(stage), '--pad', '--tail',
                   '--source', str(games[defect]), '--out', str(root / 'runs')]
        done = subprocess.run(command, capture_output=True, text=True)
        row['note'] = (done.stderr or done.stdout)[-600:]
        folder = root / 'runs' / Path(done.stdout.splitlines()[0]).name
        row['run'] = folder.name
        reports = review.load(folder / 'results.json')
        row.update(note=reports[-1]['error'], ticks=sum(r.get('ticks', 0) for r in reports))
        game = {k: v for k, v in review.load(folder / 'manifest.json')['sha256'].items() if k.startswith('project/')}
        if defect:  # Apart from the defect it has to be the game of the other cases.
            path, old, new = DEFECTS[defect]
            sound = (games[None] / path).read_text(encoding='utf-8')
            review.require(game['project/' + path] == digest(sound.replace(old, new)), 'the defect was not played')
            game['project/' + path] = digest(sound)
        row['game'] = digest(json.dumps(game, sort_keys=True))
        if error is None:
            review.require(done.returncode == 0, 'playback failed')
            seen = review.review(folder)['phases']
            row.update(gate=[g for p in seen for g in p['gate']], portals=[t for p in seen for t in p['portals']],
                       saves=sum(len(p['saves']) for p in seen), resumes=sum(p['resume_checks'] for p in seen),
                       foxes=[f[0] for p in seen for f in p['fox_audit']], arenas=[a for p in seen for a in p['arenas']])
        else:
            review.require(done.returncode != 0, 'the defect was let through')
            caught(plan, reports, error)
        row['ok'] = True
    except Exception as problem:
        row['why'] = f'{type(problem).__name__}: {problem}'
    if folder and not keep:
        shutil.rmtree(folder / 'project', ignore_errors=True)  # manifest.json still names every file
        if row['ok']:
            for trace in [*folder.rglob('frames.jsonl'), *folder.rglob('climb.jsonl')]:
                trace.unlink()
    return row


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, help='Default: the project holding this file.')
    parser.add_argument('--out', type=Path, help='Parent of the new work folder. Default: system temporary folder.')
    parser.add_argument('--only', action='append', help='Case name. Repeatable.')
    parser.add_argument('--jobs', type=int, default=2, help='Cases at a time. Each holds its own imported copy of the game.')
    parser.add_argument('--keep', action='store_true', help='Keep the game copies and the traces of passing cases.')
    parser.add_argument('--check', action='store_true', help='Build every plan and defect without Godot.')
    args = parser.parse_args()
    source = play.find_project(args.source)
    every = cases()
    for name, (stage, subject, phases, _, _) in every.items():
        play.validate(dict(runs=phases), stage)
        if judged(dict(runs=phases)) != subject:
            raise SystemExit(f'{name} must cover "{subject}", its plans now give "{judged(dict(runs=phases))}".')
    names = list(dict.fromkeys(args.only or every))
    if set(names) - set(every):
        raise SystemExit('Cases: ' + ' '.join(every))
    with tempfile.TemporaryDirectory(prefix='saejae-smoke-games-', dir=play.output_root(args.out, source)) as folder:
        games = {None: source, **{name: broken(source, Path(folder) / name, name) for name in DEFECTS}}
        if args.check:
            print(f'{len(every)} plans and {len(DEFECTS)} defects are ready. No playback.')
            return
        root = Path(tempfile.mkdtemp(prefix='saejae-smoke-', dir=play.output_root(args.out, source)))
        print(root, flush=True)
        (root / 'cases').mkdir()
        (root / 'runs').mkdir()
        rows = []
        with ThreadPoolExecutor(args.jobs) as pool:
            for row in pool.map(lambda n: run(n, every[n], games, root, args.keep), names):
                rows.append(row)
                if row['ok'] and row['game'] != next(r['game'] for r in rows if 'game' in r):
                    row.update(ok=False, why='the game changed between cases')
                print(('ok   ' if row['ok'] else 'FAIL ') + json.dumps(row, ensure_ascii=False), flush=True)
    passed = sum(r['ok'] for r in rows)
    play.dump(root / 'summary.json', dict(source=str(source), complete=passed == len(every), expected=len(every), cases=rows))
    print(f'{passed}/{len(rows)} as expected, {len(every)} cases in all. {root / "summary.json"}')
    if passed < len(rows):
        raise SystemExit(1)


if __name__ == '__main__':
    main()
