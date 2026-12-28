"""Cross-check D's seasonal placement tables, without a renderer or SciPy.

The denominator is the tile ledger only. One row per season and inclusive
horizontal radius. Same model means same seasonal family and variant across
all LODs, regardless of scale or yaw. Profiles refer to the extra crown
silhouette slot in the native lookup. A profile alone is not a mesh ID.
"""
import argparse
import csv
import json
import math
import os
from pathlib import Path
import shutil
import struct
import subprocess
from tempfile import TemporaryDirectory

HERE = Path(__file__).resolve().parent
KIT = HERE.parents[1]
SEASONS = ('spring','summer','autumn','winter')
CATALOG = {'pine','deciduous','oak','birch','willow','hornbeam','zelkova'}
SITE = KIT/'patch/art/d/site'

def observe(project, scratch):
    child = scratch/'copy'
    source = KIT/'patch/art/d'
    for name in ('field.gd','site/ledger.json','site/silhouettes.json'):
        if (project/'art/d'/name).read_bytes() != (source/name).read_bytes():
            raise ValueError(f'The imported copy differs from the kit in {name}')
    shutil.copytree(project,child)
    table = scratch/'tables.csv'
    env = dict(os.environ, D_ECO='on', TREE_AUDIT_OUTPUT=str(table))
    env.update(dict.fromkeys(('HOME','TMPDIR','XDG_DATA_HOME','XDG_CACHE_HOME','XDG_CONFIG_HOME'),str(scratch)))
    proc = subprocess.run(['godot','--headless','--disable-render-loop','--path',str(child),
                           '--script',str(HERE/'observe.gd')],env=env,check=True,
                          stderr=subprocess.PIPE,text=True)
    if proc.returncode or 'ERROR:' in proc.stderr:
        raise RuntimeError(f'Native test exited {proc.returncode}: {proc.stderr}')
    return table

def effective(row, season):
    """The original form is part of the ecology seed. Resolve it before overrides."""
    family,x,z,_,_,variant = row
    if family not in ('deciduous','oak'):
        return family
    patch = math.sin(.127*x+.067*z)+math.cos(.083*z-.038*x)
    if family=='deciduous':
        return {'spring':'cherry','summer':'oak','autumn':('maple' if patch<.48 else 'gold'),
                'winter':'birch'}[season]
    if season=='winter': return 'pine'
    if season=='spring' and patch>.78: return 'cherry'
    if season=='autumn' and not (abs(x-37)<4.5 and -341<z<-337):
        if patch>.37 or variant==1: return 'gold' if patch>.94 else 'maple'
    return 'oak'

def roots():
    data = KIT/'design/field'
    info = json.loads((data/'routes.json').read_text())
    ox,oz = info['origin']
    width,depth = info['size']
    flat = struct.unpack('<'+str(width*depth)+'f',(data/'terrain.bin').read_bytes())
    def height(x,z):
        gx,gz = (x-ox)/info['cell'],(z-oz)/info['cell']
        i,j = math.floor(gx),math.floor(gz)
        if not (0<=i<width-1 and 0<=j<depth-1):
            raise ValueError(f'Tree base outside surveyed height grid {(x,z)}')
        a,b = flat[j*width+i:j*width+i+2]
        c,d = flat[(j+1)*width+i:(j+1)*width+i+2]
        u,v = gx-i,gz-j
        if abs(a-d)<=abs(b-c):
            return a+(b-a)*u+(d-b)*v if u>=v else a+(d-c)*u+(c-a)*v
        return a+(b-a)*u+(c-a)*v if u+v<=1 else d+(c-d)*(1-u)+(b-d)*(1-v)
    def base(x,z):
        h = height(x,z)
        return h-.078-min(.55,.54*(abs(h-height(x+.29,z))+abs(h-height(x,z+.29))))
    return base

def read_expected():
    ledger = json.loads((SITE/'ledger.json').read_text())
    trees, layout = {}, {}
    for tile, batch in ledger.items():
        for row in batch:
            if row[0] not in CATALOG: continue
            x,z = key = tuple(row[1:3])
            if key in trees or tile!=f'{math.floor(x/10)},{math.floor(z/10)}':
                raise ValueError(f'Bad tile key or repeated root {key}')
            trees[key] = row
    for x,z,form,yaw,profile in json.loads((SITE/'silhouettes.json').read_text()):
        key = x,z
        if key in layout or key not in trees or form not in range(3) or profile not in range(3) or not math.isfinite(yaw):
            raise ValueError(f'Invalid assignment {key}')
        layout[key] = form,yaw,profile
    return trees,layout

def crosscheck(table, trees, layout):
    height = roots()
    bases = {p:height(*p) for p in trees}
    observed = {season:{} for season in SEASONS}
    checked = set()
    with table.open(newline='') as f:
        for record in csv.DictReader(f):
            season = record['season']
            stage = int(record['stage'])
            key = float(record['x']),float(record['z'])
            identity = season,stage,key
            if identity in checked or stage not in range(4):
                raise ValueError(f'Duplicate or unexpected placement {identity}')
            row = trees[key]
            form,yaw,profile = layout.get(key,(row[5],row[4],0))
            expected = effective(row,season),min(2,stage),form
            model,lod,v = record['model'].split('_')
            if (model,int(lod),int(v))!=expected:
                raise ValueError(f'{identity} model {record["model"]}, expected {expected}')
            if int(record['profile'])!=profile:
                raise ValueError(f'{identity} profile differs from silhouettes.json')
            dy = float(record['y'])-bases[key]
            ds = float(record['scale'])-row[3]
            dt = math.remainder(float(record['yaw'])-yaw,math.tau)
            if not (abs(dy)<.001 and abs(ds)<1e-5 and abs(dt)<1e-5):
                raise ValueError(f'{identity} root/scale/yaw errors {(dy,ds,dt)}')
            pose = model,int(v),profile,record['y'],record['scale'],record['yaw']
            if observed[season].setdefault(key,pose)!=pose:
                raise ValueError(f'{identity} pose changes with LOD or distant ownership')
            checked.add(identity)
    if not trees or len(checked)!=len(SEASONS)*4*len(trees):
        raise ValueError(f'Incomplete native tables: {len(checked)} placements')
    print(f'{len(checked):,} placement checks passed across three LODs and distant ownership')
    return observed

def neighbors(trees):
    # Undirected, 2D horizontal distances, inclusively at 6 and 8 metres.
    buckets = {}
    for p in sorted(trees):
        i,j = math.floor(p[0]/8), math.floor(p[1]/8)
        for u in range(i-1,i+2):
            for v in range(j-1,j+2):
                for q in buckets.get((u,v),()):
                    d2 = (p[0]-q[0])**2 + (p[1]-q[1])**2
                    if d2<=64: yield p,q,d2
        buckets.setdefault((i,j),[]).append(p)

def summarize(trees,observed):
    pairs = list(neighbors(trees))
    output = [['season','trees','poses_checked','radius_m','all_pairs','same_species',
               'same_model_before','same_model_after','same_model_and_profile_after',
               'same_species_and_profile_after','any_same_profile_after']]
    for season in SEASONS:
        view = observed[season]
        for radius in (6,8):
            counts = [0]*7
            for p,q,d2 in pairs:
                if d2>radius**2: continue
                a,b = view[p],view[q]
                species = a[0]==b[0]
                before = species and trees[p][5]==trees[q][5]
                model = species and a[1]==b[1]
                profile = a[2]==b[2]
                for i,yes in enumerate((True,species,before,model,model and profile,
                                        species and profile,profile)):
                    counts[i] += int(yes)
            output.append([season,len(trees),4*len(trees),radius,*counts])
    return output

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('project',type=Path,help='Imported copy of D with the current art patch')
    parser.add_argument('output',type=Path,nargs='?',default=HERE/'counts.csv')
    args = parser.parse_args()
    project = args.project.resolve(strict=True)
    if args.output.resolve().is_relative_to(project):
        parser.error('Keep the output outside the project.')
    trees,layout = read_expected()
    with TemporaryDirectory(prefix='d-neighbors-') as temp:
        result = summarize(trees,crosscheck(observe(project,Path(temp)),trees,layout))
    with args.output.open('w',newline='') as f:
        csv.writer(f).writerows(result)
    for row in result: print(*row)

if __name__=='__main__': main()
