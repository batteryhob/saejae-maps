#!/usr/bin/env python3
"""Read a prepared Godot D project. No map changes, no scene placement or rendering."""
from __future__ import annotations

import argparse
import csv
import hashlib
import json
import os
from collections import defaultdict
from pathlib import Path
import subprocess
import tempfile


TREES = {'zelkova':'느티나무', 'hornbeam':'서어나무', 'willow':'버드나무형', 'pine':'소나무', 'oak':'참나무 계열', 'cherry':'산벚나무 계열', 'maple':'붉은 단풍', 'gold':'황엽수'}
LOW={'rockfern':'바위손·부처손형','clubmat':'구실사리형','hosta':'비비추형','rhodo':'꼬리진달래형','daylily':'원추리형'}
SMALL = {**LOW, 'azalea':'봄꽃 관목', 'fern':'고사리류', 'grass':'들풀 묶음', 'silver':'억새', 'flower':'분홍·백색 들꽃', 'yellow':'양지꽃 모티브'}
SPECIAL = {'bamboo':'대나무 군락','berry':'붉은 열매 관목'}
ROCKS = {'talus':'너덜','gravel':'자갈밭','bedrock':'물가 너럭암','tor':'풍화암 덩이', 'slab':'너럭바위', 'stream':'시냇돌', 'shard':'각진 파편석'}
NAMES = {**TREES, **SMALL, **SPECIAL, **ROCKS, 'reed':'달뿌리풀 모티브', 'birch':'물박달나무 모티브'}
SOURCES = ['maps/d_data.gd','src/geo/solids.gd','src/geo/wall.gd','art/d/field.gd']
LABELS = {'trees':'교목','low':'하층 식생·풀','feature':'전용 식생','stone':'장식석'}


def catalog(expanded):
    for key in (*TREES, *SMALL):
        if not expanded and (key in LOW or key in ('zelkova', 'willow', 'hornbeam')):
            continue
        for variant in range(3):
            for lod in range(2 if key in LOW else 3):
                yield f'plants/{key}_{lod}_{variant}.res', key, variant, lod, 'trees' if key in TREES else 'low'
    for key in SPECIAL:
        yield f'art/d/looks/{key}.res', key, 0, None, 'feature'
    yield 'art/d/looks/maple_0_1.res', 'maple', 'crest', None, 'trees'
    if expanded:
        for key, levels, group in [('reed',2,'low'), ('birch',3,'trees')]:
            for variant in range(3):
                for lod in range(levels):
                    yield f'art/d/{key}/{key}_{lod}_{variant}.res', key, variant, lod, group
        for key in ROCKS:
            for variant in range(3):
                yield f'art/d/stone/{key}_{variant}.res', key, variant, None, 'stone'


def run_engine(project, godot):
    with tempfile.TemporaryDirectory() as d:
        path = Path(d).resolve()
        target = path/'result.json'
        env = os.environ.copy()
        env.update(HOME=str(path), XDG_CONFIG_HOME=str(path/'cfg'), XDG_CACHE_HOME=str(path/'cache'), XDG_DATA_HOME=str(path/'data'))
        proc = subprocess.run([godot,'--headless','--path',str(project),'--script',
                               str(Path(__file__).with_name('inspect_mesh.gd').resolve()),'--',str(target)],
                              env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=120)
        if proc.returncode or 'ERROR:' in proc.stdout or not target.exists():
            raise SystemExit(proc.stdout or 'Godot 검사 실패')
        return json.loads(target.read_text(encoding='utf-8'), parse_float=lambda s:round(float(s),5))


def sha256(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def write_table(out, rows):
    with out.open('w', encoding='utf-8-sig', newline='') as f:
        writer=csv.DictWriter(f, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)


def run(project, out, godot, baseline):
    if project==out or project in out.parents:
        raise SystemExit('출력 경로는 게임 프로젝트 밖으로 지정하세요.')
    if not (project/'project.godot').exists() or not (project/'.godot/imported').exists():
        raise SystemExit('Godot에 가져오기를 완료한 게임 프로젝트가 필요합니다.')
    report = run_engine(project, godot)
    source = {r['path'][6:]:r for r in report.pop('meshes')}
    expected = list(catalog(not baseline))
    paths = {i[0] for i in expected}
    missing, extra = sorted(paths - set(source)), sorted(set(source) - paths)
    if missing or extra:
        raise SystemExit(f'에셋 목록 불일치. 누락 {missing}, 미등록 {extra}')
    assets=[]
    rows=[]
    bark=defaultdict(list)
    whole=defaultdict(list)
    groups=defaultdict(list)
    for path, key, variant, lod, category in expected:
        data=source[path]
        model=f'{key}_{variant}'
        data.update(key=key, label=NAMES[key], variant=variant, lod=lod, model=model, group=category, sha256=sha256(project/path))
        assets.append(data)
        groups[key].append(data)
        whole[data['geometry_hash']].append(path)
        if category=='trees' and lod in (None,0):
            bark_key=next(s['vertex_hash'] for s in data['surfaces'] if 'bark' in s['name'] or s['material'].endswith('bark.tres'))
            bark[bark_key].append(model)
        x,y,z=data['size_m']
        rows.append({'분류':LABELS[category],'종류':NAMES[key],'키':key,'모델':model,'LOD':lod if lod!=None else '단일',
                     '삼각형':data['triangles'],'정점':data['vertices'],'표면':len(data['surfaces']),
                     '폭_m':x,'높이_m':y,'깊이_m':z,'리소스':data['path'],
                     '재질':', '.join(s['material'] for s in data['surfaces']),'SHA256':data['sha256']})
    def summarize(items):
        return {'classes':len({d['key'] for d in items}),'models':len({d['model'] for d in items}),'files':len(items),
                'triangles_by_lod': {str(lod) if lod!=None else 'single':sum(d['triangles'] for d in items if d['lod']==lod) for lod in [0,1,2,None]},
                'unique_mesh_buffers':len({d['geometry_hash'] for d in items})}
    report['version_sources']={name:sha256(project/name) for name in SOURCES}
    report['by_class']={key:{'name':NAMES[key],**summarize(items)} for key,items in groups.items()}
    terrain=report['map']
    boulders=[d for d in terrain['solids'] if d['kind']=='boulder']
    report['summary']={
        'flora':summarize([d for d in assets if d['group']!='stone']),
        'stone':summarize([d for d in assets if d['group']=='stone']),
        'tree_model_count':sum(len(v) for v in bark.values()),'unique_tree_bark_buffers':len(bark),
        'shared_tree_bark':[v for v in bark.values() if len(v)>1],
        'identical_geometry':[v for v in whole.values() if len(v)>1],
        'boulder_rows':len(boulders), 'boulder_placements':sum(d['count'] for d in boulders),
        'boulder_collision_triangles':sum(d['collision_triangles'] for d in boulders),
        'carried_stone':len(terrain['carried_stone']),
        'wall_collision_triangles':sum(sum(wall['collision_triangles'].values()) for wall in terrain['walls']),
        'walls':len(terrain['walls']),'relief':sum(sum(wall['relief'].values()) for wall in terrain['walls']),
        'slick':sum(wall['slick_count'] for wall in terrain['walls']), 'kickrock':len(terrain['kickrock']),
    }
    report['assets']=assets
    out.mkdir(exist_ok=True,parents=True)
    write_table(out/'walls.csv', [
        {'원맵 ID':item['id'],'바위턱_cone':item['relief'].get('cone',0),'바위턱_fan':item['relief'].get('fan',0),
         '늑골_rib':item['relief'].get('rib',0),'홈_groove':item['relief'].get('groove',0),
         '미끄럼 영역':item['slick_count'],'등반면 삼각형':item['collision_triangles'].get('grip',0),
         '미끄럼면 삼각형':item['collision_triangles'].get('slick',0)}
        for item in terrain['walls']])
    (out/'inventory.json').write_text(json.dumps(report,indent=2,ensure_ascii=False)+'\n',encoding='utf-8')
    write_table(out/'files.csv', rows)
    write_table(out/'groups.csv', [
        {'분류명':g['name'],'키':k,'모델 수':g['models'],'파일 수':g['files'],
         **{f'{lod} 삼각형 합계':g['triangles_by_lod'][n] for n,lod in zip(('0','1','2','single'),('LOD0','LOD1','LOD2','단일'))}}
        for k,g in report['by_class'].items()])
    write_table(out/'boulders.csv', [
        {'원맵 ID':item['id'],'번호':i,'x':at[0],'y':at[1],'z':at[2],'회전각':at[3],
         '폭_m':item['size_m'][0],'높이_m':item['size_m'][1],'깊이_m':item['size_m'][2]}
        for item in boulders for i,at in enumerate(item['xyz_yaw'],1)])
    print(json.dumps(report['summary'],ensure_ascii=False))


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('project',type=Path)
    parser.add_argument('output',type=Path)
    parser.add_argument('--godot',default='godot',help='Godot 실행 파일')
    parser.add_argument('--baseline',action='store_true',help='물박달·달뿌리풀·장식석을 제외한 이전 사계절 패치 검수')
    args=parser.parse_args()
    run(args.project.resolve(),args.output.resolve(),args.godot,args.baseline)
