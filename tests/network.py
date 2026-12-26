"""Isolated route segment probes. Use play.py for continuous player journeys."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

TESTS = Path(__file__).resolve().parent
CASES = {
    'floor': ('abc', {}),
    'joins': ('abc', {}),
    'slope': ('b', {'ONLY': 'b_f20'}),
    'walls': ('abc', {}),
    'tops': ('abc', {}),
    'opened': ('a', {'ONLY': 'a_f3'}),
    'descent': ('a', {'ONLY': 'a_f8~a_f3', 'MODE': 'joins', 'CLOSED': 'yes'}),
}


def run(folder, mode, letter):
    name = f'{mode}-{letter}'
    profile = folder / name
    profile.mkdir()
    report = folder / (name + '.jsonl')
    env = dict(os.environ, HOME=str(profile), FIELD=letter, CARRY='yes',
               CLOSED='', MODE=mode, ONLY='', REPORT=str(report),
               XDG_CACHE_HOME=str(profile / 'cache'), XDG_CONFIG_HOME=str(profile / 'config'),
               XDG_DATA_HOME=str(profile / 'data'))
    env.update(CASES[mode][1])
    log = folder / (name + '.log')
    with log.open('w') as stream:
        result = subprocess.run(['godot', '--headless', '--fixed-fps', '60', '--path',
                                 str(folder / 'project'), '--script', str(folder / 'network.gd')],
                                env=env, stdout=stream, stderr=subprocess.STDOUT, timeout=900)
    rows = [json.loads(line) for line in report.read_text().splitlines()] if report.exists() else []
    bad = [row['id'] for row in rows if not row['ok'] or row['lost']]
    ok = rows and not (result.returncode or 'ERROR:' in log.read_text() or bad)
    if mode == 'slope':
        expected = {'+', '-'} | {f'{x} {way}' for x in (-1.0, -0.5, 0.5, 1.0)
                                 for way in ('ascent', 'descent')}
        directions = {r['direction'] for r in rows if r['id'] == 'b_f20'}
        ok = ok and len(rows) == len(expected) and directions == expected
        for row in rows:
            print(row['direction'], row['why'] or 'ok', 'air', row['air'],
                  'peak_deg', round(row['max_underfoot'], 2), 'at', row['steep_at'])
    print(name, len(rows), 'PASS' if ok else 'FAIL', *bad, flush=True)
    return bool(ok)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--source', type=Path, default=TESTS.parent)
    parser.add_argument('--field', choices=list('abc'))
    parser.add_argument('modes', nargs='*')
    args = parser.parse_args()
    modes = args.modes or [name for name in CASES if name != 'slope']
    if any(m not in CASES for m in modes):
        parser.error('Modes are ' + ', '.join(CASES))
    jobs = [(m, letter) for m in modes for letter in CASES[m][0]
            if not args.field or args.field == letter]
    if not jobs:
        parser.error('No probes on this field')
    folder = Path(tempfile.mkdtemp(prefix='saejae-network-'))
    print(folder, flush=True)
    project = folder / 'project'
    project.mkdir()
    for item in ['project.godot', 'maps', 'src', 'main.tscn', 'fonts', 'pieces', 'art']:
        path = args.source / item
        if path.is_file():
            shutil.copyfile(path, project / item)
        elif path.is_dir():
            shutil.copytree(path, project / item)
    shutil.copyfile(TESTS / 'network.gd', folder / 'network.gd')
    return 0 if all([run(folder, mode, letter) for mode, letter in jobs]) else 1


if __name__ == '__main__':
    raise SystemExit(main())
