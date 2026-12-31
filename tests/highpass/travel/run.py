#!/usr/bin/env python3
"""Freeze the game once, then replay and review the pad plans of stage 4 or 5, map by map and joined.

Groups are the folders under tests/autumn or tests/winter (j, k, l, saves, ...) plus "cross",
which route.py joins from each map's main and reverse plans. A file j.json counts as group j.
"""
from argparse import ArgumentParser
from pathlib import Path
import json
import sys
import tempfile

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path[:0] = [str(HERE), str(HERE.parents[1] / 'spring' / 'qa-travel')]
import play
import route
import suite


def load(path):
    try:
        return json.loads(path.read_text(encoding='utf-8'))
    except ValueError as problem:
        raise SystemExit(f'Not JSON: {path}: {problem}')


def is_plan(path):
    """Camera and view lists share these folders. A half-written file counts, so its group stops on it."""
    try:
        data = json.loads(path.read_text(encoding='utf-8'))
    except ValueError:
        return True
    return isinstance(data, dict) and isinstance(data.get('runs'), list)


def unpack(path, folder):
    """A file of named direct starts becomes one plan per run, so one failure does not hide the others."""
    runs = load(path)['runs']
    if len(runs) == 1 or any(r.get('start') != 'map' or not r.get('name') for r in runs):
        return [path]
    out = []
    for r in runs:
        out.append(folder / path.stem / (r['name'] + '.json'))
        out[-1].parent.mkdir(exist_ok=True)
        play.dump(out[-1], {'runs': [r]})
    return out


play_one = suite.execute


def execute(args, batch, group, path):
    """A round trip that cannot be joined goes in as a plan that fails, so summary.json is never complete without it."""
    lacks = load(path).get('lacks')
    if lacks:
        raise ValueError('NOT COVERED: ' + lacks)
    return play_one(args, batch, group, path)


suite.execute = execute


def joined(args, folder):
    """Write the cross plans. Without a way back, round.json only says what is missing."""
    chosen, back = route.pairs(args.plan), route.pairs(args.back)
    out = {'forward': route.forward(args.stage, chosen, root=args.plans)}
    for item in route.STAGES[args.stage]['quest']:
        out['without-' + item] = route.forward(args.stage, chosen, [item], args.plans)
    ways = {f: route.find_plan(args.stage, f, 'reverse', args.plans, back) for f in route.STAGES[args.stage]['fields']}
    spare = [f for f, (path, _) in ways.items() if f not in back and path.name == 'back.json']
    if spare:
        print(f'cross-round: no reverse plan for {", ".join(spare)}, using back.json', flush=True)
    missing = [f for f, way in ways.items() if not route.runs_in(way)]
    if missing:
        out['round'] = dict(lacks=f'no way back for {", ".join(missing)} (reverse.json, back.json or --back)')
        print(f'NOT COVERED cross-round: {out["round"]["lacks"]}', flush=True)
    else:
        out['round'] = route.round_trip(args.stage, chosen, back, args.plans)
    for name, plan in out.items():
        play.dump(folder / (name + '.json'), plan)
        yield 'cross', folder / (name + '.json')


def main():
    parser = ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--stage', type=int, choices=tuple(route.STAGES), required=True)
    parser.add_argument('--group', action='append', help='Folder name or cross. Repeatable. Default: the three maps and cross.')
    parser.add_argument('--only', action='append', help='Plan file stem. Repeatable.')
    parser.add_argument('--plans', type=Path, help='Default: tests/autumn (4) or tests/winter (5).')
    parser.add_argument('--plan', action='append', metavar='MAP=FILE[#RUN]', help='Use another plan for that map in cross, such as k=walk.json.')
    parser.add_argument('--back', action='append', metavar='MAP=FILE[#RUN]', help='Same for the way back in cross-round.')
    parser.add_argument('--driver', type=Path, help='Wrapper around play.py for extra commands. Default: run.py beside the plans, if any.')
    parser.add_argument('--source', type=Path, help='Default: the project holding this file.')
    parser.add_argument('--out', type=Path, help='Parent of the new batch folder, outside the project. Default: system temporary folder.')
    parser.add_argument('--partial', action='store_true', help='Only this map exists yet. One --group map, no portals.')
    parser.add_argument('--check', action='store_true', help='Validate plans and map files only.')
    parser.add_argument('--timeout', type=int, default=1800, help='Wall seconds per engine process.')
    args = parser.parse_args()
    fields = route.STAGES[args.stage]['fields']
    args.plans = (args.plans or route.TESTS / route.STAGES[args.stage]['folder']).resolve()
    source = play.find_project(args.source)
    if args.driver is None and (args.plans / 'run.py').is_file():
        args.driver = args.plans / 'run.py'
    if args.driver:
        args.driver = args.driver.resolve()
        print(f'Driver: {args.driver}', flush=True)
    found = {}
    for path in sorted(args.plans.rglob('*.json')):
        group = path.relative_to(args.plans).parent.as_posix()
        if group == '.':
            group = path.stem if path.stem in fields else 'top'
        if is_plan(path):
            found.setdefault(group, []).append(path)
    groups = args.group or [*fields, 'cross']
    left = {g: len(p) for g, p in found.items() if g not in groups}
    if left:
        print('Not selected: ' + ', '.join(f'{g} ({n})' for g, n in left.items()), flush=True)
    with tempfile.TemporaryDirectory(prefix='saejae-route-', dir=play.output_root(args.out, source)) as folder:
        plans = []
        for group in dict.fromkeys(groups):
            if group == 'cross':
                own = list(joined(args, Path(folder)))
            else:
                own = [(group, p) for path in found.get(group, []) for p in unpack(path, Path(folder))]
            own = [(g, p) for g, p in own if not args.only or p.stem in args.only]
            if not own:
                raise SystemExit(f'No matching plans for {group} in {args.plans}')
            plans += own
        ready = [(group, path) for group, path in plans if 'lacks' not in load(path)]
        for group, path in ready:
            plan = load(path)
            if not args.driver:  # a wrapper knows commands play.py does not, and checks them itself
                play.validate(plan, args.stage)
            for field in play.required_maps(plan, args.stage, args.partial):
                for suffix in ('.tscn', '_data.gd'):
                    if not (source / 'maps' / (field + suffix)).is_file():
                        raise SystemExit(f'Missing map {field}{suffix}. Use --partial --group {field} until all three exist.'
                                         if not args.partial else f'Missing map {field}{suffix}.')
        if args.check:
            state = 'found, commands not checked' if args.driver else 'valid'
            print(f'{len(ready)} plans {state}: ' + ' '.join(f'{g}-{p.stem}' for g, p in ready))
            if len(ready) < len(plans):
                raise SystemExit('Not complete: cross-round is NOT COVERED.')
            return
        suite.replay(args, source, [(group.replace('/', '-'), path) for group, path in plans])


if __name__ == '__main__':
    main()
