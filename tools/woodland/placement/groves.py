"""Reproducible, offline canopy planning in metres. Only decorative adult trees are mobile."""
from pathlib import Path
import numpy as np
from scipy.spatial import cKDTree
import json,csv,re,sys
DIMS={}
for row in Path('dims.log').read_text().splitlines():
    if '[' in row:
        DIMS[row.split()[0]]=np.array(re.findall(r'\d+\.\d+',row),float).reshape(-1,2).max(0)
def load(m):
    rows=list(csv.DictReader(open(f'fit/{m}.csv')))
    cols=lambda *keys: np.array([[r[k] for k in keys] for r in rows],float)
    original=cols('orig_x','orig_z').astype('f').astype(float)
    eligible=~cols('locked','ledge','young').any(1)&(cols('lods').ravel()==3)
    key=np.array([r['key'].split('_')[0]+r['key'][-1] for r in rows])
    sizes=np.array([DIMS.get(k,(3,10)) for k in key])*cols('width','height')
    eligible&=(sizes[:,0]<6)&(sizes[:,1]>3.6)
    return rows, original, eligible, key, sizes,cols('ground_y').ravel()
def align(p,idx):
    # Three equally spaced stems in a straight line. Count the middle tree.
    q=p[idx]-p[:,None];dist=np.linalg.norm(q,axis=2).clip(.01)
    u=q/dist[:,:,None]
    cos=u@u.transpose(0,2,1)
    w=(dist[:,:,None]/dist[:,None,:])
    return ((cos<-.955)&(w>.69)&(w<1.45)&(dist[:,:,None]<10)&(dist[:,None,:]<10)).any((1,2))
def make(m):
    rows,p,ok,key,size,height=load(m)
    rng=np.random.default_rng(50109+ord(m))
    a=np.load(f'land/{m}.npz')
    mask=a['safe']|a.get('loose',False)
    mask[:2]=False;mask[-2:]=False;mask[:,:2]=False;mask[:,-2:]=False
    ij=np.argwhere(mask)
    q=ij[:,::-1]+a['origin']
    # Preserve the riparian landmarks and hand-locked silhouettes.
    ok&=np.array([not k.startswith('willow') for k in key])
    ok&=np.array([(r['src_x'],r['src_z'])==(r['orig_x'],r['orig_z']) for r in rows])
    # Dominant canopy seeds, irregular elliptical influence. Small trees may not be seeds.
    mature=np.flatnonzero(ok)
    d,idx=cKDTree(p).query(p,7)
    line=align(p,idx[:,1:])
    height_rank=size[:,1]/10.
    spac=rng.uniform(8.5,16.5,len(p))*(.76 if m=='d' else 1.)
    # Prevent each tree on a row becoming its own anchor.
    priority=rng.uniform(0.,.72,len(p))+height_rank-.45*line+.14*(d[:,2]<5.)
    anchors=[];occupied=np.zeros(len(p),bool)
    forest=cKDTree(p)
    for i in np.argsort(-priority):
        if not ok[i] or occupied[i]:continue
        anchors.append(i);occupied[forest.query_ball_point(p[i],spac[i])]=True
    anchors=np.array(anchors)
    seed=cKDTree(p[anchors])
    # Lightly rotated patch axis avoids perfect rings and two parallel belts along roads.
    theta=rng.random(len(anchors))*np.pi
    axes=np.stack([np.cos(theta),np.sin(theta)],axis=1)
    lens=rng.uniform(4.5,8.,len(anchors))*(.85 if m=='d' else 1.)
    def field(t):
        span,near=seed.query(t,3)
        v=t[:,None,:]-p[anchors[near]]
        across=np.sum(axes[near]*v,axis=2)
        return np.max(np.exp(-(span**2+1.50*across**2)/lens[near]**2),axis=1)
    affinity=field(p)
    # Keep a share of isolated, expressive silhouettes and tree groups at current density.
    movable=ok.copy();movable[anchors]=False
    movable&=line|(affinity<rng.uniform(.4,1.05,len(p)))
    movable&=~((d[:,1]>11)&(rng.random(len(p))<.55))
    # No extra density along the centre of any walking trace.
    tracks=json.loads(Path('route.json').read_text())
    trail=cKDTree(np.concatenate([np.linspace(r[1:3],r[3:5],50) for r in tracks if r[0][0]==m]))
    edge=a['edge'][tuple(ij.T)]
    keep=(edge>1.0)&(trail.query(q)[0]>2.5)
    q=q[keep];ij=ij[keep];edge=edge[keep]
    # No lattice roots: perturb first and subsequently query exact Land.bars for each candidate.
    q=(q+rng.uniform(-.42,.42,q.shape)).astype('f').astype(float)
    value=field(q)
    h=a['y'][tuple(ij.T)]
    dist,nb=forest.query(q,9)
    survey=cKDTree(q)
    jobs=[];out=[];rated=[]
    for i in np.flatnonzero(movable):
        near=np.asarray(survey.query_ball_point(p[i],14.5),int)
        if not len(near):continue
        dv=np.linalg.norm(q[near]-p[i],axis=1)
        n=nb[near];r=dist[near].copy();r[n==i]=50
        same=key[n]==key[i]
        # Never put two identical meshes shoulder to shoulder.
        req=np.where(same,4.35 if m=='d' else 5.4,1.93 if m=='d' else 2.45)
        req=np.where(size[n,1]<4,1.78,req)
        valid=(dv>1.7)&(np.abs(h[near]-height[i])<1.35+.65*dv)&(r>=req).all(1)
        if not valid.any():continue
        # Favour a change in depth along the road and mixed, staggered layers.
        nearest=r.min(1)
        groups=(r<6.).sum(1)
        score=3.35*value[near]+.5*np.minimum(2,groups)-.065*dv-.095*np.abs(height[i]-h[near])
        score+=rng.normal(0,.27,len(near))-.5*np.maximum(groups-4,0)
        score-=np.maximum(0,nearest-4.8)*.3
        score-=.14*np.maximum(0,4.-edge[near])
        choices=[]
        for j in np.argsort(-score):
            if not valid[j]:continue
            if (value[near[j]]<affinity[i]+.10 and not line[i] and nearest[j]>3.7):continue
            u=q[near[j]]
            if any(np.linalg.norm(u-v)<1.4 for v in choices):continue
            choices.append(u)
            id=len(jobs)
            jobs.append((id,*p[i],*u));out.append((id,*u,*size[i]))
            rated.append([id,i,float(score[j]-2*affinity[i]+line[i]*1.3),*u])
            if len(choices)==5:break
    print(m,len(p),'anchors',len(anchors),'rows',line.sum(),'tested',len(jobs),'unique',len(set(r[1] for r in rated)),flush=True)
    loc=Path(f'candidates/{m}')
    np.savetxt(str(loc)+'.test',jobs,fmt='%d %.10f %.10f %.10f %.10f')
    np.savetxt(str(loc)+'.rank',rated,fmt='%d %d %.5f %.10f %.10f')
    temp=loc.with_suffix('.tmp')
    np.savetxt(temp,out,fmt='%d %.10f %.10f %.7f %.7f')
    temp.replace(loc.with_suffix('.txt'))
if __name__=='__main__':
    for m in sys.argv[1]:make(m)
