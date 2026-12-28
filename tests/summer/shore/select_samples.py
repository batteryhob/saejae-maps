import json,sys,math
from pathlib import Path
from itertools import groupby
root=Path(sys.argv[1])
summary=json.loads((root/'summary.json').read_text())
for field in 'ghi':
    meta=json.loads((root/(field+'.json')).read_text())
    rows=[json.loads(line)for line in (root/(field+'-edge.jsonl')).read_text().splitlines()]
    def firm(p):
        return p['in'].get('wet') and p['in']['reach']==p['reach'] and p['in'].get('kind')!='fall' and p['near'].get('kind')!='fall' and len(p['outer'])>=3 and p['outer'][2]['min']>0 and not p['outer'][2]['water'].get('wet')
    spans=[]
    for _,g in groupby(enumerate(p for p in rows if firm(p)),lambda h:(h[1]['reach'],h[1]['bank'],h[1]['i']-h[0])):
        seg=[p for _,p in g]
        pick=max(seg,key=lambda p:p['outer'][2]['min'])
        arc=sum(p['m']for p in seg)
        s={k:pick[k] for k in ('reach','bank','i','run','n','x','z','up','nx','nz','gap5')}
        s.update(arc=arc,span=[seg[0]['run'],seg[-1]['run']],samples=len(seg),initial_kind=pick["in"]["kind"])
        spans.append(s)
    picks=[]
    for name in meta['reaches']:
        found=[s for s in spans if s['reach']==name]
        for s in found:
            if s['arc']>=1.5 or s['arc']==max(u['arc'] for u in found):picks.append(s)
    print(field,len(picks))
    (root/(field+'-cells.json')).write_text(json.dumps(picks,indent=2))
