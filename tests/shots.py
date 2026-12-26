"""Replay a single direct map plan and capture marked steps in an isolated profile."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys

here = Path(__file__).resolve().parent
tests = here
sys.path.insert(0,str(tests))
from play import dump, validate

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('plan', type=Path)
p.add_argument('--source', type=Path, default=tests.parent)
p.add_argument('--out', type=Path, required=True)
p.add_argument('--only', nargs='+')
p.add_argument('--resolution', default='1280x720')
args = p.parse_args()
plan = json.loads(args.plan.read_text())
validate(plan)
run, = plan['runs']
if run['start'] != 'map':
    p.error('Use a single isolated map plan.')
shots = [s['shot'] for s in run['steps'] if 'shot' in s]
selected = set(args.only or shots)
if len(set(shots)) != len(shots) or not selected or selected - set(shots):
    p.error('Capture names must be distinct. Choose from ' + repr(shots))
dest, source = args.out.resolve(), args.source.resolve()
dest.mkdir(parents=True)
project = dest/'project'
project.mkdir()
profile = dest/'profile'
profile.mkdir()
for name in ['src','maps','main.tscn','project.godot','fonts','art','pieces']:
    src = source/name
    if src.is_file(): shutil.copyfile(src,project/name)
    elif src.is_dir(): shutil.copytree(src,project/name,ignore=shutil.ignore_patterns('.git','.godot','*.tmp'))
for script in [here/'walk_views.gd',tests/'transit.gd',tests/'adapter.gd']:
    shutil.copyfile(script,dest/script.name)
field = run['map']
folder = dest/'000-map'
folder.mkdir()
dump(folder/'run.json',run)
env=dict(os.environ, HOME=str(profile),XDG_DATA_HOME=str(profile/'data'),
         XDG_CACHE_HOME=str(profile/'cache'),XDG_CONFIG_HOME=str(profile/'config'),
         QA_SHOTS=','.join(sorted(selected)))
auth = Path.home()/'.Xauthority'
if auth.is_file(): env.setdefault('XAUTHORITY',str(auth))
cmd = ['godot','--path',str(project),'--fixed-fps','60','--audio-driver','Dummy',
       '--disable-render-loop','--rendering-method','gl_compatibility','--resolution',args.resolution,
       '--script',str(dest/'walk_views.gd'),'--','--log='+str(folder),'--entry='+run['entry']]
log=folder/'engine.log'
with log.open('w') as stream:
    proc = subprocess.run(cmd,env=env,cwd=folder,stdout=stream,stderr=subprocess.STDOUT,timeout=900)
if proc.returncode or 'ERROR:' in log.read_text() or 'SCRIPT ERROR' in log.read_text():
    raise SystemExit(f'Engine or plan failed. Inspect {log}')
events=[json.loads(line) for line in (folder/'events.jsonl').read_text().splitlines()]
marked=[r for r in events if r['event']=='shot']
if {r['data']['name'] for r in marked} != selected or not all((folder/(s+'.png')).stat().st_size>0 for s in selected):
    raise SystemExit('Missing shots')
dump(dest/'shots.json',{'map':field,
    'data_sha256':hashlib.sha256((project/'maps'/f'{field}_data.gd').read_bytes()).hexdigest(),
    'plan_sha256':hashlib.sha256(args.plan.read_bytes()).hexdigest(),
    'frames_sha256':hashlib.sha256((folder/'frames.jsonl').read_bytes()).hexdigest(),
    'shots':marked})
print(field,folder,sorted(selected))
