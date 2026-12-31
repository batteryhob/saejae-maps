#!/usr/bin/env python3
"""Test the stage 4 and 5 judge without waiting for J-O. Builds stand-in maps from G H I outside the project.

The stand-ins only prove the driver. They are not level designs and never go into maps/.
"""
from argparse import ArgumentParser
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import json
import re
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
QA = HERE.parents[1] / 'spring' / 'qa-travel'
SUMMER = HERE.parents[1] / 'summer'
sys.dont_write_bytecode = True
sys.path[:0] = [str(HERE), str(QA)]
import play
import review
import route

MAPS = {4: dict(g='j', h='k', i='l'), 5: dict(g='m', h='n', i='o')}
SCENERY = {4: 'leaf', 5: 'snow'}
FINDS = {4: dict(g_trace=('j_story', 'story'), h_trace=('k_find', 'herb'), i_trace=('l_help', 'help')),
         5: dict(g_trace=('m_find', 'herb'), h_trace=('n_find', 'herb'), i_trace=('o_find', 'herb'))}
NEEDS = {4: '["help", "story"]', 5: '[]'}
# Terrain and wall noise is seeded by map and object ids. The copy keeps the G H I seeds so the summer plans still fit.
SEED = re.compile(r'\bhash\((data\["map"\]|\w+\["id"\]|_?id)\)')
TWIN = 'extends RefCounted\n\nstatic func of(id: String) -> String:\n\treturn "%s"["jklmno".find(id[0])] + id.substr(1) if id[0] in "jklmno" else id\n' % 'ghighi'


def rename(text, stage):
    """G H I ids to the ids of the stage, in map scripts, scenes and plans alike."""
    maps = MAPS[stage]
    for old, (new, item) in FINDS[stage].items():
        text = re.sub(rf'\b{old}\b', new, text)
        text = text.replace(f'"item": "trace_{old[0]}"', f'"item": "{item}"')
    text = re.sub(r'\b([ghi])_(?=[a-z])', lambda m: maps[m[1]] + '_', text)
    # Seasonal markers have mandatory art slots named for the destination stage.
    text = re.sub(r'\b([j-o])_(?:kick|splash)(\d+)\b',
                  lambda m: f'{m[1]}_{SCENERY[stage]}{m[2]}', text)
    for a, b in ('gh', 'hi'):
        text = re.sub(rf'\b{a}>{(a + b).upper()}>{b}\b', f'{maps[a]}>{route.door(maps[a], maps[b])}>{maps[b]}', text)
        text = re.sub(rf'\b{b}>{(a + b).upper()}>{a}\b', f'{maps[b]}>{route.door(maps[a], maps[b])}>{maps[a]}', text)
        text = text.replace(f'"{(a + b).upper()}"', f'"{route.door(maps[a], maps[b])}"')
    return re.sub(r'("(?:map|to)": ?)"([ghi])"', lambda m: f'{m[1]}"{maps[m[2]]}"', text)


def stand_in(source, game):
    """A copy of the game whose J-O are renamed G H I. Whatever is in maps/ for J-O is replaced."""
    play.copy_project(source, game)
    for stage, maps in MAPS.items():
        for old, new in maps.items():
            for path in sorted((source / 'maps').glob(old + '[._]*')):
                if path.suffix not in ('.gd', '.tscn'):
                    continue
                text = rename(path.read_text(encoding='utf-8'), stage)
                text = text.replace('"kind": "splash"', f'"kind": "{SCENERY[stage]}"')
                text = text.replace('["trace_g", "trace_h", "trace_i"]', NEEDS[stage])
                (game / 'maps' / (new + path.name[1:])).write_text(text, encoding='utf-8')
    (game / 'src/twin.gd').write_text(TWIN, encoding='utf-8')
    seeds = 0
    for path in sorted((game / 'src/geo').glob('*.gd')):
        text, count = SEED.subn(r'hash(preload("res://src/twin.gd").of(\1))', path.read_text(encoding='utf-8'))
        path.write_text(text, encoding='utf-8')
        seeds += count
    if not seeds:
        raise SystemExit('No id seeds found in src/geo. Update SEED.')
    return game


def plan_of(path, stage):
    """A summer plan on the stand-ins. Finds that are no errand there are walked past."""
    plan = json.loads(rename(path.read_text(encoding='utf-8'), stage))
    quest = route.STAGES[stage]['quest']
    for run in plan['runs']:
        run['steps'] = [route.leave(s) if s['op'] == 'use' and s['id'].endswith('_find') else s for s in run['steps']]
        for step in run['steps']:
            taken = step.get('want', {}).get('marks', {}).get('taken')
            if taken:
                step['want']['marks']['taken'] = [t for t in taken if t in quest]
            if step['op'] == 'gate' and not quest:
                step['expect'] = 'open'
    return plan


def near_gate(stage, *extra, expect):
    """From the last prayer spot to the gate, about twenty seconds of play."""
    last = route.STAGES[stage]['fields'][-1]
    walk = [dict(op='hold', ticks=18), dict(op='go', at=[170, 203, -240], r=0.32), *extra,
            dict(op='floor', id=last + '_f7', **{'from': 0, 'to': 0.8}), dict(op='gate', expect=expect)]
    return dict(runs=[dict(start='map', map=last, entry=last + '_prayer', quest_only=True, steps=walk)])


def fetch(stage):
    """The find beside the last prayer spot. l_help in S4, optional loot in S5."""
    last, name = route.STAGES[stage]['fields'][-1], FINDS[stage]['i_trace'][0]
    return [dict(op='go', at=[166, 203, -236], r=0.32), dict(op='floor', id=last + '_f6', **{'from': 1, 'to': 0.71}),
            dict(op='use', id=name, run=False, r=1.15), dict(op='floor', id=last + '_f6', **{'from': 0.71, 'to': 1}),
            dict(op='go', at=[171, 203, -238], r=0.32)]


# One defect each, put into a copy of the game. The old text must be there exactly once.
DEFECTS = {
    'gate-one': ('src/props/gate.gd', 'return "open" if _missing().is_empty() else "shut"',
                 'return "open" if _missing().size() < row["requires"].size() or row["requires"].is_empty() else "shut"'),
    'ending': ('src/view/hud.gd', '"o": "', '"-": "'),
}


def cases(plans):
    """name -> stage, plan, defect, text the judge must report (None: must pass)"""
    out = {}
    for stage in (4, 5):
        out[f's{stage}-gate'] = (stage, near_gate(stage, *(fetch(4) if stage == 4 else []), expect='shut' if stage == 4 else 'open'), None, None)
        out[f's{stage}-arena'] = (stage, plan_of(SUMMER / 'arenas/i-fox.json', stage), None, None)
        out[f's{stage}-fox'] = (stage, plan_of(SUMMER / 'h/fox.json', stage), None, None)
        out[f's{stage}-saves'] = (stage, plan_of(SUMMER / 'saves/cross.json', stage), None, None)
        out[f's{stage}-forward'] = (stage, route.forward(stage, root=plans[stage]), None, None)
    out['s4-no-story'] = (4, route.forward(4, without=['j_story'], root=plans[4]), None, None)
    out['s4-no-help'] = (4, route.forward(4, without=['l_help'], root=plans[4]), None, None)
    out['s5-round'] = (5, route.round_trip(5, root=plans[5]), None, None)
    # The judge has to stop here.
    out['bad-plan-open'] = (4, near_gate(4, *fetch(4), expect='open'), None, 'S4 gate belongs to l')
    out['bad-plan-shut'] = (5, near_gate(5, expect='shut'), None, 'S5 gate belongs to o')
    out['bad-loot'] = (5, near_gate(5, *fetch(5), expect='open'), None, 'unexpected optional collection')
    out['bad-gate-one'] = (4, near_gate(4, *fetch(4), expect='shut'), 'gate-one', 'shut gate feedback missing')
    out['bad-ending'] = (5, near_gate(5, expect='open'), 'ending', 'S5 completion text missing')
    bad_site = plan_of(SUMMER / 'arenas/i-fox.json', 4)
    first = next(s for s in bad_site['runs'][0]['steps'] if s['op'] == 'clearing')
    first['target'] = 'l_dummy6'
    out['bad-site'] = (4, bad_site, None, 'enemy candidate does not belong to this clearing')
    return out


def run(name, case, games, root, keep):
    stage, plan, defect, error = case
    file = root / 'cases' / (name + '.json')
    play.dump(file, plan)
    command = [sys.executable, '-B', str(QA / 'play.py'), str(file), '--stage', str(stage), '--pad', '--tail',
               '--source', str(games[defect]), '--out', str(root / 'runs')]
    done = subprocess.run(command, capture_output=True, text=True)
    lines = done.stdout.splitlines()
    folder = Path(lines[0]) if lines else None
    if not folder or not (folder / 'results.json').is_file():
        return dict(name=name, ok=False, note=(done.stderr or done.stdout)[-600:])
    reports = json.loads((folder / 'results.json').read_text())
    found = reports[-1]['error']
    row = dict(name=name, ticks=sum(r['ticks'] for r in reports), run=folder.name)
    if error is None:
        row.update(ok=done.returncode == 0, note=found)
        if row['ok']:
            try:
                seen = review.review(folder)['phases']
                row.update(gate=[g for p in seen for g in p['gate']], portals=[t for p in seen for t in p['portals']],
                           saves=sum(len(p['saves']) for p in seen), resumes=sum(p['resume_checks'] for p in seen),
                           foxes=[f[0] for p in seen for f in p['fox_audit']], arenas=[a for p in seen for a in p['arenas']])
            except (KeyError, ValueError, OSError) as problem:
                row.update(ok=False, note=f'review: {problem}')
    else:
        row.update(ok=done.returncode != 0 and error in found, note=found)
    if row['ok'] and not keep:
        for trace in [*folder.rglob('frames.jsonl'), *folder.rglob('climb.jsonl')]:
            trace.unlink()
        shutil.rmtree(folder / 'project')
    return row


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, help='Default: the project holding this file.')
    parser.add_argument('--out', type=Path, help='Parent of the new work folder. Default: system temporary folder.')
    parser.add_argument('--only', action='append', help='Case name. Repeatable.')
    parser.add_argument('--jobs', type=int, default=2)
    parser.add_argument('--keep', action='store_true', help='Keep frame and climb traces of passing cases, about 100 MB each.')
    args = parser.parse_args()
    source = play.find_project(args.source)
    root = Path(tempfile.mkdtemp(prefix='saejae-smoke-', dir=play.output_root(args.out, source)))
    print(root, flush=True)
    (root / 'cases').mkdir()
    (root / 'runs').mkdir()
    games = {None: stand_in(source, root / 'game')}
    for name, (path, old, new) in DEFECTS.items():
        games[name] = shutil.copytree(root / 'game', root / ('game-' + name))
        text = (games[name] / path).read_text(encoding='utf-8')
        if text.count(old) != 1:
            raise SystemExit(f'{name}: the text to break is no longer in {path}. Update DEFECTS.')
        (games[name] / path).write_text(text.replace(old, new), encoding='utf-8')
    plans = {}
    for stage, maps in MAPS.items():
        plans[stage] = root / 'plans' / str(stage)
        for old, new in maps.items():
            (plans[stage] / new).mkdir(parents=True)
            for name in ('main', 'reverse'):
                origin = SUMMER / old / (name + '.json')
                if not origin.is_file():
                    origin = SUMMER / old / 'return.json'
                play.dump(plans[stage] / new / (name + '.json'), plan_of(origin, stage))
    every = cases(plans)
    names = args.only or list(every)
    if set(names) - set(every):
        raise SystemExit('Cases: ' + ' '.join(every))
    with ThreadPoolExecutor(args.jobs) as pool:
        rows = []
        for row in pool.map(lambda n: run(n, every[n], games, root, args.keep), names):
            rows.append(row)
            print(('ok   ' if row['ok'] else 'FAIL ') + json.dumps(row, ensure_ascii=False), flush=True)
    play.dump(root / 'summary.json', dict(source=str(source), complete=all(r['ok'] for r in rows), cases=rows))
    print(f'{sum(r["ok"] for r in rows)}/{len(rows)} as expected. {root / "summary.json"}')
    if not all(r['ok'] for r in rows):
        raise SystemExit(1)


if __name__ == '__main__':
    main()
