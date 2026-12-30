#!/usr/bin/env python3
"""Replay external QA input plans in an isolated copy. No scene or save edits."""
from argparse import ArgumentParser
from datetime import datetime, timezone
from pathlib import Path
import hashlib
import json
import os
import runpy
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent
PROJECT = ROOT.parent
ADAPTER = ROOT / 'adapter.gd'
TRAVEL = ROOT / 'spring/qa-travel/play.py'
if not TRAVEL.is_file():
    TRAVEL = ROOT / 'travel.py'  # frozen replay


def game_tools():
    """Use the pad driver's copy rules without importing the other play.py by module name."""
    tools = runpy.run_path(str(TRAVEL))
    return tools['copy_project'], tools['import_copy']


def dump(path, obj):
    path.write_text(json.dumps(obj, indent=2, ensure_ascii=False) + '\n')


def fingerprint(folder):
    return {str(p.relative_to(folder)): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in sorted(folder.rglob('*')) if p.is_file()}


def validate(plan):
    if not isinstance(plan, dict) or not plan.get('runs'):
        raise SystemExit('Expected {"runs":[...]}')
    for phase in plan['runs']:
        if phase.get('start') not in ('map', 'new', 'resume') or not phase.get('steps'):
            raise SystemExit('Each run needs start=new, resume or map and a non-empty steps list.')
        if phase['start'] == 'map':
            if phase.get('map') not in ('a', 'b', 'c') or not phase.get('entry') or phase['entry'] == 'BOSS':
                raise SystemExit('Isolated map test requires map and a permitted entry.')
        elif 'entry' in phase or 'map' in phase:
            raise SystemExit('Title starts cannot override entry/map.')
        for c in phase['steps']:
            if not isinstance(c, dict) or c.get('op') not in {
                'go', 'path', 'floor', 'bridge', 'portal', 'gate', 'use', 'kick',
                'drop', 'hold', 'climb', 'assert'
            }:
                raise SystemExit('Invalid command: ' + str(c))
            if int(c.get('ticks', 1)) <= 0 or int(c.get('limit', 12000)) <= 0:
                raise SystemExit('Ticks and limits must be positive.')
            if c['op'] == 'path' and not c.get('points'):
                raise SystemExit('Empty path.')
            if c['op'] == 'climb' and not ADAPTER.is_file():
                raise SystemExit('No climb adapter at ' + str(ADAPTER))


def freeze(src, run, plan, tail=False):
    dst = run / 'project'
    copy_project, import_copy = game_tools()
    copy_project(src, dst)
    for item in ('docs', 'brief.md'):
        source = src / item
        if source.is_file():
            shutil.copyfile(source, dst / item)
        elif source.is_dir():
            shutil.copytree(source, dst / item, ignore=shutil.ignore_patterns('.git', '.godot', '*.tmp'))
    shutil.copyfile(TRAVEL, run / 'travel.py')
    for filename in ('play.py', 'transit.gd'):
        shutil.copyfile(ROOT / filename, run / filename)
    if tail:
        shutil.copyfile(ROOT / 'tail_sight.gd', run / 'tail_sight.gd')
    if any(c['op'] == 'climb' for p in plan['runs'] for c in p['steps']):
        shutil.copyfile(ADAPTER, run / 'adapter.gd')
    dump(run / 'plan.json', plan)
    hashes = fingerprint(run)
    for name in hashes:
        if name.startswith('project/'):
            source = src / Path(name).relative_to('project')
            if hashes[name] != hashlib.sha256(source.read_bytes()).hexdigest():
                raise SystemExit('Sources changed during copying: ' + str(source))
    import_copy(dst, hashes=hashes)
    return hashes


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('plan', type=Path)
    parser.add_argument('--source', type=Path, default=PROJECT)
    parser.add_argument('--render', action='store_true', help='Use real rendering for requested climb shots.')
    parser.add_argument('--tail', action='store_true', help='Observe fox sightlines and interaction focus during playback.')
    parser.add_argument('--timeout', type=int, default=1800, help='Maximum wall seconds per process.')
    args = parser.parse_args()
    plan = json.loads(args.plan.read_text())
    validate(plan)
    source = args.source.resolve()
    if not (source / 'project.godot').is_file():
        parser.error('project.godot not found')
    stamp = datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%SZ')
    run = Path(tempfile.mkdtemp(prefix=stamp + '-', suffix='-saejae'))
    print(run, flush=True)
    hashes = freeze(source, run, plan, args.tail)
    version = subprocess.check_output(['godot', '--version'], text=True).strip()
    dump(run / 'manifest.json', {'utc': stamp, 'source': str(source), 'godot': version,
                                 'render': args.render, 'sha256': hashes})
    home = run / 'profile'
    home.mkdir()
    env = dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home / 'data'),
               XDG_CACHE_HOME=str(home / 'cache'), XDG_CONFIG_HOME=str(home / 'config'))
    # Keep display authentication in the original place when using desktop rendering.
    auth = Path.home() / '.Xauthority'
    if args.render and auth.is_file():
        env.setdefault('XAUTHORITY', str(auth))
    reports = []
    for i, phase in enumerate(plan['runs']):
        folder = run / f'{i:03d}-{phase["start"]}'
        folder.mkdir()
        dump(folder / 'run.json', phase)
        args_godot = ['godot', '--fixed-fps', '60', '--path', str(run / 'project')]
        if not args.render:
            args_godot.append('--headless')
        driver = 'tail_sight.gd' if args.tail else 'transit.gd'
        args_godot.extend(['--script', str(run / driver), '--', f'--log={folder}'])
        if phase['start'] == 'map':
            args_godot.append('--entry=' + phase['entry'])
        dump(folder / 'argv.json', args_godot)
        print(f'[{i}] {phase["start"]}: {len(phase["steps"])} commands', flush=True)
        with (folder / 'engine.log').open('w') as stream:
            proc = subprocess.run(args_godot, env=env, cwd=folder, stdout=stream, stderr=subprocess.STDOUT,
                                  timeout=args.timeout)
        logs = (folder / 'engine.log').read_text(errors='replace')
        result = folder / 'result.json'
        row = json.loads(result.read_text()) if result.is_file() else {'error': 'missing report'}
        row['engine_exit'] = proc.returncode
        row['engine_error'] = 'ERROR:' in logs or 'SCRIPT ERROR' in logs
        reports.append(row)
        dump(run / 'results.json', reports)
        print(json.dumps(row, ensure_ascii=False), flush=True)
        if proc.returncode or row['engine_error'] or row['error']:
            raise SystemExit('Stopped at first failed command or engine error. See ' + str(folder))


if __name__ == '__main__':
    main()
