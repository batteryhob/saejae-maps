"""Read-only cross-check of recorded models and paired traversal frames."""
import csv
import json
from pathlib import Path
import sys
from PIL import Image

root=Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).parent

def inspect(key):
    src=root/key
    shots=json.loads((src/'frames'/'frames.json').read_text())
    assert len(shots['shots'])==4 and len(shots['inventory'])==18
    cases=list(csv.DictReader((src/'pairs.csv').open(encoding='utf-8-sig')))
    assert len(cases)==36
    log=(root/('map-'+key)/'test.log').read_text()
    assert 'ERROR:' not in log and 'CYCLE grove [1, 0, 1]' in log
    rows=[line for line in log.splitlines() if line.startswith(('SWITCH ','DRAW '))]
    shots=[json.loads(line[5:]) for line in rows if line.startswith('DRAW ')]
    assert [(s[1],s[2]) for s in shots]==[(14,1),(15,0),(92,0),(93,1)]
    for name,tick,lod,player,camera,rot,grounded in shots:
        assert grounded and name=='grove'
        with Image.open(root/('map-'+key)/f'{name}-{tick:03d}.png') as capture:
            assert capture.size==(640,360)
            capture.verify()
    return rows, json.loads((src/'frames'/'frames.json').read_text())['inventory']

a,old=inspect('before')
b,new=inspect('after')
assert a==b, 'camera, motion or tile LOD changed'
for mesh,x in old.items():
    y=new[mesh]
    assert x['source_sha256']==y['source_sha256']
    assert x['triangles0']==y['triangles0']
    if '/birch/' in mesh:
        assert x['surfaces']==2 and y['surfaces']==1
        assert x['triangles']-x['triangles1']==y['triangles']
    else:
        assert x['surfaces']==y['surfaces'] and x['triangles']==y['triangles']
print('Checked 18 source meshes, 4 paired draws, identical transition traces.')
