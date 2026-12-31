"""Resolve competing sites without moving gameplay props or replacing any models."""
from groves import *
from collections import defaultdict
def ranking(p,ok):
    d,idx=cKDTree(p).query(p,7)
    a=align(p,idx[:,1:])&ok
    neighbours=((d[:,1:]<=5).sum(1)>=2)&ok
    return a,neighbours
def measures(p,ok):
    pts=p[ok]
    dist,index=cKDTree(pts).query(pts,7)
    alone=dist[:,1]
    return dict(rows=int(align(pts,index[:,1:]).sum()),groups=int((dist[:,2]<=5.).sum()),neighbour_median=round(float(np.median(alone)),3),neighbour_cv=round(float(alone.clip(0,12).std()/alone.clip(0,12).mean()),3),adults=len(pts))
def choose(m,write=False):
    rows,p,ok,key,size,height=load(m)
    valid=set(map(int,Path(f'land/{m}.allow').read_text().split()))
    y={int(v):float(h) for v,h in (l.split() for l in Path(f'candidates/{m}.fit').read_text().splitlines()) if int(v) in valid}
    candidates=defaultdict(list)
    for n,i,score,x,z in np.loadtxt(f'candidates/{m}.rank',ndmin=2):
        if int(n) in y:candidates[int(i)].append((score,np.array([x,z]),y[int(n)],int(n)))
    entries={};new=p.copy()
    # Hard constraints at both the original and selected positions. This permits rolling back
    # a single tree after a fit check, without invalidating the rest of the patch.
    def density(i,t):
        relative=new-t
        d2=np.sum(relative**2,1); d2[i]=1.e9
        local=np.where(d2<11.5**2)[0]
        if not len(local):return 0,0
        near=local[np.argsort(d2[local])[:6]];r=np.sqrt(d2[near])
        bonus=.36*(r<5.4).sum()-.71*max(0,(r<5.4).sum()-3)
        vec=relative[near]/r[:,None]
        ratios=r[:,None]/r[None,:]
        row=((vec@vec.T<-.944)&(ratios>.66)&(ratios<1.50)&(r[:,None]<10)&(r[None,:]<10)).any()
        # Prevent completing the far end of an existing evenly spaced line.
        ends=np.any(((vec@vec.T)>.96)&(ratios>1.72)&(ratios<2.32)&(r[None,:]<6.))
        return 2.45*row+1.40*ends,bonus
    for i in sorted(candidates,key=lambda k:-max(t[0] for t in candidates[k])):
        assert ok[i]
        old_row,old_group=density(i,p[i])
        top=0.;best=None
        for score,t,h,n in candidates[i]:
            gap=new-t
            near=np.where(np.sum(gap**2,1)<6.**2)[0]
            near=near[near!=i]
            if len(near):
                rare=key[near]==key[i]
                limit=np.where(rare,4.35 if m=='d' else 5.4,1.93 if m=='d' else 2.45)
                limit=np.where(size[near,1]<4,1.78,limit)
                if (np.linalg.norm(gap[near],axis=1)<limit).any():continue
            bad,bonus=density(i,t)
            utility=score-.65+1.26*(old_row-bad)+(bonus-old_group)*1.5
            if utility>top:top=utility;best=(t,h,n)
        if best:
            t,h,n=best;new[i]=t
            entries[i]=[float(rows[i]['src_x']),float(rows[i]['src_z']),t[0],h,t[1],n]
    # Remove moves that still leave a conspicuous row and made the old position worse.
    for _ in range(2):
        bad,_=ranking(new,ok)
        for i in np.flatnonzero(bad):
            if i not in entries:continue
            old,_=density(i,p[i])
            if old<1.5:
                entries.pop(i);new[i]=p[i]
    # A rollback can invalidate a previously safe neighbour. Iterate until fixed.
    changed=True
    while changed:
        changed=False
        tree=cKDTree(new)
        for i in list(entries):
            if i not in entries: continue
            for j in tree.query_ball_point(new[i],5.4):
                if i==j:continue
                threshold=(4.35 if m=='d' else 5.4) if key[i]==key[j] else (1.93 if m=='d' else 2.45)
                if min(size[i,1],size[j,1])<4:threshold=1.78
                if np.linalg.norm(new[i]-new[j])<threshold:
                    entries.pop(i);new[i]=p[i];changed=True
                    break
    stages=np.array([not(int(r['young']) or int(r['locked']) or int(r['ledge'])) for r in rows])
    old=measures(p,stages);after=measures(new,stages)
    terrain=np.load(f'land/{m}.npz')
    mask=terrain['safe']|terrain['loose']
    samples=np.argwhere(mask)[:,::-1]+terrain['origin']
    for info,loc in [(old,p),(after,new)]:
        # Count sampled plantable ground outside 6 m of any adult stem.
        adult=cKDTree(loc[stages]);dd=adult.query(samples)[0]
        info['open_6m']=int((dd>6.).sum());info['plantable']=len(dd)
    traveled=np.linalg.norm(new-p,axis=1)
    around={}
    for route in json.loads(Path('route.json').read_text()):
        if route[0][0]!=m:continue
        along=np.linspace(route[1:3],route[3:5],40)
        near=cKDTree(along).query(p)[0]<40
        around[route[0]]=[int(np.sum((traveled>0)&near)),int(near.sum())]
    metric=dict(m=m,before=old,after=after,moved=len(entries),median=round(float(np.median(traveled[traveled>0])),2),near=around)
    print(metric,flush=True)
    if write:
        assert after['rows']<old['rows'] and len(entries)>0
        dest=Path('game/art/shared/groves')
        target=dest/f'{m}.json'
        data=[v[:5] for i,v in sorted(entries.items())]
        Path(f'candidates/{m}.selected').write_text(json.dumps({int(i):v[-1] for i,v in entries.items()}))
        Path(f'candidates/{m}.metrics').write_text(json.dumps(metric,indent=2))
        tmp=target.with_suffix('.tmp')
        tmp.write_text(json.dumps(data,separators=(',',':'))+'\n')
        tmp.replace(target)
    return p,new
if __name__=='__main__':
    for m in sys.argv[1]:choose(m,'--write' in sys.argv)
