"""Join the per-map pad plans of stage 4 (autumn J K L) or 5 (winter M N O) into one replayable route.

forward   new game, first map to the gate. Fails if a map needs collecting, praying or a detour.
--without the same walk past an S4 errand without pressing the button. The gate must refuse.
--round   from the last map back to the first and up again to the gate.
"""
from argparse import ArgumentParser
from pathlib import Path
import json
import sys

TESTS = Path(__file__).resolve().parents[2]
STAGES = {4: dict(folder='autumn', fields='jkl', quest=('j_story', 'l_help')),
          5: dict(folder='winter', fields='mno', quest=())}


def door(a, b):
    return (min(a, b) + max(a, b)).upper()


def find_plan(stage, field, kind, root=None, chosen=None):
    """File and run names. <map>/main.json with one run, or else the run called main in <map>.json.

    The way back is reverse.json, or else the run called reverse or return in <map>.json, or else back.json.
    --plan k=FILE or k=FILE#RUN replaces it. FILE is looked up as given, then in the map's own folder.
    """
    root = root or TESTS / STAGES[stage]['folder']
    pick, _, name = (chosen or {}).get(field, '').partition('#')
    if pick:
        return Path(pick) if Path(pick).is_file() else root / field / pick, (name,) if name else ()
    single, book, spare = root / field / (kind + '.json'), root / (field + '.json'), root / field / 'back.json'
    if single.is_file():
        return single, ()
    named = (book, ('main',) if kind == 'main' else ('reverse', 'return'))
    if kind == 'reverse' and spare.is_file() and not runs_in(named):
        return spare, ()
    return named if book.is_file() else (single, ())


def runs_in(found):
    path, names = found
    if not path.is_file():
        return []
    runs = json.loads(path.read_text(encoding='utf-8'))['runs']
    return [r for r in runs if r.get('name') in names] if names else runs


def read(found, field, entries):
    """The one phase of a one-map plan, checked against where the previous map lets the player in."""
    path, names = found
    runs = runs_in(found)
    if not runs:
        raise SystemExit(f'Missing plan for {field}: {path}{" run " + " or ".join(names) if names else ""}')
    if len(runs) != 1 or runs[0].get('start') != 'map' or runs[0].get('map') != field or runs[0].get('entry') not in entries:
        raise SystemExit(f'{path} must hold one run starting directly on {field} at {" or ".join(entries)}.')
    if any(s['op'] == 'stand' for s in runs[0]['steps']):
        raise SystemExit(f'{path} moves the body without input (stand). It cannot be part of a joined route.')
    return runs[0]


def leave(step):
    """Walk the approach of a use step and leave the object alone."""
    kept = {k: step[k] for k in ('map', 'dy', 'run', 'limit') if k in step}
    return dict(op='go', at=step['id'], r=step.get('r', 1.35), **kept)


def forward(stage, chosen=None, without=(), root=None):
    row = STAGES[stage]
    fields, quest = row['fields'], row['quest']
    unknown = set(without) - set(quest)
    if unknown:
        raise SystemExit(f'S{stage} has no errand {sorted(unknown)}.')
    steps, used = [], []
    for n, field in enumerate(fields):
        entry = door(fields[n - 1], field) if n else 'start'
        found = find_plan(stage, field, 'main', root, chosen)
        own = read(found, field, [entry])['steps']
        if field == fields[-1]:
            # Alone, the last map lacks what other maps hold, so only a stage without errands opens.
            alone = 'shut' if any(q[0] != field for q in quest) else 'open'
            if own[-1]['op'] == 'gate' and own[-1].get('expect', 'open') == alone:
                own = own[:-1] + [dict(own[-1], expect='shut' if without else 'open')]
            elif own[-1]['op'] == 'gate' or quest:
                raise SystemExit(f'{found[0]} must end with {{"op": "gate", "expect": "{alone}"}}.')
            # Without errands another command may reach the gate. The boss count below still has to be 1.
        for step in own:
            if step['op'] == 'use' and step['id'] in quest:
                used.append(step['id'])
                if step['id'] in without:
                    step = leave(step)
            wanted = step.get('want', {}).get('marks', {}).get('taken', [])
            if set(wanted) & set(without):
                marks = dict(step['want']['marks'], taken=[t for t in wanted if t not in without])
                step = dict(step, want=dict(step['want'], marks=marks))
            steps.append(step)
        if field != fields[-1] and own[-1].get('op') != 'portal':
            steps.append(dict(op='portal', id=door(field, fields[n + 1]), to=fields[n + 1]))
    if used != list(quest):
        raise SystemExit(f'main.json files must use {list(quest)} once each in this order, found {used}.')
    opens = not without
    steps.append(dict(op='hold', ticks=30, sample='finish', want=dict(
        map=fields[-1], boss=int(opens), stacked=0, carried='', save=False,
        pieces=dict(BOSS='open' if opens else 'shut'),
        marks=dict(taken=[q for q in quest if q not in without]))))
    trips = [f'{a}>{door(a, b)}>{b}' for a, b in zip(fields, fields[1:])]
    return dict(runs=[dict(start='new', quest_only=True, no_prayer=True, portals=trips, steps=steps)])


def round_trip(stage, chosen=None, back=None, root=None):
    """Reverse plans down to the first map, then the forward route in the same process."""
    fields = STAGES[stage]['fields'][::-1]
    steps = []
    for n, field in enumerate(fields):
        entries = [door(field, fields[n - 1])] if n else [door(field, fields[1]), field + '_prayer']
        phase = read(find_plan(stage, field, 'reverse', root, back), field, entries)
        if any(s['op'] in ('use', 'gate') for s in phase['steps']):
            raise SystemExit(f'The way back through {field} must not collect anything or touch the gate.')
        first = phase if not n else first
        steps += phase['steps']
        if n < 2 and steps[-1].get('op') != 'portal':
            steps.append(dict(op='portal', id=door(field, fields[n + 1]), to=fields[n + 1]))
    trips = [f'{a}>{door(a, b)}>{b}' for a, b in zip(fields, fields[1:])]
    # The camera still looks the way it did at the upper door. The first map's plan expects the start direction.
    steps.append(dict(op='face', id='start'))
    up, = forward(stage, chosen, root=root)['runs']
    return dict(runs=[dict(up, start='map', map=first['map'], entry=first['entry'],
                           portals=trips + up['portals'], steps=steps + up['steps'])])


def pairs(values):
    out = {}
    for value in values or []:
        field, _, path = value.partition('=')
        if not path:
            raise SystemExit('Use map=path, for example --plan k=walk.json')
        out[field] = path
    return out


def main():
    parser = ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--stage', type=int, choices=tuple(STAGES), required=True)
    parser.add_argument('--plans', type=Path, help='Folder holding one folder per map. Default: tests/autumn or tests/winter.')
    parser.add_argument('--plan', action='append', metavar='MAP=FILE[#RUN]', help='Replace main.json of one map.')
    parser.add_argument('--back', action='append', metavar='MAP=FILE[#RUN]', help='Replace reverse.json of one map in --round.')
    kind = parser.add_mutually_exclusive_group()
    kind.add_argument('--without', action='append', default=[], metavar='ID', help='Leave this S4 errand. Repeatable.')
    kind.add_argument('--round', action='store_true')
    args = parser.parse_args()
    if args.round:
        plan = round_trip(args.stage, pairs(args.plan), pairs(args.back), args.plans)
    else:
        plan = forward(args.stage, pairs(args.plan), args.without, args.plans)
    json.dump(plan, sys.stdout, ensure_ascii=False, indent=2)


if __name__ == '__main__':
    main()
