"""Measure coverage at equal orthographic scale. Input Godot frames untouched."""
from pathlib import Path
import csv
import hashlib
import json
import sys
import numpy as np
from PIL import Image

dest=Path(sys.argv[1])
patch=Path(sys.argv[2])
data=json.loads((dest/'frames.json').read_text())
N=data['slot_px']
assert len(data['inventory'])==27, len(data['inventory'])
assert not data['errors']
families=('zelkova','hornbeam','willow')
seasons=('spring','summer','autumn','winter')
seen=[(row['family'],row['season']) for row in data['shots']]
assert len(set(seen)) == len(seen), 'Duplicate frames'
observed={season for _,season in seen}
assert observed and observed.issubset(seasons)
assert set(seen)=={(family,season) for family in families for season in observed}
assert {('res://plants/%s_%d_%d.res' % (family,lod,variant))
        for family in families for variant in range(3) for lod in range(3)}==set(data['inventory'])
assert N == 270
for key,entry in data['inventory'].items():
    assert hashlib.sha256((patch/key[6:]).read_bytes()).hexdigest()==entry['sha256']
    assert entry['surfaces']==2
with (dest/'models.csv').open('w',encoding='utf-8-sig',newline='') as f:
    fields=['species','shape','lod','triangles','triangles0','triangles1','vertices','surfaces','aabb','path','sha256']
    writer=csv.DictWriter(f,fields,extrasaction='ignore')
    writer.writeheader()
    for entry in data['inventory'].values():
        writer.writerow(entry)
with (dest/'changes.csv').open('w',encoding='utf-8-sig',newline='') as f:
    writer=csv.writer(f)
    writer.writerow(['species','season','variant','from','to','iou','area_delta_pct','mean_rgb_delta','borders_touched'])
    for row in data['shots']:
        with Image.open(dest/row['image']) as image:
            tiles=np.asarray(image)[:,:,:3]
        assert tiles.shape==(N*3,N*3,3)
        background=tiles[0,0]
        all_metrics=[]
        for variant in range(3):
            values=[]
            for lod in range(3):
                x,y=N*lod,N*variant
                tile=tiles[y:y+N,x:x+N]
                occupied=np.any(tile!=background,axis=2)
                assert occupied.sum()>75,(row,variant,lod)
                borders=occupied[[0,-1]].any() or occupied[:,[0,-1]].any()
                mean=tile[occupied].mean(axis=0)
                assert not borders, (row['image'],variant,lod,'object touches tile boundary')
                values.append((occupied,mean,borders))
            adjacent=[]
            for a,b in [(0,1),(1,2),(0,2)]:
                one,left,c=values[a]
                two,right,d=values[b]
                iou=(one&two).sum()/(one|two).sum()
                change=100.*(two.sum()/one.sum()-1.)
                delta=np.linalg.norm(left-right)
                writer.writerow([row['family'],row['season'],variant,a,b,round(iou,4),round(change,2),round(delta,2),int(c or d)])
                adjacent+=[iou,change,delta]
            all_metrics.append(adjacent)
        print(row['image'],np.round(np.median(np.array(all_metrics),axis=0),3))
