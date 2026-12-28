"""Dense valley pass. Trade a stem in the middle of an avenue for a mixed satellite.
A second search considers ground that became free after the first assignment.
"""
from select_groves import *
m=sys.argv[1]
rows,p,ok,key,size,height=load(m)
tree=cKDTree(p)
idx={(float(r['src_x']),float(r['src_z'])):i for i,r in enumerate(rows)}
done=json.loads(Path('crowded/first.json').read_text())
nx=p.copy(); todo=ok.copy()
for x,z,u,y,v in done:
    i=idx[x,z];nx[i]=[u,v];todo[i]=False
keep=np.array([not(int(r['young']) or int(r['locked']) or int(r['ledge'])) for r in rows])
todo&=np.array([not k.startswith('willow') for k in key])
todo&=np.array([(r['src_x'],r['src_z'])==(r['orig_x'],r['orig_z']) for r in rows])
ns=cKDTree(nx)
d,n=ns.query(nx,7)
line=align(nx,n[:,1:])
todo&=line|(d[:,3]<4.6)
rng=np.random.default_rng(411)
a=np.load(f'land/{m}.npz');mask=a['safe']|a['loose']
u=np.argwhere(mask)
q=u[:,::-1]+a['origin']
slope=a['slope'][tuple(u.T)]
edge=a['edge'][tuple(u.T)]
soil=a['y'][tuple(u.T)]
track=cKDTree(np.concatenate([np.linspace(r[1:3],r[3:5],50) for r in json.load(open('route.json')) if r[0][0]==m]))
if '--select' not in sys.argv:
    # D is a narrow winding valley. Use multiple samples on the safe strips.
    q=np.tile(q,(5,1))
    q=(q+rng.uniform(-.51,.51,q.shape)).astype('f').astype(float)
    soil=np.tile(soil,5);edge=np.tile(edge,5)
    dd,ix=ns.query(q,9)
    active=(dd[:,0]>=1.91)&(dd[:,0]<6)&(edge>1.3)&(track.query(q)[0]>2.5)
    q=q[active];soil=soil[active];dd=dd[active];ix=ix[active];edge=edge[active]
    dense=(dd<5).sum(1)
    # Pull candidates inland, towards differently sized neighbours.
    base=.36*np.minimum(3,dense)-.85*np.maximum(0,dense-4)+.14*np.minimum(edge,6)-.27*np.abs(dd[:,0]-2.65)
    atlas=cKDTree(q)
    ranks=[];fits=[];land=[]
    for i in np.flatnonzero(todo):
        sites=np.array(atlas.query_ball_point(p[i],37),int)
        if not len(sites):continue
        dr=np.linalg.norm(q[sites]-p[i],axis=1)
        support=np.abs(soil[sites]-height[i])
        match=key[ix[sites]]==key[i]
        req=np.where(match,4.2,1.92)
        valid=(dr>2.65)&(support<2+.51*dr)&(dd[sites]>=req).all(1)&(dd[sites,1]<8.)
        if not valid.any():continue
        pref=base[sites]-.028*dr-.07*support+rng.normal(0,.35,len(sites))
        chosen=[]
        for j in np.argsort(-pref):
            if not valid[j]:continue
            u=q[sites[j]]
            if any(np.linalg.norm(u-v)<1.9 for v in chosen):continue
            chosen.append(u)
            id=len(ranks)
            fits.append([id,*p[i],*u]);land.append([id,*u,*size[i]])
            ranks.append([id,i,pref[j],*u])
            if len(chosen)>=7:break
    print(m,len(ranks),'for',len(set(r[1] for r in ranks)),flush=True)
    for name,data in [('rank',ranks),('test',fits),('txt',land)]:np.savetxt(f'crowded/{m}.'+name,data,fmt='%d %.10f %.10f %.10f %.10f')
else:
    permits=set(map(int,Path(f'crowded/{m}.allow').read_text().split()))
    fits={int(v):float(h) for v,h in (l.split() for l in Path(f'crowded/{m}.fit').read_text().splitlines()) if int(v) in permits}
    selections=defaultdict(list)
    for n,i,score,x,z in np.loadtxt(f'crowded/{m}.rank',ndmin=2):
        if int(n) in fits:selections[int(i)].append((score,np.array([x,z]),fits[int(n)],int(n)))
    def quality(i,point):
        diff=nx-point;dist2=np.sum(diff*diff,axis=1);dist2[i]=1.e9
        ids=np.argpartition(dist2,6)[:6]
        d=np.sqrt(dist2[ids]).clip(.0001);dvec=diff[ids]/d[:,None];pairs=dvec@dvec.T
        f=d[:,None]/d[None,:]
        row=((pairs<-.955)&(f>.69)&(f<1.45)&(d[:,None]<10)&(d[None,:]<10)).sum()/2
        ends=((pairs>.969)&(f>1.72)&(f<2.32)&(d[None,:]<5.5)).sum()
        return row+ends*.65, (d<5.).sum(),ids,d
    extra=[];kept={}
    # Highest-impact stems first. Leave solitary trees and retain intermittent shade.
    for i in sorted(selections,key=lambda k: -quality(k,nx[k])[0]+.1*rng.random()):
        before,amount,neighbours,old_d=quality(i,nx[i])
        if before<.6:continue
        best=None;top=.55
        for sc,t,h,uid in selections[i]:
            rep,density,ind,r=quality(i,t)
            if density<2 or density>=6 or rep>=before or r.min()<1.93:continue
            if (r[key[ind]==key[i]]<4.35).any():continue
            # Avoid generating a new collinear triad at a neighbouring stem.
            score=before-rep+sc*.3-.16*max(0,density-3)
            if score>top:top=score;best=(t,h,uid)
        if best:
            t,h,uid=best
            nx[i]=t
            extra.append([float(rows[i]['src_x']),float(rows[i]['src_z']),t[0],h,t[1]])
            kept[i]=uid
    measures2=measures(nx,keep)
    pts=cKDTree(nx[keep])
    measures2.update(open_6m=int(np.sum(pts.query(q)[0]>6)),plantable=len(q))
    summary=json.loads(Path('crowded/first.metrics').read_text())
    summary.update(after=measures2,moved=len(done)+len(extra))
    travel=np.linalg.norm(nx-p,axis=1);summary['median']=round(float(np.median(travel[travel>0])),2)
    for route in json.load(open('route.json')):
        if route[0][0]==m:
            near=cKDTree(np.linspace(route[1:3],route[3:5],40)).query(p)[0]<40
            summary['near'][route[0]]=[int(np.sum((travel>0)&near)),int(near.sum())]
    print(summary)
    Path('crowded/selected').write_text(json.dumps(kept))
    Path('crowded/second.metrics').write_text(json.dumps(summary,indent=2))
    Path('crowded/second.json').write_text(json.dumps(done+extra,separators=(',',':'))+'\n')
