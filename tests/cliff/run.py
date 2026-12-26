"""Replay a route with matched wall inspections in a fresh external directory."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

from report import digest, summarize

HERE = Path(__file__).resolve().parent


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--tests', type=Path, default=HERE.parent)
    parser.add_argument('--source', type=Path)
    parser.add_argument('--plan', type=Path, default=HERE / 'cliff.json')
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--render', action='store_true')
    parser.add_argument('--compare', type=Path, help='Previous run directory with summary.json')
    args = parser.parse_args()
    tests = args.tests.resolve()
    source = (args.source or tests.parent).resolve()
    out = args.out.resolve()
    sys.path.insert(0, str(tests))
    from play import dump, freeze, validate

    plan = json.loads(args.plan.read_text())
    validate(plan)
    run, = plan['runs']
    if not (source / 'project.godot').is_file() or source in out.parents:
        parser.error('Choose a Godot source project and an output path outside it.')
    out.mkdir(parents=True)
    home, work = out / 'profile', out / 'play'
    files = freeze(source, out, plan)
    for name in ('cliff.gd', 'relief.gd'):
        shutil.copyfile(HERE / name, out / name)
        files[name] = digest(out / name)
    home.mkdir()
    work.mkdir()
    dump(work / 'run.json', run)
    dump(out / 'manifest.json', files)

    env = dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home / 'data'),
               XDG_CONFIG_HOME=str(home / 'config'), XDG_CACHE_HOME=str(home / 'cache'))
    auth = Path.home() / '.Xauthority'
    if auth.is_file():
        env.setdefault('XAUTHORITY', str(auth))
    cmd = ['godot', '--fixed-fps', '60', '--path', str(out / 'project'), '--resolution', '1280x720']
    if args.render:
        cmd.extend(['--audio-driver', 'Dummy', '--rendering-method', 'gl_compatibility',
                    '--disable-render-loop'])
    else:
        cmd.append('--headless')
    cmd.extend(['--script', str(out / 'cliff.gd'), '--', '--log=' + str(work)])
    if 'entry' in run:
        cmd.append('--entry=' + run['entry'])
    log = out / 'engine.log'
    with log.open('w') as stream:
        rc = subprocess.run(cmd, cwd=out, env=env, stdout=stream, stderr=subprocess.STDOUT,
                            timeout=1800).returncode
    if rc or 'ERROR:' in log.read_text() or not (work / 'result.json').is_file():
        sys.exit('Engine error. See ' + str(log))

    with (work / 'events.jsonl').open() as stream:
        fields = sorted({item['map'] for item in map(json.loads, stream) if item['event'] == 'wall_geometry'})
    if not fields:
        sys.exit('No walls surveyed. See ' + str(work / 'events.jsonl'))
    profile = ['godot', '--headless', '--path', str(out / 'project'), '--script', str(out / 'relief.gd'),
               '--', str(out / 'relief.json'), *fields]
    with log.open('a') as stream:
        rc = subprocess.run(profile, cwd=out, env=env, stdout=stream, stderr=subprocess.STDOUT,
                            timeout=180).returncode
    if rc or 'ERROR:' in log.read_text() or not (out / 'relief.json').is_file():
        sys.exit('Wall geometry error. See ' + str(log))

    summary = summarize(out, args.render)
    if args.compare:
        base = json.loads((args.compare / 'summary.json').read_text())
        for key in ('hashes', 'ticks', 'frames_sha256', 'relief_sha256', 'climbs', 'fields', 'boss_events'):
            if summary[key] != base[key]:
                summary['errors'].append(['mismatch', key])
        for name in set(summary['images']) | set(base['images']):
            def observation(report):
                return {k: v for k, v in report['images'].get(name, {}).items() if k != 'png_sha256'}
            if observation(summary) != observation(base):
                summary['errors'].append(['mismatch', name])
    dump(out / 'summary.json', summary)
    for k, v in summary['fields'].items():
        print(k, v['section_count'], 'sections,', v['supported'], 'supported,', v['clear'], 'clear')
    for c in summary['climbs']:
        print(c['id'], c['ticks'], 'climb ticks', c['topped_m'], 'm', len(c['pairs']), 'paired views')
    if summary['errors']:
        sys.exit('Failed checks. See ' + str(out / 'summary.json'))


if __name__ == '__main__':
    main()
