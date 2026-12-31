#!/usr/bin/env python3
"""Replay external QA input plans in an isolated copy. No scene or save edits."""
from argparse import ArgumentParser
from datetime import datetime, timezone
from contextlib import contextmanager
from pathlib import Path
import hashlib
import json
import os
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent
PROJECT = next((p for p in ROOT.parents if (p / 'project.godot').is_file()), None)
FIELDS = {1:list("abc"), 2:list("def"), 3:list("ghi"), 4:list("jkl"), 5:list("mno")}
ENTRIES = {"a":["start","AB"],"b":["AB","BC"],"c":["BC"],"d":["start","DE"],"e":["DE","EF"],"f":["EF"],
           "g":["start","GH"],"h":["GH","HI"],"i":["HI"],
           "j":["start","JK"],"k":["JK","KL"],"l":["KL"],"m":["start","MN"],"n":["MN","NO"],"o":["NO"]}

ADAPTER = ROOT / 'adapter.gd'
BUILDINGS = ('grotto', 'gwan', 'hongye', 'jeongja', 'seokdeung', 'seonghwang', 'waymark')


def find_project(option):
    source = (option or PROJECT)
    if source is None or not (source / 'project.godot').is_file():
        raise SystemExit('Pass --source pointing at the directory containing project.godot.')
    return source.resolve()


def output_root(option, source):
    dest = (option or Path(tempfile.gettempdir())).expanduser().resolve()
    for tree in (ROOT, source):
        if dest == tree or tree in dest.parents:
            raise SystemExit('Choose --out outside the source and QA directories.')
    dest.mkdir(mode=0o700, parents=True, exist_ok=True)
    return dest


@contextmanager
def display_lock(render):
    if not render:
        yield
        return
    import fcntl
    default = Path(tempfile.gettempdir()) / f'saejae-qa-display-{os.getuid()}.lock'
    lock = Path(os.environ.get('SAEJAE_QA_DISPLAY_LOCK', str(default)))
    flags = os.O_WRONLY | os.O_CREAT | getattr(os, 'O_NOFOLLOW', 0)
    with os.fdopen(os.open(lock, flags, 0o600), 'a') as stream:
        fcntl.flock(stream, fcntl.LOCK_EX)
        yield


def required_maps(plan, stage, partial):
    if not partial:
        return FIELDS[stage]
    direct = {phase['map'] for phase in plan['runs'] if phase['start']=='map'}
    crossing = any(c['op']=='portal' for phase in plan['runs'] for c in phase['steps'])
    if len(direct)!=1 or crossing or any(p['start']=='new' for p in plan['runs']):
        raise SystemExit('Partial checks require a direct single-map start. Only same-profile resumes are allowed.')
    return sorted(direct)


def dump(path, obj):
    path.write_text(json.dumps(obj, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')


def fingerprint(folder):
    return {str(p.relative_to(folder)): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in sorted(folder.rglob('*')) if p.is_file()}


def validate(plan, stage):
    if not isinstance(plan, dict) or not plan.get('runs'):
        raise SystemExit('Expected {"runs":[...]}')
    for i,phase in enumerate(plan['runs']):
        if phase.get('start') == 'resume' and not i:
            raise SystemExit('A resume needs a previous phase in this isolated run.')
        # S5 has no errand, so quest_only there means nothing at all was collected.
        if phase.get('quest_only') and stage not in (2,3,4,5):
            raise SystemExit('quest_only applies to S2 through S5.')
        if any(k in phase for k in ('fields','stage','first_map','tail')):
            raise SystemExit('Use command-line options for stage, fields and tail.')
        if not isinstance(phase.get("steps"), list):
            raise SystemExit('steps must be a non-empty list.')
        if phase.get('start') not in ('map', 'new', 'resume') or not phase.get('steps'):
            raise SystemExit('Each run needs start=new, resume or map and a non-empty steps list.')
        if phase['start'] == 'map':
            if phase.get('map') not in FIELDS[stage] or phase.get('entry') not in ENTRIES[phase['map']] + [phase['map']+'_prayer']:
                raise SystemExit('Isolated map test requires map and a permitted entry.')
        elif 'entry' in phase or 'map' in phase:
            raise SystemExit('Title starts cannot override entry/map.')
        for c in phase['steps']:
            if not isinstance(c, dict) or c.get('op') not in {
                'go', 'path', 'floor', 'bridge', 'portal', 'gate', 'use',
                'drop', 'hold', 'climb', 'assert', 'clearing', 'observe', 'face'
            }:
                raise SystemExit('Invalid command: ' + str(c))
            if int(c.get('ticks', 1)) <= 0 or int(c.get('limit', 12000)) <= 0:
                raise SystemExit('Ticks and limits must be positive.')
            if c['op'] == 'path' and not c.get('points'):
                raise SystemExit('Empty path.')
            if c['op'] in ('clearing', 'observe') and (not c.get('id') or (c['op'] == 'clearing' and not c.get('target')) or stage not in (2, 3, 4, 5)):
                raise SystemExit('Use a stage feature and, for clearing, an enemy candidate site.')
            if c['op'] == 'climb' and not ADAPTER.is_file():
                raise SystemExit('No climb adapter at ' + str(ADAPTER))


def project_parts(src):
    # Pre-vista maps may have pieces alone. The shrine and cave scenes need the full set.
    if (src / 'art/a/a_cave.tscn').is_file() or any((src / part).exists() for part in BUILDINGS):
        for part in ('pieces', *BUILDINGS):
            if not (src / part).is_dir():
                raise ValueError(f'Missing runtime directory: {src / part}')
    return ('main.tscn', 'project.godot', 'maps', 'src', 'fonts', 'art', 'pieces', *BUILDINGS)


def copy_project(src, dst):
    dst.mkdir()
    for item in project_parts(src):
        source = src / item
        if source.is_file():
            shutil.copyfile(source, dst / item)
        elif source.is_dir():
            # An editor-opened source has generated sidecars. A font .import
            # points into .godot/imported, which this source-only run omits.
            ignored = ['.git', '.godot', '*.tmp']
            if item in ('maps', 'src', 'fonts'):
                ignored += ['*.gd.uid', '*.ttf.import']
            shutil.copytree(source, dst / item, ignore=shutil.ignore_patterns(*ignored))
    for name,digest in fingerprint(dst).items():
        if digest != hashlib.sha256((src / name).read_bytes()).hexdigest():
            raise SystemExit('Sources changed during copying: ' + name)


def freeze(src, run, plan, pad=False):
    copy_project(src, run / 'project')
    for filename in ('play.py', 'transit.gd', 'tail_sight.gd', 'spring.gd'):
        shutil.copyfile(ROOT / filename, run / filename)
    if pad:
        shutil.copyfile(ROOT / 'pad.gd', run / 'pad.gd')
    if any(c['op'] == 'clearing' for p in plan['runs'] for c in p['steps']):
        shutil.copyfile(ROOT / 'clearing.gd', run / 'clearing.gd')
    if any(c['op'] == 'climb' for p in plan['runs'] for c in p['steps']):
        shutil.copyfile(ADAPTER, run / 'adapter.gd')
    dump(run / 'plan.json', plan)
    return fingerprint(run)


def changed(run, hashes):
    return [name for name,digest in hashes.items() if hashlib.sha256((run / name).read_bytes()).hexdigest() != digest]


def import_assets(run, hashes, env, timeout, *, project=None, godot='godot'):
    """An .import sidecar points into .godot/imported, which copies never carry. Build it in this run's
    project only, after the fingerprint, so project_sha256 still covers source files alone."""
    project = project or run / 'project'
    if not any(project.rglob('*.import')) and not any(project.rglob('*.glb')):
        return
    print('Importing assets into this copy', flush=True)
    log = run / 'import.log'
    with log.open('w') as stream:
        proc = subprocess.run([godot,'--headless','--path',str(project),'--import'], env=env, cwd=run,
                              stdout=stream, stderr=subprocess.STDOUT, timeout=timeout)
    if proc.returncode or 'ERROR:' in log.read_text(errors='replace'):
        raise SystemExit('Asset import failed. See ' + str(log))
    if changed(run, hashes):
        raise SystemExit('Asset import changed frozen files: ' + ', '.join(changed(run, hashes)))


def import_copy(project, timeout=1800, hashes=None, *, godot='godot'):
    """Prepare a fresh QA copy before a scene load, preserving its pre-import manifest."""
    run = project.parent
    if hashes is None:
        hashes = {f'{project.name}/{key}': value for key, value in fingerprint(project).items()}
    with tempfile.TemporaryDirectory(dir=run) as home:
        env = dict(os.environ, HOME=home, XDG_DATA_HOME=home+'/data',
                   XDG_CACHE_HOME=home+'/cache', XDG_CONFIG_HOME=home+'/config')
        import_assets(run, hashes, env, timeout, project=project, godot=godot)


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('plan', type=Path)
    parser.add_argument('--source', type=Path, help='Default: nearest ancestor with project.godot.')
    parser.add_argument('--out', type=Path, help='Parent of the new isolated run folder. Defaults to system temporary storage.')
    parser.add_argument('--render', action='store_true', help='Use real rendering for requested climb shots.')
    parser.add_argument('--tail', action='store_true', help='Observe fox sightlines and interaction focus during playback.')
    parser.add_argument('--timeout', type=int, default=1800, help='Maximum wall seconds per process.')
    parser.add_argument('--pad',action='store_true',help='Use InputEventJoypadMotion/Button bindings and check raw strengths.')
    parser.add_argument('--stage',type=int,choices=tuple(FIELDS),default=2)
    parser.add_argument('--partial',action='store_true',help='Direct one-map checks with no portals while sibling maps are unavailable.')
    args = parser.parse_args()
    plan = json.loads(args.plan.read_text(encoding='utf-8'))
    validate(plan,args.stage)
    if args.stage >= 3 and not args.pad and any(c['op'] == 'clearing' for r in plan['runs'] for c in r['steps']):
        parser.error('Arena checks from stage 3 on require --pad for contact and movement measurements.')
    source = find_project(args.source)
    output = output_root(args.out, source)
    required = required_maps(plan, args.stage, args.partial)
    for field in required:
        for suffix in ('.tscn','_data.gd'):
            if not (source / 'maps' / (field+suffix)).is_file():
                parser.error('Missing map '+field+suffix+' for stage '+str(args.stage))
    stamp = datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%SZ')
    run = Path(tempfile.mkdtemp(prefix=f'{stamp}-s{args.stage}-', dir=output))
    print(run, flush=True)
    hashes = freeze(source, run, plan, args.pad)

    home = run / 'profile'
    home.mkdir()
    env = dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home / 'data'),
               XDG_CACHE_HOME=str(home / 'cache'), XDG_CONFIG_HOME=str(home / 'config'))
    env['TMPDIR']=str(home)
    env['PYTHONDONTWRITEBYTECODE']='1'
    env['XDG_STATE_HOME']=str(home / 'state')
    if not args.render:
        for key in ('DISPLAY','WAYLAND_DISPLAY','XAUTHORITY'):
            env.pop(key,None)
        (home / 'runtime').mkdir(mode=0o700)
        env['XDG_RUNTIME_DIR']=str(home / 'runtime')
    version = subprocess.check_output(['godot', '--version'], text=True,env=env,cwd=home).strip()
    dump(run / 'manifest.json', {'utc':stamp,'godot':version,'stage':args.stage,
         'render':args.render,'tail':args.tail,'pad':args.pad,'partial':args.partial,'sha256':hashes})
    # Keep display authentication in the original place when using desktop rendering.
    auth = Path.home() / '.Xauthority'
    if args.render and auth.is_file():
        env.setdefault('XAUTHORITY', str(auth))
    import_assets(run, hashes, env, args.timeout)
    reports = []
    for i, phase in enumerate(plan['runs']):
        folder = run / f'{i:03d}-{phase["start"]}'
        folder.mkdir()
        dump(folder / 'run.json', dict(phase,fields=FIELDS[args.stage],stage=args.stage,
                                       first_map=FIELDS[args.stage][0],tail=args.tail))
        args_godot = ['godot', '--fixed-fps', '60', '--path', str(run / 'project')]
        if not args.render:
            args_godot.append('--headless')
        driver = 'pad.gd' if args.pad else 'spring.gd'
        args_godot.extend(['--script', str(run / driver), '--', f'--log={folder}',f'--stage={args.stage}'])
        if phase['start'] == 'map':
            args_godot.append('--entry=' + phase['entry'])
        dump(folder / 'argv.json', args_godot)
        print(f'[{i}] {phase["start"]}: {len(phase["steps"])} commands', flush=True)
        with display_lock(args.render), (folder / 'engine.log').open('w') as stream:
            proc = subprocess.run(args_godot, env=env, cwd=folder, stdout=stream, stderr=subprocess.STDOUT,
                                  timeout=args.timeout)
        logs = (folder / 'engine.log').read_text(errors='replace')
        result = folder / 'result.json'
        row = json.loads(result.read_text()) if result.is_file() else {'error': 'missing report'}
        row['engine_exit'] = proc.returncode
        row['engine_error'] = 'ERROR:' in logs or 'SCRIPT ERROR' in logs
        other_save = any(p.name in (f's{other}.json', f's{other}.json.tmp')
                         for p in home.rglob('s*.json*') for other in FIELDS if other != args.stage)
        if other_save:
            row['error']='save leaked outside selected stage'
        if any(home.rglob(f's{args.stage}.json.tmp')):
            row['error']='temporary save left behind'
        if changed(run, hashes):
            row['error']='frozen source changed during playback'
        if (folder / 'audit.json').is_file():
            row['audit']=json.loads((folder / 'audit.json').read_text())
        else:
            row['error']=row.get('error') or 'audit missing'
        reports.append(row)
        dump(run / 'results.json', reports)
        print(json.dumps(row, ensure_ascii=False), flush=True)
        if proc.returncode or row['engine_error'] or row['error'] or row['step'] != len(phase['steps']) - 1:
            raise SystemExit('Stopped at first failed command or engine error. See ' + str(folder))


if __name__ == '__main__':
    main()
