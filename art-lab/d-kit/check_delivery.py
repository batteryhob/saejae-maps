"""Quick local cross-check of the distributed review kit and recorded measurements.
Only uses the Python standard library. Run without -O. Does not launch Godot.
"""
import csv, json, hashlib, sys
from pathlib import Path
from collections import Counter
if not __debug__:
    sys.exit('Run without -O')
root=Path(__file__).resolve().parent
def read(p):
    return (root/p).read_text(encoding="utf-8-sig")
def rows(p):
    with (root/p).open(encoding="utf-8-sig",newline="") as src:
        return list(csv.DictReader(src))
def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
files={}
for entry in read('patch.sha256').splitlines():
    sha,name=entry.split('  ',1)
    f=root/'patch'/name
    assert f.is_file() and sha==digest(f),name
    files[f.relative_to(root/'patch').as_posix()]=sha
assets=rows('audit/files.csv')
assert len(assets)==195 and len(files)==329
for row in assets:
    key=row['리소스'].removeprefix('res://')
    assert files[key]==row['SHA256'],key
for row in rows('generators/newmount/model-check.csv'):
    assert files[row['경로'].removeprefix('res://')]==row['키트 SHA256']==row['재생성 SHA256']
groups=rows('audit/groups.csv')
assert len(groups)==30 and sum(int(r['모델 수']) for r in groups)==87
assert sum(int(r['파일 수']) for r in groups)==195
print('OK   patch 329, meshes 195, distinct models 87, groups 30')
m='qa/movement/results/'
for entry in read(m+'visual.sha256').splitlines():
    sha,name=entry.split('  ',1)
    assert name in files and files[name]==sha,name
assert read(m+'raw.game.sha256')==read(m+'run.game.sha256')
assert json.loads(read(m+'result.json'))['matches']
assert read('evidence/prop/art.txt')==read('evidence/prop/raw.txt')
assert read('qa/path/trial/raw.txt')==read('qa/path/trial/summer.txt')
print('OK   action replays, prop states, traverse sample logs')
ledger=json.loads(read('patch/art/d/site/ledger.json'))
totals=Counter(r[0] for v in ledger.values() for r in v)
assert totals=={r['form']:int(r['count']) for r in rows('out/distribution.csv')}
assert totals=={r['family']:int(r['roots']) for r in rows('out/ledger-audit.csv')}
assert totals==Counter(r['group'] for r in rows('evidence/field/niches.csv'))
assert sum(totals.values())==7664 and totals['zelkova']==64
for key in ['field.gd','site/ledger.json']:
    assert files['art/d/'+key] in read('qa/ownership/full.log')
print('OK   placement ledger, distance bands and tree assignments')
poses=rows('out/poses.csv')
assert len(poses)==150 and len(rows('out/near.csv'))==120
keys={(r['season'],r['id']):r for r in poses}
assert len(keys)==150
for r in poses:
    x=keys['raw',r['id']]
    assert all(r[k]==x[k] for k in ['position','camera','rotation','grounded','state'])
assert len(rows('evidence/style/states.csv'))==56
assert len(rows('evidence/style/summary.csv'))==56
assert len(read('evidence/channels/plates.sha256').splitlines())==12
print('OK   30 reference and 120 painted frames, 56 layer and 12 probe renders')
for season in ['spring','summer','autumn','winter']:
    for folder,n in [('newcreek',100),('rushes',300)]:
        motion=rows(f'evidence/{folder}/{season}-log.csv')
        assert len(motion)==n and all(r['floor']=='True' and int(r['tick'])==3*(int(r['frame'])+1) for r in motion)
assert len(rows('evidence/newcreek/review-poses.csv'))==400
print('OK   4 × 5 s new and 4 × 15 s earlier motion logs')

# Confirm the recorded default-off smoke pass and paired captures are present.
seasons={'spring','summer','autumn','winter'}
log=read('evidence/default/modes.log').splitlines()
assert {f'BRUSH_OK {s} initial=off styles=off B=medium,bold,off surface=on' for s in seasons} == set(log)
report=rows('evidence/default/replay.csv')
assert len(report)==4 and {row['season'] for row in report}==seasons
for row in report:
    assert float(row['rgb_mean_change_medium'])>5
    assert float(row['rgb_mean_change_off_again'])<1
print('OK   default off, optional B cycle, four seasons')

# D retest. Check the records shipped with the kit without third-party modules.
rings=rows('qa/roots/reference/native.csv')
assert len(rings)==15019 and all(max(float(r[k]) for k in ('after_m','near_ring_m','mid_ring_m'))<=0 for r in rings)
assert sum(int(r['ring_vertices']) for r in rings)==1162095
assert len(rows('qa/roots/reference/moves.csv'))==3
section=rows('qa/water/sections.csv')
assert len(section)==265 and sum(float(r['wet_minus_trail_m'])>0 for r in section)==107
assert min(float(r['dry_width_m']) for r in section)==2.4
assert read('qa/water/patch/art/d/site/brook.gdshaderinc')==read('patch/art/d/site/brook.gdshaderinc')
assert len(rows('qa/winter-lod/regions.csv'))==8
assert 'FRAGCOORD' not in read('patch/art/d/view/clear.gdshaderinc')
assert len([p for p in (root/'patch/art/d').rglob('*.gdshader*') if 'body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)' in p.read_text()])==12
measure=json.loads(read('qa/retake/results/dither.json'))
assert measure['shelf-old']['limb']['uv']>.5 and abs(measure['shader']['limb']['uv'])<.04
import subprocess,sys
subprocess.run([sys.executable,'-B',str(root/'qa/retake/check.py')],check=True)
print('OK   matched retakes, 3 moved trees, 15,019 seasonal root records, 265 sections, winter distance checks')

# Regional tree assignments in the new D art layer.
overrides=json.loads(read('patch/art/d/site/silhouettes.json'))
xy={(r[1],r[2]):r for group in ledger.values() for r in group if r[0] in ('oak','deciduous','pine','willow','zelkova','birch','hornbeam')}
assert len(xy)==4731 and len(overrides)==len(set(tuple(e[:2]) for e in overrides))==3267
assert all((x,z) in xy and model in (0,1,2) and shape in (0,1,2) for x,z,model,rot,shape in overrides)
assert sum(xy[x,z][5]!=model for x,z,model,rot,shape in overrides)==2313
assert sum(xy[x,z][4]!=rot for x,z,model,rot,shape in overrides)==1255
assert sum(shape>0 for x,z,model,rot,shape in overrides)==1481
counts=rows('qa/neighbors/counts.csv')
assert len(counts)==8 and {(v['season'],v['radius_m']) for v in counts}=={(s,d) for s in seasons for d in ['6','8']}
assert all(int(v['trees'])==4731 and int(v['poses_checked'])==18924 and int(v['same_model_and_profile_after'])==0 for v in counts)
assert all(int(v['same_model_after'])==0 for v in counts if v['radius_m']=='6')
assert sum(int(v['same_model_after']) for v in counts if v['radius_m']=='8')==156
photos=rows('qa/neighbors/photos.csv')
assert len(photos)==22 and all(float(v[k])<.001 for v in photos for k in ('actor_error_m','camera_error_m','turn_error_deg'))
frames=rows('qa/neighbors/film.csv')
assert len(frames)==160
for place,first in [('shelf',332),('snow',213)]:
    assert [int(r['index']) for r in frames if r['spot']==place]==list(range(first,first+80))
assert all(int(r['tick'])==3*(int(r['index'])+1) for r in frames+photos)
print('OK   4,731 trees, four seasons, 22 matching views, 2 x 80 frame camera paths')
