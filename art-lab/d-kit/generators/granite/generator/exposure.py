"""Measure cover after burial with a numeric orthographic depth test. Not a game test."""
import argparse, csv, json
from pathlib import Path
import numpy as np

def measure(r, px, inset, pitch=90., yaw=0.):
    p=np.asarray(r['points'],dtype=float)
    p[:,1]-=inset
    pitch,yaw=np.deg2rad([pitch,yaw])
    sx,sy,cx,cy=np.sin(pitch),np.sin(yaw),np.cos(pitch),np.cos(yaw)
    # Right-handed camera centred above and in front of the origin.
    # Larger depth is closer. At pitch=90 this is an XZ top view.
    right=np.array([cy,0.,-sy])
    cam=np.array([sy*cx,sx,cy*cx])
    up=np.cross(cam,right)
    image=np.stack([p@right,p@up],axis=-1)*px
    image-=np.floor(image.min(axis=0))-.5
    depth=p@cam
    verts=np.asarray(r['faces'],dtype=int).reshape((-1,3))
    shape=tuple(np.ceil(image.max(axis=0)).astype(int)+1)
    framebuffer=np.full(shape,-np.inf,dtype=float)
    owner=np.full(shape,-1,dtype=np.int16)
    areas=[]
    start=0
    for part,(_nv,nf) in enumerate(r['counts']):
        hit=np.zeros(shape,dtype=bool)
        for tri in verts[start:start+nf]:
            q=image[tri]
            (x0,y0),(x1,y1),(x2,y2)=q
            den=(y1-y2)*(x0-x2)+(x2-x1)*(y0-y2)
            if abs(den)<1e-10 or p[tri,1].max()<=0.:continue
            u,v=np.ceil(q.min(axis=0)).astype(int)
            U,V=np.floor(q.max(axis=0)).astype(int)+1
            if u>=U or v>=V:continue
            x,y=np.ogrid[u:U,v:V]
            w0=((y1-y2)*(x-x2)+(x2-x1)*(y-y2))/den
            w1=((y2-y0)*(x-x2)+(x0-x2)*(y-y2))/den
            w2=1.-w0-w1
            a,b,c=p[tri,1]
            inside=(w0>=0)&(w1>=0)&(w2>=0)&((a*w0+b*w1+c*w2)>0.)
            hit[u:U,v:V]|=inside
            a,b,c=depth[tri]
            z=a*w0+b*w1+c*w2
            qbuffer=framebuffer[u:U,v:V]
            visible=inside&(z>qbuffer)
            qbuffer[visible]=z[visible]
            owner[u:U,v:V][visible]=part
        areas.append(int(hit.sum()))
        start+=nf
    return [(area,int((owner==i).sum())) for i,area in enumerate(areas)]

def run():
    arg=argparse.ArgumentParser()
    arg.add_argument("source",type=Path)
    arg.add_argument("report",type=Path)
    arg.add_argument("--grid",type=int,default=448)
    args=arg.parse_args()
    rows=json.loads(args.source.read_text())
    hidden=total=0
    least=1.
    with args.report.open("w",newline="") as file:
        w=csv.writer(file)
        w.writerow("id part inset pixels_per_width isolated_overhead visible_overhead fraction_overhead visible_at_30deg_0yaw visible_at_30deg_180yaw".split())
        for r in rows:
            inset=r['inset']
            top=measure(r,args.grid,inset)
            front=measure(r,args.grid,inset,30.)
            back=measure(r,args.grid,inset,30.,180.)
            minim=1.
            for i,(area,visible) in enumerate(top):
                frac=visible/max(1,area)
                w.writerow([r['id'],i,inset,args.grid,area,visible,round(frac,5),front[i][1],back[i][1]])
                if not visible:hidden+=1
                least=min(least,frac)
                minim=min(minim,frac)
                total+=1
            print(f"{r['id']}  min visible / isolated  {minim:.2%}  top, {sum(b>0 for a,b in front)}/{len(top)} front, {sum(b>0 for a,b in back)}/{len(top)} back")
    print(f"TOTAL {total-hidden}/{total} components visible from above, min coverage {least:.2%}")
    if hidden:raise ValueError("Fully hidden component")

if __name__=="__main__":run()
