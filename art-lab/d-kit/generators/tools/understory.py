"""Korean hillside: open azalea shoots and arching fern rosettes.
All dimensions are art-directed approximations in metres.
"""
from random import Random
from math import cos,sin,pi
import numpy as np

def radial(a):
    return np.array([cos(a),0.,sin(a)])
Y=np.array([0.,1.,0.])

def build(m,seed,lod,kind):
    r=Random(seed+73)
    phase=r.random()*pi
    if kind=='fern':
        for i in range((16,12,7)[lod]):
            a=phase+i*2.39996+r.uniform(-.24,.24)
            u=radial(a)
            d=((5*i)%16)/15.
            base=u*.067-Y*.023
            length=r.uniform(.41,.70)
            roll=r.uniform(-.43,.43)
            tip=base+u*length*(.93-.57*d)+Y*length*(.22+.77*d)
            hue=r.choice(['#b2d8be','#deffbe','#7ebfac','#bbde89'])
            # Negative bend lifts the frond away from its chord.
            m.card('fern',base,tip,length*(.53,.61,.72)[lod],hue,Y+.3*u,-length*.24,roll)
        return
    for i in range((13,11,8)[lod]):
        g=Random(seed*329+i)
        a=phase+i*2.39996+g.uniform(-.26,.26)
        u=radial(a)
        d=((5*i)%13)/12.
        foot=u*.078-Y*.087
        mid=u*g.uniform(.11,.23)+Y*g.uniform(.14,.28)
        top=mid+u*(.24*d+.075)+Y*(g.uniform(.42,.66)-.33*d)
        m.tube([foot,mid,top],[.018,.012,.005],'#624333',sides=4 if lod==0 else 3)
        # New leaves spread across the lower shoots under the pink flowers.
        for j in range((5,3,1)[lod]):
            angle=a+[.12,-.9,.92,1.58,-1.7][j]
            u=radial(angle)
            anchor=mid+(top-mid)*(.16+.075*j)
            span=(.23+j*.011)*(1.0,1.22,1.42)[lod]
            m.card("oak",anchor,anchor+span*(u+Y*(.33+.045*j)),span,
                   "#c7e4c4",u*.46+Y,.023,(-1)**j*.57)
        for j in range((5,3,2)[lod]):
            b=a+[.04,1.52,-1.34,.73,-.72][j]
            t=[1.,.79,.72,.56,.45][j]
            start=mid+(top-mid)*t
            axis=radial(b)
            end=start+axis*g.uniform(.06,.18)+Y*g.uniform(.07,.22)
            if lod==0:
                m.tube([start,end],[.006,.002],'#745742',sides=3)
            else:
                end=start
            for k in range(2 if lod<2 else 1):
                aim=radial(b+k*1.95)
                size=g.uniform(.19,.335)*(1.,1.4,2.1)[lod]
                tint=g.choice(['#fddaca','#ffeae1','#dc8bb7','#fda999','#ffc2c4'])
                tip=end+size*(aim*g.uniform(.46,.93)+Y*g.uniform(.47,1.04))
                m.card('azalea',end,tip,size*1.03,tint,Y*.84+aim*.63,.037,
                       g.uniform(-1.28,1.28))
