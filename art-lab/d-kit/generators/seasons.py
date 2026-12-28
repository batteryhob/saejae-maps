"""Generate two independent hero props. Metres, Y-up, identity placement."""
import sys
from pathlib import Path
from math import sin,cos,pi,tau
from random import Random
import numpy as np
sys.path.insert(0,str(Path(__file__).parent/'tools'))
from build import Mesh,unit,rgb,X,Y,Z

def vec(x,y,z):
    return np.array([x,y,z],float)

def direction(a):
    return X*cos(a)+Z*sin(a)

def mix(a,b,x):
    return a*(1.-x)+b*x

def bamboo():
    m=Mesh(0)
    rng=Random(139)
    r=rng.uniform
    def tube(ps,rs,cs,sides=5):
        m.tube(ps,rs,cs,sides=sides)
    def blade(start,angle,tilt,length,width,shade):
        # Four rib knots with two slightly asymmetric folded faces.
        axis=direction(angle)
        across=direction(angle+pi/2)
        bow=r(.26,.64)
        turn=r(-.39,.38)
        roll=r(-1.07,1.07)
        col=np.array(rgb(shade))
        surf=m.get('leaf')
        first=len(surf.v)
        for t,wide in ((0,.045),(.265,.88),(.53,1.),(.78,.61),(1.,.006)):
            center=start+length*(axis*t+Y*(tilt*t-bow*t*t)+across*turn*t*t)
            tangent=unit(axis+Y*(tilt-2*bow*t)+across*2*turn*t)
            normal=unit(np.cross(across,tangent))
            if normal[1]<0: normal=-normal
            side=unit(np.cross(tangent,normal))
            a=roll+.31*t
            normal,side=normal*cos(a)+side*sin(a),side*cos(a)-normal*sin(a)
            for sign in (-1,0,1):
                p=center+side*(sign*width*wide*.5)-normal*(.117*wide*width*abs(sign))
                tone=col*(1.12 if sign==0 else .87 if sign<0 else 1.01)
                if t==1.:tone=mix(tone,np.array(rgb('#cced56')),.29)
                surf.point(p,unit(normal+side*sign*.35),((sign+1)*.5,t),np.clip(tone,0,1))
            i=len(surf.v)-3
            if i>first:
                surf.quad(i-3,i-2,i+1,i)
                surf.quad(i-2,i-1,i+2,i+1)
    def spray(base,angle,scale):
        # Slender bare lead with alternating long bright leaves.
        out=direction(angle); side=direction(angle+pi/2)
        d=r(.27,.44)*scale
        hue=rng.choice(['#66c347','#78ce24','#3eb357','#279752','#33ac43','#a0d233'])
        arch=r(.07,.18)
        ps=[base+(out*t+side*.17*t*t+Y*(arch*t+sin(t*pi)*.17))*d for t in (0,.26,.56,.8,1.)]
        tube(ps,[.006,.005,.004,.0024,.0008],'#777b32',3)
        for i in range(1,5):
            for sign in (-1,1):
                if i==4 and sign==1:continue
                phi=angle+sign*r(.41,1.30)*(1.12-i*.105)
                blade(ps[i],phi,r(-.29,.29)+.046*i,r(.26,.51)*scale,r(.052,.087)*scale,hue)
        blade(ps[-1],angle+.23,.22,.46*scale,.046*scale,hue)
    def arm(p,angle,scale):
        axis=direction(angle)
        side=direction(angle+pi/2)
        pts=[p,p+scale*(axis*.21+Y*.23),p+scale*(axis*.51+Y*.32+side*.07),
             p+scale*(axis*.75+Y*.39+side*.11)]
        tube(pts,[.014,.009,.006,.0035],'#907642')
        shoot=pts[1]+scale*(axis*.19-side*.265+Y*.37)
        tube([pts[1],mix(pts[1],shoot,.53)+Y*.065,shoot],[.008,.005,.002],'#938047',4)
        spray(shoot,angle-.66,scale*.86)
        spray(pts[2],angle+.82,scale*.82)
        spray(pts[3],angle,scale)
    stems=[(-.08,.12,5.55,.071,-.42,.09),(.24,-.26,5.43,.068,.07,-.12),
           (-.32,.42,5.12,.055,-.33,.18),(.45,.24,4.87,.058,.42,.52),
           (.16,.65,5.55,.064,-.09,.39),(-.21,-.51,4.50,.045,-.20,-.26),
           (.61,-.43,4.42,.047,.52,-.22),(.08,-.14,3.98,.036,-.02,-.64)]
    for index,(x,z,h,rad,dx,dz) in enumerate(stems):
        foot=vec(x,-.155,z)
        drift=vec(dx,0,dz)
        def arc(t):
            return foot+t*(h+.155)*Y+drift*(t*.83+.17*t*t)+X*(.045*sin(t*4.9))
        # Unequal internodes and very short swelling collars.
        n=round(h/r(.386,.502))
        hue=rng.choice(['#499845','#358450','#758f31','#258349','#379d50'])
        knots=[0]+[(j+r(-.1,.1))/n for j in range(1,n)]+[1.]
        ps=[];rs=[];cs=[]
        for i,t in enumerate(knots):
            radius=rad*(1.-.61*t*t-.12*t)
            for offset,ratio,c in ((-.021,1.,hue),(-.008,1.052,'#275e3d'),(.001,1.123,'#c4dd77'),(.018,1.03,'#a1c860'),(.031,1.,hue)):
                ps.append(arc(t+offset/h));rs.append(radius*ratio);cs.append(c)
        # Shared generator's adaptive interpolation would add unnecessary
        # ring vertices on the short internodes. Preserve the exact bands.
        m.lod=1
        tube(ps,rs,cs,9)
        m.lod=0
        for i,t in enumerate(knots):
            if .26<t and i%3==index%3:
                angle=index*.89+i*2.39
                scale=r(.56,.94)*(1.-max(.0,t-.86))
                arm(arc(t),angle,scale)
        spray(arc(1.),r(0,tau),.79)
    arm(vec(-.29,2.52,.17),3.22,1.26)
    arm(vec(-.58,3.53,.52),2.85,.94)
    arm(vec(-.36,1.72,.50),3.52,.77)
    arm(vec(-.36,3.54,.56),3.25,1.30)
    arm(vec(-.33,3.62,.76),3.0,1.14)
    arm(vec(-.37,3.44,.37),2.71,1.31)
    arm(vec(-.31,2.77,.45),3.29,1.08)
    arm(vec(-.21,2.92,-.42),3.50,.99)
    arm(vec(-.23,1.99,.53),3.1,.94)
    m.b['culm']=m.b.pop('bark')
    return m

def berry():
    m=Mesh(0)
    rng=Random(113)
    r=rng.uniform
    def tube(ps,rs,col='#593436',sides=5):m.tube(ps,rs,col,sides=sides)
    def fruit(p,radius):
        # Persimmon-red skin, fluted blossom end, dark calyx remnants.
        surface=m.get('fruit')
        color=rgb(rng.choice(['#fa260d','#f51509','#f12d0c','#e4150c','#ff4511']))
        for k in range(7):
            a=pi*(.018+.964*k/6)
            for i in range(10):
                u=direction(i*tau/10)
                norm=u*sin(a)-Y*cos(a)
                point=p+radius*(u*sin(a)-Y*cos(a)*1.02)
                surface.point(point,norm,(i/10,k/6),color)
            if k:
                for i in range(10):
                    ia=len(surface.v)-20+i
                    ib=len(surface.v)-20+(i+1)%10
                    surface.quad(ia,ib,ib+10,ia+10)
        tube([p-.935*radius*Y,p-1.025*radius*Y],[.21*radius,.102*radius],'#501317',5)
    def bunch(base,angle,n):
        for i in range(n):
            phi=angle+i*2.39996
            offset=direction(phi)*r(.057,.104)
            target=base+offset+Y*(.036 if i%2 else -.034)
            tube([base,base+offset*.49+Y*.039,target],[.0042,.0027,.0017],'#9c4725',3)
            fruit(target,r(.036,.047))
    for j in range(5):
        phi=j*2.39996+.15
        d=direction(phi)
        side=direction(phi+pi/2)
        root=d*r(.027,.088)-Y*.094
        span=r(.29,.50) if j else .083
        h=r(.66,.93) if j else 1.
        pts=[root]
        for k in range(1,8):
            t=k/7
            pts.append(root+h*t*Y+d*(span*t**1.29+sin(t*6)*.031)+side*.039*sin(t*9+j))
        tube(pts,[.018,.016,.014,.012,.010,.008,.006,.003],sides=6)
        for i in (2,4,6):
            sign=1 if (i//2+j)%2 else -1
            base=pts[i]
            out=direction(phi+sign*r(.68,1.29))
            offset=out*r(.16,.29)+Y*r(.11,.26)
            knee=base+offset*.51+side*.027
            tip=base+offset
            tube([base,knee,tip],[.007,.005,.002])
            tube([knee,knee+Y*.092+out*.01,knee+Y*.132+out*.042],[.004,.003,.001])
            if i==4 or (i==6 and j%2):
                bunch(tip,phi,rng.choice([3,4]))
        if j%2==0:bunch(pts[-1],phi,4)
    m.b['twig']=m.b.pop('bark')
    return m
for fn in [bamboo,berry]:
    m=fn()
    m.write(Path('seasonal')/(fn.__name__+'.bin'))
    xyz=np.concatenate([np.array(b.v)[:,:3] for b in m.b.values()])
    print(xyz.min(axis=0),xyz.max(axis=0),xyz[(xyz[:,1]>2.64)&(xyz[:,1]<3.10),0].min(initial=0.))
