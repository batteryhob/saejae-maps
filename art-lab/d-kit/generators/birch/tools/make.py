"""Dahurian birch. Compact 5–9 m models for narrow stream margins.
Source notes in README.md. Geometry in metres. Shared ladder of tapering
trunk nodes for every LOD; real attached twigs near, coarser fans far away.
"""
from pathlib import Path
from math import sin,cos,pi
from random import Random
import numpy as np
from mesh_builder import Mesh,unit,Y,rgb
import json

def ray(a): return np.array([cos(a),0,sin(a)])
def mix(a,b,x): return (1-x)*a+x*b

def tree(v,lod):
    # Number of leaders, tip height, side lean, basal fork height
    H,S,F=[(5.10,1.08,.56),(6.66,.72,1.70),(7.52,1.45,.31)][v]
    rng=Random([1437,2126,8831][v])
    R=rng.uniform
    leaf=Random([8599,4100,6367][v]).uniform
    m=Mesh(lod)
    def wood(nodes,radii,sides):
        # Encode relative radius in the channel for distinguishing twigs.
        shades=['#%02x%02x%02x'%((max(1,min(255,round(1180*r))),)*3) for r in radii]
        m.tube(nodes,radii,shades,sides)
    phi=R(-.38,.38)
    side=ray(phi+pi/2)
    root=Y*F+ray(phi)*.10
    wood([Y*-.28, Y*.03,root*.57,root],[.32,.277,.222,.207],(11,7,5)[lod])
    if lod<2:
        for i in range(6):
            axis=ray(i*1.047+.12)
            wood([root*.34+axis*.072,Y*.059+axis*.28,Y*-.025+axis*.49,Y*-.13+axis*.76],[.117,.089,.056,.005],5-lod)
    def card(at,az,pitch,size,tint,roll):
        axis=ray(az)
        vec=unit(axis+Y*pitch)
        # Reuse the broadleaf atlas, but hang the alternating sprays on
        # slender stalks. The tint carries cluster phase and light exposure.
        m.card('oak',at,at+vec*size,size*leaf(.97,1.22),color='#%02x%02x%02x'%(int(tint*250),int(leaf(.21,.97)*250),int(leaf(.06,.98)*250)),normal=unit(axis*leaf(.61,.95)+Y*leaf(.54,1.4)),bend=.088*size,roll=roll)
    def spray(pos,az,mult,rise):
        if lod==2:
            for j in [-1,1]:
                card(pos-.25*ray(az),az+j*.58,rise+.02,1.50*mult,.65,j*1.14)
            return
        if lod==1:
            for j in range(6):
                a=az+(j-2.5)*.57
                card(pos,a,rise+leaf(-.68,.64),1.01*mult,leaf(.3,.96),leaf(-1.28,1.28))
            return
        for j in range(4):
            a=az+(j-1.5)*.85+leaf(-.24,.24)
            arm=unit(ray(a)+Y*(rise+leaf(-.6,.6)))*leaf(.42,.82)*mult
            line=[pos+arm*t+Y*(.115*mult*sin(pi*t)) for t in (0.,.22,.47,.74,1.)]
            wood(line,[.014,.011,.008,.005,.002],3)
            for k,origin in enumerate(line[1:]):
                swing=(-1 if (k+j)%2==0 else 1)
                b=a+leaf(.65,1.28)*swing
                pitch=rise+leaf(-.40,.41)
                spur=origin+unit(ray(b)+Y*pitch)*.186*mult
                wood([origin,spur],[.0046,.001],3)
                for off in (-.6,.6):
                    card(spur,b+off,pitch+leaf(-.38,.36),leaf(.36,.60)*mult,.32+.18*k,swing*off+.38)
            card(line[-1],a,leaf(-.37,.7),.55*mult,.93,leaf(-1.25,1.25))
    for j in range([2,2,3][v]):
        a=phi+[0.,3.24,1.62][j]+R(-.12,.12)
        u=ray(a)
        reach=S*([.70,1.12,1.02][j])
        end=u*reach+Y*(H-[.0,.73,1.18][j])
        points=[root]
        for i in range(1,8):
            t=i/7.
            points.append(mix(root,end,t)+sin(t*pi)*(u*.119+side*(.141*cos(6*t)+R(-.051,.051))))
        # Force every branch to originate on an existing node.
        idx=[0,2,4,6,7] if lod==2 else list(range(8))
        r0=[.154,.124,.092][j]
        wood([points[i] for i in idx],[r0*(1.-(i/7.)**1.45*.877) for i in idx],(9,6,4)[lod])
        for k in range(2,8):
            b=a+[.42,-.96,1.38,-1.47,.05,.79][k-2]+R(-.26,.26)
            rise=R(.35,.68)
            length=(1.03+.23*v)*R(.84,1.16)*(1.-.092*(k-2))
            base=points[k]
            vec=ray(b)
            flank=ray(b+pi/2)
            shaft=[base,base+vec*(length*.42)+Y*.17+flank*.13,base+vec*(length*.70)+Y*(rise*.51)+flank*.08,base+vec*length+Y*rise]
            scale=R(.84,1.05)*(.97+v*.046)
            if lod==2 and k%2==1 and k!=7:continue
            if lod==2:
                wood([base,shaft[-1]],[.05,.006],3)
            else:
                wood(shaft,[.048,.035,.023,.009],5 if lod==0 else 3)
                for h in range(2 if lod==0 else 1):
                    spur=shaft[1+h]
                    direction=b+(-1 if h==0 else 1)*1.12
                    tip=spur+ray(direction)*.42+Y*(.39-h*.16)
                    wood([spur,mix(spur,tip,.54)+Y*.047,tip],[.022,.013,.003],3)
                    spray(tip,direction,scale*.77,rise-.35)
            spray(shaft[-1],b,scale,rise-.19)
        spray(end,a,.94,.88)
    return m

if __name__=='__main__':
    out=Path(__file__).resolve().parents[1]/'bake'/'mesh'
    out.mkdir(exist_ok=True,parents=True)
    (out/'.gdignore').touch()
    stats=[]
    for lod in range(3):
        for v in range(3):
            m=tree(v,lod)
            name='birch_%d_%d'%(lod,v)
            m.write(out/(name+'.bin'))
            xyz=np.concatenate([np.array(b.v)[:,:3] for b in m.b.values()])
            assert 4.5<=xyz[:,1].max()<=9.4
            stats.append(dict(name=name,vertices=len(xyz),triangles=sum(len(b.t)//3 for b in m.b.values()),min=np.round(xyz.min(axis=0),3).tolist(),max=np.round(xyz.max(axis=0),3).tolist()))
    (out.parents[1]/'inventory.json').write_text(json.dumps(stats,indent=2))
