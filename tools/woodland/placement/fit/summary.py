"""Audit consistency of ready LOD survey snapshots and the final collision reports."""
from pathlib import Path
import collections,csv,hashlib,json,re,struct,sys
base=Path.cwd()
runtime=base.parent/'runtime'
dest=base.parent/'final'
maps={}
def ids(x,z):
    return struct.pack('<ff',float(x),float(z))
def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
for m in sys.argv[1:] or 'abcdef':
    marked=runtime/(m+'.done')
    complete=dest/(m+'.done')
    assert marked.is_file() and complete.is_file() and complete.stat().st_mtime_ns>marked.stat().st_mtime_ns and int(complete.read_text())==0, m
    report=(dest/(m+'.report')).read_text().splitlines()
    assert len(report)==1 and report[0].startswith('COUNT '),(m,len(report))
    nt,nl,ns,nf=map(int,report[0].split()[1:])
    checksum=digest(runtime/(m+'.bin'))
    assert checksum==(dest/(m+'.sha256')).read_text().strip(),m
    logs=(runtime/(m+'.log')).read_text()
    young=len(json.loads((base.parent/'game/art/shared/edge'/(m+'.json')).read_text())['young'])
    assert young==0,(m,'trees scaled down in edge.young')
    applied=int(re.search(r'RELOCATED (\d+) verified at all three LODs',logs)[1])
    na,nb,miss=map(int,re.search(r'ADULT_CONTACT [a-f] (\d+)/(\d+) remaining=(\d+)',logs).groups())
    src=list(csv.DictReader((base/(m+'.csv')).open()))
    special=sum(bool(int(row["ledge"]) or int(row["locked"])) for row in src)
    assert nl==sum(int(r["lods"]) for r in src) and nl==3*(nt-special)+special,m
    assert na==nb==nt-young-special and miss==0,m
    assert nt==len(src) and sum(int(row['young']) for row in src)==young,m
    table=base.parent/'game/art/shared/groves'/(m+'.json')
    changed=json.loads(table.read_text())
    assert applied==len(changed),m
    sources={ids(row['src_x'],row['src_z']):row for row in src}
    assert len(sources)==nt,m
    used,after=set(),{ids(row['orig_x'],row['orig_z']) for row in src}
    for x,z,dx,dy,dz in changed:
        row=sources[ids(x,z)]
        assert all(row[k]=='0' for k in ['young','locked','ledge']), (m,x,z)
        used.add(ids(x,z))
        after.remove(ids(row['orig_x'],row['orig_z']))
        after.add(ids(dx,dz))
    assert len(used)==applied and len(after)==nt,m
    result=dict(roots=nt,lods=nl,adults=na,young=young,special=special,moved=applied,stones=ns,fixed=nf,tree_issues=0,stone_issues=0)
    print(m,*result.items())
    maps[m]=dict(counts=result,survey_sha256=checksum,groves_sha256=digest(table))
if ''.join(maps)=='abcdef':
    total=dict(sum([collections.Counter(m['counts']) for m in maps.values()],collections.Counter()))
    total.update(tree_issues=0,stone_issues=0)
    report=dict(summary=total,maps=maps)
    print('Total',total)
    (dest/'summary.json').write_text(json.dumps(report,indent=2)+'\n')
