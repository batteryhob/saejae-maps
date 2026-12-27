"""Audit captured PNGs and shot metadata in a right/ folder, no scene edits."""
from pathlib import Path
import json,csv,hashlib,sys
import numpy as np
from PIL import Image
here=Path(__file__).parent
src=Path(sys.argv[1])
out=Path(sys.argv[2]);out.mkdir(parents=True,exist_ok=True)
views=json.loads((here/'scenes.json').read_text())
names=[r[0] for r in views]
ref=json.loads((here/'movement/expected_views.json').read_text())['views']
keys=[row[1] for row in list(csv.reader(open(here.parent/'audit/groups.csv',encoding='utf-8-sig')))[1:]]
def items(txt,name):
 return [json.loads(l[len(name)+1:]) for l in txt.splitlines() if l.startswith(name+' ')]
def save(name,labels,records):
 with (out/(name+'.csv')).open('w',encoding='utf-8-sig',newline='') as h:
  w=csv.writer(h);w.writerow(labels);w.writerows(records)
base=(src/'raw.log').read_text()
raw=items(base,'VIEW')
assert raw[:len(ref)]==ref and len(raw)==len(views)
proof=[];labels={};counts=[];metrics=[]
for s in ('raw','spring','summer','autumn','winter'):
 txt=(src/(s+'.log')).read_text()
 assert 'ERROR:' not in txt
 rows=items(txt,'VIEW')
 assert [row['row'] for row in rows]==views,(s,'poses')
 for a,b in zip(rows,raw):assert a==b,(s,a,b)
 if s!='raw':
  assert 'D STYLE light / '+s in txt and 'D ART / original traveller' in txt
  census=items(txt,'CENSUS')
  assert [r['id'] for r in census]==names
  labels[s]={}
  for obs in census:
   ct=obs['near'];assert not set(ct)-set(keys)
   labels[s][obs['id']]=ct
   counts.append([s,obs['id']]+[ct.get(k,0) for k in keys])
 for row in rows:
  name=row['row'][0]
  assert row['state']=='ground' and row['floor']
  fn=src/s/(name+'.png')
  digest=hashlib.sha256(fn.read_bytes()).hexdigest()
  proof.append([s,name,digest,row['player'],row['cam'],row['rot'],row['floor'],row['state']])
  with Image.open(fn) as img:
   assert img.size==(1280,720)
   pixels=np.asarray(img.convert("RGB"),np.float32)
   assert pixels.std()>10
   # Only lower lateral swatches: exclude the map and avatar. A composition
   # statistic for this shot, not a claim about a material or a panel of viewers.
   swatch=np.concatenate([pixels[432:670,48:448],pixels[432:670,832:1232]],axis=1)
   brightest=swatch.max(axis=-1);darkest=swatch.min(axis=-1)
   sat=100*(brightest-darkest)/np.maximum(brightest,1)
   vals=swatch@np.array([.213,.715,.072])
   metrics.append([s,name,round(float(np.median(sat)),3),round(float((darkest>=250).mean())*100,3),round(float(np.percentile(vals,95)-np.percentile(vals,5)),3)])
 print(s,'ground+pose+hud+pixels',len(rows))
save('poses',['season','id','PNG_SHA256','position','camera','rotation','grounded','state'],proof)
save('color',['season','id','median_saturation_pct','white_250_pct','luma95_minus_luma05'],metrics)
save('near',['season','id']+keys,counts)
(out/'labels.json').write_text(json.dumps(labels,ensure_ascii=False,separators=(',',':')))
