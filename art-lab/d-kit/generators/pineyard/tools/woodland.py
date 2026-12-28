"""Small family of sculpted Korean mountain silhouettes, compact Y-up meshes.

Hand-arranged trunk and pine scaffolds support procedural twigs, leaf
fans and branching along selected deciduous trunk profiles. All levels
share their coded hierarchy, crowns and colour key.
Output uses Godot 4.7.2 ArrayMesh via pack.gd. No game code required.
"""
import math
from math import sin,cos,pi,tau
import struct
from random import Random
import numpy as np

def v(x,y,z):
    return np.array([x,y,z],dtype=np.float64)
X,Y,Z=np.eye(3)
def unit(d):
    return d/max(1e-10,math.sqrt(float(d@d)))
def rad(t):
    return X*cos(t)+Z*sin(t)
def arc(x):
    return math.sin(pi*x)
def clamp(x):
    return min(max(float(x),0.),1.)
def cubic(a,b,da,db,t):
    d=np.linalg.norm(a-b)
    return (a*(1.-t)**2*(1.+2.*t)+b*t*t*(3.-2.*t)
            +d*(1.-t)*t*(da*(1.-t)-db*t))

ATLAS={'pine':(0,0,629,600,303),'cherry':(638,0,1253,598,935),
    'maple':(0,610,630,1253,312),'gold':(627,628,1253,1244,939),
    'oak':(0,629,624,1246,303)}
TINT={'pine':.79,'maple':.55,'cherry':.365,'gold':.44,'oak':.26}
class Surface:
    def __init__(self):
        self.pos=[];self.ind=[]
    def add(self,p,n,uv,r,g,b,a=1.):
        self.pos.append([*p,*n,*uv,clamp(r),clamp(g),clamp(b),a])
    def quad(self,i,j,k,l):
        self.ind.extend((i,j,k,i,k,l))

class Tree:
    def __init__(self,name,variant,lod):
        self.kind='maple' if name=='hero' else name
        self.hero=name=='hero'
        self.file='hero' if self.hero else f'{name}_{lod}_{variant}'
        self.types=['pine','maple','cherry','oak','gold','hero']
        self.seed=1007*(self.types.index(name)+1)+variant*1319+9329
        self.variant=variant
        self.lod=lod
        self.wood=Surface()
        self.leaf=Surface()
        self.crowns=[]
        self.arb=Random(self.seed+11911)
        self.wn=Random(self.seed+54321)
    def write(self,location):
        with (location/(self.file+'.bin')).open('wb') as f:
            f.write(struct.pack('<I',2))
            for key,b in [('bark',self.wood),(self.kind,self.leaf)]:
                vertices=np.array(b.pos,dtype='<f4');indices=np.array(b.ind,dtype='<u4')
                assert np.isfinite(vertices).all() and indices.max()<len(vertices)
                assert np.all(np.abs(np.linalg.norm(vertices[:,3:6],axis=1)-1)<1e-4)
                f.write(struct.pack('<III',len(key),len(vertices),len(indices))+key.encode())
                f.write(vertices.tobytes());f.write(indices.tobytes())
        q=np.array(self.wood.pos+self.leaf.pos)[:,:3]
        print(self.file, (len(self.wood.ind)+len(self.leaf.ind))//3,
              'leaves',len(self.leaf.ind)//3,'shoots',len(self.crowns),
              'roots', np.round(q.min(axis=0),2), 'max', np.round(q.max(axis=0),2),flush=True)

    def branch(self,pts,radii,root=False):
        assert len(pts)==len(radii)
        # Shared knot positions and parallel-transported cross-sections
        # prevent loose branch bases even when switching to reduced detail.
        start=max(radii)
        lod=self.lod
        sides=([[13,7,5],[8,5,4],[6,4,3],[3,3,3]][0 if start>.225 else 1 if start>.09 else 2 if start>.035 else 3][lod])
        if root:sides=[6,3,3][lod]
        # At a distance the finest terminal twigs are crossed filaments.
        # Preserve their exact endpoints instead of dropping branches.
        if (lod==2 and start<.105) or (lod==1 and start<.057) or (lod==0 and start<.0115):
            sf=self.wood
            for i in range(len(pts)-1):
                d=unit(pts[i+1]-pts[i])
                a=unit(np.cross(d,X if abs(d[0])<.85 else Z))
                b=np.cross(d,a)
                for pair,(u,n) in enumerate(((a,b),(b,a))):
                    if (start<.025 or lod==2) and pair==1:continue
                    k=len(sf.pos)
                    for j in (0,1):
                        for sign in (-1,1):
                            sf.add(pts[i+j]+sign*u*radii[i+j]*1.17,n,(.5+.22*sign,.28*j),
                                   TINT[self.kind],radii[i+j]*3.3,.52)
                    sf.quad(k,k+1,k+3,k+2)
            return pts
        # Sharpness in direction changes is stronger on old, weathered boughs.
        d=[unit(pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]) for i in range(len(pts))]
        ring=[]
        cumulative=0.
        for i in range(len(pts)-1):
            p,q=pts[i],pts[i+1];r,s=radii[i],radii[i+1]
            dist=float(np.linalg.norm(q-p))
            div=1
            if lod==0 and start>.06:
                div=min(5,max(2,int(dist/.18)+1)) if start>.08 else 2
            elif lod==1 and start>.21 and dist>.61:div=2
            for j in range(div):
                u=j/div
                pos=cubic(p,q,d[i],d[i+1],u)
                # Compression bands at knuckles, gradually thinning taper.
                width=r*(1.-u)+s*u
                width*=1.-(.05 if start>.045 else .02)*arc(u)
                ring.append((pos,width,cumulative+dist*u))
            cumulative+=dist
        ring.append((pts[-1],radii[-1],cumulative))
        sf=self.wood
        tint=TINT[self.kind]
        normal=None
        phase=self.wn.random()*tau
        for i,(pt,r,length) in enumerate(ring):
            tangent=unit(ring[min(len(ring)-1,i+1)][0]-ring[max(i-1,0)][0])
            if normal is None:normal=X if abs(tangent[0])<.85 else Z
            normal=unit(normal-(normal@tangent)*tangent)
            aside=np.cross(tangent,normal)
            for j in range(sides+1):
                u=j/sides; angle=u*tau
                n=normal*cos(angle)+aside*sin(angle)
                ribs=.057*sin(angle*3+phase+length*.87)+.04*sin(angle*5.0+length*2.7+phase*.6)
                hand=1.+ribs*(1.12 if pt[1]<.55 else 1.)
                rad=pt+r*hand*n
                # Tint identifies species, g is thickness, b a longitudinal fluting key.
                sf.add(rad,n,(u,length*.66),tint,r*3.3,.52+ribs*2.3)
                k=len(sf.pos)-1
                if i and j:sf.quad(k-sides-2,k-1,k,k-sides-1)
        if lod==0 and start>.042 and not root:
            k=len(sf.pos)-sides-1
            for i in range(1,sides-1):sf.ind.extend((k,k+i+1,k+i))
        return pts

    def roots(self,foot,r):
        if self.lod==2:return
        rand=Random(self.seed+55).uniform
        for i in range(7):
            a=i*tau/7+rand(-.14,.14)
            width=r*rand(.26,.41)
            span=r*rand(2.4,3.8)
            start=foot*.48+Y*.24
            pts=[start+.25*r*rad(a),
                 rad(a+.1)*r*.9+Y*.16+foot*.29,
                 rad(a-.15)*span*.60+Y*.037,
                 rad(a+.09)*span*.87-Y*.075,
                 rad(a+.17)*span-Y*.25]
            self.branch(pts,[width*1.4,width,width*.6,width*.29,.005],root=True)

    def stob(self,root,az,size):
        if self.lod:return
        u=rad(az)
        side=rad(az+1.57)
        joints=[root,root+size*(u*.47+Y*.11),
                root+size*(u*.66+side*.05-Y*.02),
                root+size*(u+side*.14+Y*.16)]
        self.branch(joints,[.039*size,.027*size,.013*size,.002])
        self.branch([joints[1],joints[1]+size*(side*.18+u*.16+Y*.3),
                     joints[1]+size*(side*.35+u*.37+Y*.22)],[.018*size,.01*size,.002])

    def crown(self,foot,scale,az,tilt=0,light=.5):
        self.crowns.append((foot,scale,az,tilt,light))

    def card(self,base,end,width,roll,normal,key,index,bow=.0,backward=False):
        # The bottom centre lands exactly at the twig. The blue channel weights
        # wind along each spray so its root stays welded to the parent branch.
        x0,y0,x1,y1,root=ATLAS[self.kind]
        axis=unit(end-base)
        side=unit(np.cross(axis,Y if abs(axis[1])<.95 else Z))
        front=np.cross(side,axis)
        across=side*cos(roll)+front*sin(roll)
        front=np.cross(across,axis)
        sf=self.leaf
        layers=(0,.52,1) if abs(bow)>0.001 else (0,1)
        for t in layers:
            center=base+(end-base)*t+front*arc(t)*bow
            for x in (x0,x1):
                s=(x-root)/(x1-x0)*(-1 if backward else 1)
                n=unit(normal+across*.42*s+axis*.22*t)
                uv=(x/1254.,(y1+(y0-y1)*t)/1254.)
                sf.add(center+across*s*width,n,uv,key+.17*t,index,t)
            k=len(sf.pos)
            if t:sf.quad(k-4,k-2,k-1,k-3)

    def needle(self,base,ray,side,width,key,index,n):
        # A bristled accent has its own silhouette in front of the softer
        # painted alpha clusters. Endpoints share their parent's wind weight.
        sf=self.leaf
        mid=base+ray*.44+side*.52*width
        i=len(sf.pos)
        # On the snowy material, shorten the exposed needle from its own
        # root. UV carries a tiny horizontal offset about the atlas swatch.
        for point,light in [(base,key-.15),(mid+side*width,key),
                            (base+ray,key+.16),(mid-side*width,key+.07)]:
            dx,dy,dz=point-base
            uv=(.113+.062*dx,.125+.062*dz)
            sf.add(point,n,uv,light,index,dy*2.48,.30)
        sf.quad(i,i+1,i+2,i+3)

    def fanpad(self,point,az,size,key,index,bias):
        # A low asymmetric wedge supports one cluster of inked needles.
        # The top is self-contained so a snowy limb has a continuous ledge.
        sf=self.leaf
        d=rad(az)
        side=rad(az+pi*.5)
        uv=(.113,.125)
        offset=len(sf.pos)
        rise=.254+bias+.047*sin(az*3.1)
        # Eight facets and a lower broken rim define the long turning stroke.
        # Clear ridges, a long fall and small ledges of differing thickness.
        ring=[(-.025,-.59,.004),(.419,-.271,-.042),(.547,-.086,-.072),
              (.395,.116,-.11),(.397,.477,-.126),(-.077,.493,-.143),
              (-.349,.093,-.055),(-.30,-.254,.008)]
        sf.add(point+size*(d*.086+Y*(rise+.16)),unit(Y+.18*d),uv,key+.17,index,.43,.15)
        for col,(x,z,y) in enumerate(ring):
            edge=d*x+side*z
            n=unit(Y*.347+edge)
            lip=point+size*(edge+Y*(rise+y))
            brow=point+size*(edge*.546+d*.06+Y*(rise+.082+y*.53))
            sf.add(brow,unit(Y+edge*.49),uv,key+.144,index,.34,.15)
            sf.add(lip,n,uv,key-.047,index,.31,.109)
        tip=len(sf.pos)
        sf.add(point-Y*size*.03,unit(Y+d*.75),uv,key-.28,index,0.,.062)
        for col in range(len(ring)):
            a=offset+col*2+1
            b=offset+(col+1)%len(ring)*2+1
            sf.ind.extend((offset,a,b))
            sf.quad(a,a+1,b+1,b)
            sf.ind.extend((tip,b+1,a+1))

    def bloom(self,base,normal,spin,size,key,index):
        # Five cleft petals tilt up towards their extremities. A warm centre
        # and a pale edge stay visible on the underside of the lower limbs.
        sf=self.leaf
        uv=(.698,.139)
        side=unit(np.cross(normal,Y if abs(normal[1])<.957 else X))
        up=np.cross(side,normal)
        hub=len(sf.pos)
        sf.add(base,normal,uv,key-.43,index,0.,.39)
        for t in range(5):
            phi=spin+tau*t/5.
            for j,(offset,radius) in enumerate([(-.613,.29),(-.356,.912),(-.142,1.),(.0,.854),(.216,.987),(.364,.902)]):
                angle=phi+offset
                ray=cos(angle)*side+sin(angle)*up
                radius*=1.+.096*cos(phi+.827)
                pt=base+size*radius*(ray+normal*(.124+.087*cos(angle*2.)))
                n=unit(normal-.32*ray)
                sf.add(pt,n,uv,key+.098+.05*cos(phi),index,.49*radius,.39)
                sf.ind.extend((hub,hub+1+t*6+j,hub+1+(t*6+j+1)%30))

    def palm(self,base,ray,side,size,key,index,n):
        # Nine lobes, one folded blade. The narrow v-shaped gaps and long
        # centre lobe break the silhouettes of the foreground maple tiers.
        sf=self.leaf
        axis=unit(ray)
        uv=(.16,.762)
        k=len(sf.pos)
        sf.add(base,n,uv,key-.21,index,0.,.36)
        for j in range(19):
            u=(j-9)/9
            a=u*2.29
            scale=(1.-.39*abs(u))*(1. if j%2 else .429)
            if j in [0,18]:scale=.33
            p=base+size*scale*(axis*cos(a)+side*sin(a)-n*abs(u)*.19)
            normal=unit(n+side*.74*u)
            sf.add(p,normal,uv,key+.1*sin(a),index,.28*scale,.36)
            if j:sf.ind.extend((k,k+j,k+j+1))

    def build_sprays(self):
        for i,(p,s,a,tilt,key) in enumerate(self.crowns):
            random=Random(self.seed+i*3467+73103)
            if self.kind=='pine':
                self.pinefan(p,s,a,tilt,key,random)
            else:
                self.broadfan(p,s,a,tilt,key,random)

    def pinefan(self,p,s,a,tilt,key,rand):
        lod=self.lod
        f=rand.uniform
        shade=f(.03,.97)
        # A dark under-wing carries a green-edged flange of fresh needles.
        # Near and middle use common axes. Far keeps a three-sided crest.
        if lod==2:
            for i in range(3):
                az=a+(i-1.0)*2.09
                u=rad(az)
                norm=unit(Y+u*.69)
                self.card(p,p+s*(u*1.16+Y*(.52+tilt+(i%2)*.16)),s*1.78,
                          .8 if i%2 else -.6,norm,key+f(-.19,.07),shade)
            return
        axes=[]
        for j in range(5):
            az=a+tau*j/5+f(-.25,.25)
            u=rad(az)
            arch=f(-.1,.13)
            extent=f(.49,.81)
            tip=p+s*(u*extent+Y*(tilt+.18+arch))
            base=p+s*(rad(az+f(-.32,.32))*extent*.53+Y*(tilt*.6+.09+arch))
            axes.append((base,tip,az,arch))
        for j,(base,tip,az,arch) in enumerate(axes):
            u=rad(az); side=rad(az+pi*.5)
            if lod==1:
                self.branch([p,base],[.02,.009])
                for i in range(3):
                    aim=rad(az+(i-1)*.84)
                    norm=unit(Y+aim*.73)
                    reach=tip+s*(aim*.64+Y*(.46+.17*(i==1)))
                    self.card(base,reach,s*.98,(-.69,.06,.64)[i],norm,key+f(-.18,.06),shade)
                continue
            self.branch([p,base,tip],[.018*s,.010*s,.004])
            for k in range(3):
                delta=(k-1)*.99+f(-.22,.23)
                direction=rad(az+delta)
                anchor=base if k==0 else tip
                point=anchor+s*(direction*f(.12,.23)+Y*f(.068,.183))
                self.branch([anchor,point],[.009,.003])
                for t in range(3):
                    angle=az+delta+(t-1)*.79+f(-.48,.48)
                    pitch=(.51,1.04,.21)[t]+f(-.18,.18)
                    aim=rad(angle)
                    normal=unit(Y*.84+aim*.67+u*.49)
                    dist=s*f(.36,.58)
                    target=point+dist*(aim*cos(pitch)+Y*sin(pitch))
                    self.card(point,target,dist*f(1.17,1.46),(-.74,.06,.69)[t]+f(-.41,.4),
                        normal,key+.077*t+.27*arch+f(-.23,-.03),shade,backward=t==2)
                if k==1:
                    self.fanpad(point,az+delta,s*.91,key,shade,.35*arch)
                    # Grouped shapes rather than a halo of uniformly spaced tips.
                    phase=az+delta+f(-.36,.27)
                    pole=rad(phase)
                    sweep=rad(phase+pi*.5)
                    for n in range(8):
                        d=(n-3.5)*.216+f(-.09,.09)
                        ray=s*f(.286,.479)*(pole*(.869+abs(d)*.248)+Y*(.72-.331*abs(d))+sweep*d)
                        cross=unit(sweep+pole*f(-.36,.36))
                        self.needle(point+pole*s*f(.068,.086)+sweep*d*s*.184+Y*s*.155,ray,cross,s*f(.023,.045),
                            key+f(-.02,.37),shade,unit(Y+pole*.66+sweep*d))
    
    def broadfan(self,p,s,a,tilt,key,rand):
        f=rand.uniform
        lod=self.lod
        hue=f(.08,.98)
        bud=Random(87+int(hue*1e7)).uniform
        maple=self.kind=='maple'
        oak=self.kind=='oak'
        cherry=self.kind=='cherry'
        # Overlap crossing clusters and angle out the fringe sprays.
        if lod==2:
            for i in range(2):
                az=a+(i-.5)*2.08
                u=rad(az)
                aim=unit(u+Y*(tilt+.42+f(-.33,.24)))
                light=unit(u*.7+Y)
                self.card(p,p+aim*s*1.3,2.02*s,(1.27,-.8,.26)[i],light,
                          key+f(-.12,.0),hue)
            return
        # A medium size silhouette stays present in the two closer levels.
        shoots=[]
        for j in range(5):
            az=a+(j-2.)*.94+f(-.28,.19)
            slope=tilt+(f(-.69,.28) if maple else f(-.38,.67))
            u=rad(az)
            direction=unit(u+Y*slope)
            extent=f(.40,.74)*s
            tip=p+direction*extent
            knee=p+direction*extent*.51+rad(az+1.57)*f(-.13,.14)+Y*(.129 if maple else .035)
            shoots.append((az,u,direction,tip,knee,slope))
        for j,(az,u,direction,tip,knee,slope) in enumerate(shoots):
            if lod==1:
                self.branch([p,knee],[.019,.008])
                for k in range(2):
                    origin=p if k==0 else knee
                    aim=rad(az+.72*k)
                    end=tip+s*(aim*.62+Y*(tilt*.23+.48-.68*k))
                    self.card(origin,end,s*1.07,f(-1.48,-.52) if not k else f(.3,1.41),unit(Y+aim*.63),
                              key+.13*slope+f(-.26,.08),hue)
                continue
            self.branch([p,knee,tip],[.019,.013,.004])
            for k in range(2):
                anchor=knee if k==0 else tip
                angle=az+(.93 if k==0 else -.72)+f(-.31,.31)
                axis=rad(angle)
                point=anchor+s*(axis*f(.095,.21)+Y*f(-.15,.17))
                self.branch([anchor,point],[.007,.002])
                for i in range(3):
                    phi=angle+(i-1)*1.19+f(-.58,.51)
                    pitch=slope*.32+f(-.647,.617)+(.133 if cherry else -.04)
                    d=unit(rad(phi)+Y*pitch)
                    extent=s*f(.55,.743)
                    target=point+extent*d
                    normal=unit(Y*.85+rad(phi)*.72+u*.46)
                    self.card(point,target,extent*f(1.04,1.41),f(-.36,.39)+(i-1)*.99,
                          normal,key+.16*slope+f(-.23,.10),hue,bow=(.064*extent if k==0 else 0.),
                          backward=(i==1))
                if cherry and k==1 and j==2:
                    # End the outward spray with two actual flowers. The
                    # foliage atlas still accounts for most of the canopy.
                    vec=unit(u+Y*bud(-.46,.32))
                    knot=point+vec*s*.36
                    side=rad(az+pi*.5)
                    self.branch([point,knot],[.005,.002])
                    for turn in (-1,1):
                        end=knot+s*(vec*bud(.19,.30)+side*.111*turn+Y*.055*turn)
                        self.branch([knot,end],[.003,.001])
                        n=unit(vec+side*turn*.271+Y*bud(-.51,.22))
                        self.bloom(end,n,bud(0.,2.),.081*bud(.78,1.22)*(.35+.8*s),key+.11,hue)
                if maple and k==1 and j%2==1:
                    for i in range(2):
                        theta=angle-.63+i*1.26
                        azimuth=rad(theta)
                        side=rad(theta+pi*.5)
                        pitch=f(-1.37,.11)
                        vec=unit(azimuth+Y*pitch)
                        n=unit(Y-pitch*azimuth)
                        width=f(.107,.173)*(.35+.70*s)
                        t=f(-1.15,1.15)
                        tip=point+vec*s*(.42+.136*i)
                        self.branch([point,tip],[.004,.0015])
                        self.palm(tip,vec,side*cos(t)+n*sin(t),width,key+f(.01,.38),
                                  hue,n*cos(t)-side*sin(t))
    def arm(self,anchor,taper,az,pitch,reach,turn=0.,sag=.0,n=4):
        # A packed chain with its own subtle twist. Control points stay
        # shared between parent and offspring at all three LODs.
        rand=self.arb.uniform
        points=[anchor]
        phi=rand(1.42,2.38)
        side=rad(az+pi*.5)
        for i in range(1,n+1):
            t=i/n
            pts=anchor + rad(az+turn*t)*reach*t
            bow=t*pitch+arc(t)*sag
            pts+=Y*(bow+.049*sin(t*pi*phi))
            if i<n:pts+=side*rand(-.064,.083)+Y*rand(-.042,.042)
            points.append(pts)
        rr=[taper*((1.-i/n)**.74*.81+.19) for i in range(n+1)]
        if n<=4 and self.lod==2:
            self.branch([points[0],points[-1]],[rr[0],rr[-1]])
            return points
        return self.branch(points,rr)

    def form(self,anchor,width,*controls):
        pts=[anchor]+[v(*item[:3]) for item in controls]
        return self.branch(pts,[width]+[float(item[3]) for item in controls])

    def makepine(self):
        # Red pine, read as the sweep of connected old wood first; dark
        # horizontal wings and groups of needles occupy the outer third.
        variant=self.variant
        if variant==0:
            # One laid-over leader, a lower bough that hangs then lifts.
            t=self.form(v(.02,-.27,.05),.47,
                (-.05,.11,.08,.391),(-.17,.54,.07,.337),(-.31,1.12,-.02,.315),
                (-.27,1.55,-.11,.292),(-.10,1.92,-.17,.281),(.36,2.49,-.18,.27),
                (.51,2.94,-.09,.254),(.52,3.55,.02,.22),(.64,3.94,.08,.205),
                (1.14,4.46,.21,.17),(1.58,4.75,.41,.154),(1.82,5.08,.54,.139),
                (1.77,5.52,.47,.12),(1.93,6.03,.22,.102),(2.18,6.39,.08,.097),
                (2.31,6.88,-.02,.073),(2.68,7.19,-.12,.061),(2.93,7.29,-.16,.045),
                (3.15,7.51,-.14,.026))
            r=self.form(t[8],.147,(.99,3.62,.02,.127),(1.57,3.59,-.02,.112),
                (1.96,3.38,-.13,.098),(2.42,3.22,-.19,.084),(2.85,3.22,-.35,.067),
                (3.21,3.36,-.52,.053),(3.68,3.39,-.66,.038),(3.98,3.65,-.79,.018))
            l=self.form(t[6],.182,(.28,3.08,.04,.16),(-.05,3.49,.18,.148),
                (-.58,3.74,.19,.124),(-1.06,4.14,.22,.119),(-1.28,4.47,.31,.102),
                (-1.36,5.06,.34,.087),(-1.66,5.48,.57,.062),(-1.68,5.85,.78,.045),
                (-1.95,6.21,.84,.026))
            ll=self.form(l[4],.092,(-1.62,4.21,.05,.077),(-2.01,4.29,-.14,.066),
                (-2.32,4.27,-.23,.054),(-2.71,4.50,-.37,.047),(-3.17,4.71,-.39,.033),(-3.35,4.97,-.43,.018))
            k=self.form(t[14],.09,(1.52,6.31,.09,.08),(1.25,6.56,-.1,.063),
                (.97,6.65,-.42,.056),(.44,6.67,-.62,.04),(.09,6.96,-.73,.021))
            ends=[(t,1.05,.3),(l,1.06,-.12),(r,1.16,-.05),(ll,.93,-.21),(k,1.18,.04)]
            # parent knot, azimuth, reach, rise, mass, final turn, compression
            sprouts=[(l[5],4.40,1.81,.68,.89,-.27,-.21),
                (l[5],1.61,1.97,.41,1.01,.26,-.32),
                (l[7],5.14,1.25,.78,.81,.12,-.24),
                (ll[3],2.42,1.25,.28,.84,.08,-.13),
                (r[5],1.20,1.17,.31,.79,.19,-.15),
                (r[3],4.58,1.47,.59,.91,.39,-.27),
                (t[10],1.62,2.38,.35,.98,.12,-.17),
                (t[10],1.19,1.82,.94,.87,-.04,-.23),
                (t[11],4.58,2.78,.74,1.07,-.24,-.29),
                (t[12],4.92,1.98,.70,.89,.26,-.33),
                (t[12],.21,2.08,.44,1.07,.20,-.26),
                (t[13],-.28,1.49,.54,.98,.21,-.19),
                (t[16],1.71,1.32,.39,1.07,.40,-.14),
                (k[3],4.62,1.36,.41,.96,-.41,-.09),
                (t[17],4.85,1.06,.31,.92,.19,-.12)]
            snaps=[(t[4],.25,.70),(l[3],3.7,.58),(t[9],3.22,.71),(r[4],1.55,.78),(k[2],.03,.54)]
        elif variant==1:
            # Short upright leader and an open double trunk, with a large
            # pocket of daylight between the lower forks.
            t=self.form(v(0,-.31,0),.445,
                (.038,.12,-.02,.372),(.13,.46,.05,.313),(.25,1.06,.14,.278),
                (.31,1.42,.18,.254),(.22,1.91,.12,.246),(-.08,2.48,.01,.231),
                (-.39,3.13,-.04,.213),(-.48,3.74,.08,.181),(-.62,4.18,.19,.169),
                (-1.,4.63,.37,.16),(-1.16,4.96,.52,.139),(-1.11,5.41,.54,.127),
                (-1.28,5.92,.47,.119),(-1.24,6.26,.31,.109),(-1.06,6.59,.05,.092),
                (-.97,7.12,-.11,.078),(-1.08,7.52,-.16,.061),(-.95,7.87,-.25,.042),(-.64,8.12,-.26,.023))
            r=self.form(t[7],.149,(.05,3.67,-.08,.139),(.51,4.04,-.18,.126),
                (1.13,4.29,-.19,.118),(1.55,4.66,-.13,.102),(1.76,5.03,.08,.093),
                (1.70,5.53,.39,.082),(1.85,6.10,.51,.069),(2.31,6.29,.59,.053),(2.65,6.66,.56,.034))
            rr=self.form(r[4],.087,(2.06,4.83,-.25,.073),(2.41,4.91,-.36,.062),
                (2.81,4.89,-.49,.05),(3.21,4.99,-.65,.041),(3.56,5.16,-.84,.022))
            l=self.form(t[8],.13,(-1.14,3.82,-.26,.101),(-1.67,3.64,-.42,.093),
                (-2.09,3.55,-.46,.072),(-2.75,3.52,-.71,.057),(-3.11,3.68,-.86,.046),(-3.62,3.81,-.98,.019))
            ll=self.form(t[14],.092,(-1.81,6.51,.21,.079),(-2.14,6.61,.12,.072),(-2.49,6.52,-.13,.057),
                (-2.85,6.54,-.22,.041),(-3.09,6.68,-.42,.023))
            ends=[(t,1.14,.08),(r,1.13,.0),(rr,1.,-.08),(l,1.04,-.15),(ll,1.09,-.18)]
            sprouts=[(r[2],4.44,2.31,.21,.97,.12,-.31),
                (r[3],5.0,1.68,.37,.89,.21,-.22),
                (r[5],1.71,1.99,.26,.88,.25,-.21),
                (r[7],5.1,1.67,.31,1.15,.22,-.11),
                (rr[3],1.45,1.35,.49,.87,-.14,-.27),
                (t[9],1.49,2.21,.37,1.01,-.17,-.12),
                (t[10],1.73,2.45,.38,.97,.28,-.35),
                (t[11],2.86,1.99,.21,.84,-.16,-.23),
                (t[11],4.32,2.26,.17,1.08,-.21,-.27),
                (l[2],2.11,1.39,.17,.93,.14,-.28),
                (l[4],4.91,1.12,.46,.75,.17,-.13),
                (t[13],5.06,2.48,.47,1.06,.08,-.37),
                (t[15],1.44,1.58,.27,1.26,-.18,-.21),
                (t[16],.21,1.61,.37,1.07,.12,-.18),
                (t[17],3.01,1.43,.15,1.08,.11,-.19),
                (t[17],4.75,1.23,.32,.88,.18,-.09)]
            snaps=[(t[5],3.16,.66),(r[3],.33,.75),(t[9],1.18,.67),(t[14],.04,.69),(ll[2],5.03,.6)]
        else:
            # Windward pine on the near lip: a broad fork reaches out over
            # the open valley on the right, with smaller answering masses
            # lifted on its sheltered side.
            t=self.form(v(0,-.42,0),.508,
                (.06,.11,.02,.413),(.16,.48,.06,.36),(.24,.87,.04,.336),
                (.19,1.20,.07,.312),(-.11,1.63,.09,.301),(-.41,2.08,.17,.27),
                (-.48,2.44,.22,.252),(-.42,2.83,.164,.219),
                (-.08,3.22,.08,.191),(.11,3.64,-.04,.183),(.09,4.07,-.28,.157),
                (-.22,4.57,-.39,.14),(-.28,5.15,-.4,.123),(-.08,5.57,-.3,.102),
                (.33,5.98,-.25,.081),(.46,6.44,-.16,.069),(.68,6.72,.04,.055),
                (1.12,6.79,.04,.047),(1.53,7.01,.13,.025))
            r=self.form(t[7],.175,(-.05,2.78,.43,.143),(.47,3.03,.67,.133),(.86,3.15,.85,.121),
                (1.25,3.15,1.04,.107),(1.81,2.96,1.28,.086),(2.17,2.93,1.5,.075),
                (2.71,2.97,1.87,.056),(3.09,3.11,2.08,.039),(3.4,3.29,2.31,.021))
            rr=self.form(t[11],.13,(.51,4.33,.04,.119),(1.02,4.40,.51,.112),
                (1.46,4.49,.87,.087),(1.92,4.59,1.34,.073),(2.42,4.58,1.41,.054),
                (2.86,4.71,1.43,.039),(3.41,4.87,1.71,.024))
            l=self.form(t[8],.161,(-.94,3.18,.03,.139),(-1.32,3.55,-.34,.115),(-1.76,3.64,-.68,.103),
                (-2.22,3.63,-1.02,.088),(-2.61,3.79,-1.43,.071),(-2.97,3.99,-1.61,.043),(-3.26,4.24,-1.69,.019))
            ll=self.form(l[2],.094,(-1.52,3.96,-.39,.084),(-1.61,4.41,-.28,.068),
                (-1.95,4.86,-.41,.057),(-2.42,5.03,-.52,.045),(-2.75,5.32,-.72,.026))
            k=self.form(t[14],.092,(-.57,5.75,-.54,.076),(-.96,6.02,-.73,.059),(-1.42,6.17,-.81,.03))
            ends=[(t,1.26,.02),(r,1.04,-.17),(rr,1.11,-.08),(l,1.,-.25),(ll,1.14,-.19),(k,1.05,.0)]
            sprouts=[(r[4],1.41,1.29,.311,.83,-.2,-.136),(r[5],-.11,1.227,.254,.89,.13,-.11),
                (r[7],.96,.89,.35,.78,.25,-.13),
                (rr[2],1.71,1.72,.44,.88,-.27,-.19),(rr[4],-.68,1.49,.33,.96,.08,-.38),
                (t[12],5.11,2.28,.29,1.03,.38,-.17),(t[13],3.87,1.86,.54,.97,.14,-.28),
                (t[11],4.79,2.65,.36,1.08,.06,-.25),(l[3],2.32,1.82,.31,.94,-.52,-.19),
                (l[4],4.78,1.22,.43,.78,-.13,-.16),(ll[3],1.99,1.81,.32,.98,.06,-.15),
                (t[14],1.71,1.64,.42,.9,.13,-.16),(t[15],.4,1.95,.24,1.19,.13,-.21),
                (t[16],4.72,1.75,.18,1.07,-.09,-.22),(t[17],2.14,1.49,.22,.99,-.17,-.26)]
            snaps=[(t[6],1.34,.74),(r[3],.21,.78),(t[11],2.56,.74),(ll[2],5.27,.46),(rr[2],.37,.82)]
        self.roots(t[2],.39)
        for p,a,s in snaps:self.stob(p,a,s)
        for knots,s,turn in ends:
            d=knots[-1]-knots[-2]
            self.crown(knots[-1],s,math.atan2(d[2],d[0]),turn,.39+.06*(knots[-1][1]-3.))
        for p,a,reach,pitch,scale,turn,sag in sprouts:
            limb=self.arm(p,.029+.023*reach,a,pitch,reach,turn,sag,3 if reach<1.6 else 4)
            self.crown(limb[-1],scale,a+turn,self.arb.uniform(-.135,.07),.36+.055*(limb[-1][1]-3.))
    def makerim(self):
        # Hero tree at D's autumn rim. X follows the ledge, d points out
        # across the viewpoint. Its lowest side spray reaches toward the
        # camera and the upper crown sweeps lengthwise over the trail.
        yaw=math.radians(171)-1.65
        along=v(cos(yaw),0,-sin(yaw))
        back=v(-sin(yaw),0,-cos(yaw))
        def point(x,y,d):
            return along*x+back*d+Y*y
        def bough(base,r,*knots):
            pts=[base]+[point(*k[:3]) for k in knots]
            return self.branch(pts,[r]+[k[3] for k in knots])
        # Unequal Y forks, gentle counter-lean, closely paired buds on
        # alternating flanks. Resist an all-over, uniform sinusoid.
        t=bough(point(.03,-.33,0),.423,
            (.02,.09,.05,.334),(.08,.38,.09,.306),
            (.28,.82,.16,.265),(.56,1.15,.22,.24),(.73,1.50,.27,.218),
            (.86,1.83,.36,.184),(.87,2.14,.39,.175),
            (.755,2.44,.42,.151),(.67,2.83,.53,.133),(.76,3.26,.61,.112),
            (.98,3.61,.62,.107),(1.16,4.07,.59,.096),
            (1.19,4.40,.51,.078),(1.07,4.73,.41,.069),(.78,5.08,.16,.058),
            (.64,5.48,-.22,.043),(.56,5.93,-.62,.029),(.43,6.21,-.91,.013))
        self.roots(t[2],.372)
        low=bough(t[6],.103,(.61,2.09,.61,.089),(.27,2.25,.78,.073),
            (.02,2.31,1.02,.067),(-.49,2.36,1.39,.052),(-.84,2.46,1.69,.041),
            (-1.25,2.71,1.89,.025),(-1.55,3.08,1.94,.014))
        low2=bough(low[2],.052,(.15,2.59,1.18,.042),(.21,2.83,1.77,.029),(.29,2.94,2.61,.011))
        # One dropped lateral. Little leaf at the crotch; a denser ascending
        # row near its outer bend, then scattered points in the valley light.
        side=bough(t[8],.105,(1.24,2.58,.56,.091),(1.74,2.65,.69,.077),
            (2.18,2.63,.78,.067),(2.53,2.79,.93,.055),(2.81,2.96,1.16,.043),
            (3.12,2.99,1.32,.031),(3.28,3.09,1.48,.018),(3.44,3.24,1.63,.01))
        s1=bough(side[2],.053,(1.99,2.86,.52,.037),(2.21,2.97,.34,.028),(2.52,3.05,.17,.011))
        s2=bough(side[4],.037,(2.59,3.22,1.21,.028),(2.76,3.48,1.63,.018),(3.21,3.63,1.76,.01))
        s3=bough(side[5],.024,(3.08,2.79,1.51,.017),(3.23,2.71,1.84,.012),(3.45,2.78,2.11,.006))
        # Bough rising along the seam nearest the player.
        near=bough(t[9],.10,(.59,3.14,.39,.082),(.38,3.43,-.10,.066),(.01,3.64,-.52,.053),
            (-.41,3.79,-.95,.043),(-.72,4.01,-1.34,.028),(-.77,4.29,-1.64,.017))
        n1=bough(near[2],.045,(-.03,3.72,.1,.036),(-.48,3.89,.16,.024),(-.91,4.06,.02,.014))
        n2=bough(near[3],.038,(.14,3.99,-.92,.025),(.37,4.17,-1.35,.016),(.48,4.26,-1.76,.009))
        # Clef of sky between the high, low and rear crowns.
        rear=bough(t[10],.076,(.47,3.49,1.08,.064),(.32,3.77,1.53,.053),(.21,4.06,2.14,.036),(-.18,4.33,2.62,.016))
        a=bough(t[11],.099,(1.52,3.84,.71,.088),(1.87,4.01,.71,.075),(2.31,4.18,.79,.066),
            (2.65,4.23,.82,.055),(3.07,4.31,.92,.047),(3.46,4.37,1.01,.038),
            (3.76,4.53,1.16,.019),(4.13,4.65,1.21,.007))
        a1=bough(a[2],.056,(2.26,4.38,.29,.043),(2.53,4.57,-.13,.027),(2.83,4.76,-.38,.012))
        a2=bough(a[4],.046,(2.91,4.56,1.37,.038),(3.1,4.77,1.78,.021),(3.38,4.82,2.21,.014))
        a3=bough(a[5],.039,(3.39,4.26,.71,.028),(4.06,4.22,.46,.017),(4.45,4.31,.27,.008))
        a4=bough(a[1],.047,(1.77,4.13,1.26,.037),(1.95,4.39,1.54,.02),(2.07,4.69,1.74,.01))
        a5=bough(a1[1],.031,(2.37,4.54,-.38,.023),(2.36,4.53,-.81,.012),(2.46,4.4,-1.17,.007))
        top=bough(t[13],.063,(.83,4.96,.79,.048),(.38,5.14,1.02,.036),(.06,5.41,1.23,.029),(-.44,5.56,1.57,.013))
        top2=bough(t[15],.046,(1.27,5.43,-.14,.041),(1.69,5.63,-.31,.026),(2.11,5.97,-.73,.012))
        for sprig,heading,size,up in [
            (low,2.46,.74,.12),(low2,1.64,.54,.11),
            (side,.27,.44,.03),(s1,-1.1,.47,-.28),(s2,1.47,.45,.07),(s3,1.29,.35,-.32),
            (near,-1.58,.88,.03),(n1,2.84,.89,.34),(n2,-1.21,.91,-.12),
            (rear,2.51,.88,.13),(a,.23,.52,.16),(a1,-.53,.76,.32),
            (a2,1.21,.74,.21),(a3,-.4,.375,-.16),(a4,1.59,.56,.11),(a5,-1.25,.34,-.03),
            (top,2.71,.89,.32),(top2,-.81,.87,.04),(t,-.36,1.08,.22)]:
            p=sprig[-1]
            az=-yaw-heading
            for j in [-1,0,1]:
                length=size*(.43+.13*(j==0))
                phi=az+j*1.07+self.arb.uniform(-.31,.22)
                pitch=up+(.28 if not j else self.arb.uniform(-.21,.1))
                limb=self.arm(p,.016*size,phi,pitch*size,length,self.arb.uniform(-.31,.31),.06,2)
                self.crown(limb[-1],size*(1. if not j else .766),phi,pitch*.45,
                           .56+.12*up+.047*(p[1]-3.)+.11*(not j))
        for p,a,s in [(a[6],1.18,.34),(side[3],4.6,.24),(t[10],1.77,.39),(near[1],4.78,.41)]:
            self.stob(p,a,s)

    def makebroad(self):
        kind=self.kind;var=self.variant
        maple=(kind=='maple')
        cherry=(kind=='cherry')
        oak=(kind=='oak')
        gold=(kind=='gold')
        # Profiles are a sequence of Y knots. X/Z vary freely at each
        # fork. Laterals have their own reach and height, so branches
        # avoid the repetitive wheel of a single scaffold rotated in Y.
        profiles={
          'cherry':[
            ((.0,.04),(.08,-.09),(.31,-.03),(.4,-.01),(.69,-.02),(.84,.24),(1.07,.41),(.83,.58),(.73,.65),(.67,.89),(.5,1.06),(.19,1.31)),
            ((-.07,.03),(-.22,.06),(-.41,.03),(-.51,-.08),(-.65,-.13),(-.49,-.1),(-.28,-.04),(.04,.04),(.13,.21),(.39,.17),(.63,.08),(.81,-.13)),
            ((.1,-.04),(.23,-.04),(.45,-.11),(.63,-.29),(.77,-.37),(.98,-.53),(1.13,-.49),(1.5,-.35),(1.6,-.19),(1.56,.16),(1.33,.48),(1.22,.77))],
          'oak':[
            ((.09,.07),(.32,.08),(.57,.13),(.67,.2),(.56,.31),(.26,.41),(.07,.49),(-.21,.61),(-.43,.93),(-.55,1.07),(-.74,1.15),(-.98,1.19)),
            ((.07,.06),(.13,.14),(.21,.16),(.38,.07),(.54,.18),(.4,.14),(.29,.13),(.36,.03),(.51,-.11),(.43,-.26),(.27,-.32),(.03,-.43)),
            ((-.09,.06),(-.16,.16),(-.4,.29),(-.41,.24),(-.7,.15),(-.78,.3),(-.67,.24),(-.61,.2),(-.45,-.04),(-.39,-.08),(-.54,-.17),(-.86,-.26))],
          'maple':[
            ((.04,.05),(.26,.13),(.46,.19),(.42,.2),(.29,.17),(.03,.04),(-.31,-.07),(-.45,-.09),(-.34,.03),(-.09,.13),(.12,.07),(.2,-.07)),
            ((-.14,.03),(-.34,.12),(-.54,.29),(-.89,.48),(-1.,.51),(-1.14,.42),(-1.08,.36),(-.76,.32),(-.69,.37),(-.52,.6),(-.64,.82),(-1.02,1.1)),
            ((-.03,-.08),(-.19,-.12),(-.16,-.08),(.05,-.13),(.41,-.09),(.75,.0),(.86,-.16),(1.04,-.2),(1.39,-.14),(1.51,.09),(1.49,.16),(1.46,.36))],
          'gold':[
            ((.09,.01),(.17,.04),(.27,-.13),(.28,-.19),(.44,-.27),(.67,-.29),(.8,-.4),(.77,-.44),(.79,-.37),(.65,-.29),(.51,-.25),(.48,-.11)),
            ((-.1,.01),(-.16,.03),(-.13,.16),(-.07,.21),(-.14,.27),(-.39,.21),(-.55,.18),(-.64,.32),(-.79,.44),(-1.07,.5),(-1.13,.33),(-1.39,.12)),
            ((.04,.02),(.07,.17),(.24,.25),(.48,.25),(.63,.26),(.82,.09),(.86,-.12),(.72,-.34),(.57,-.42),(.28,-.34),(.08,-.24),(-.11,-.19))]
        }
        profile=profiles[kind][var]
        high={'cherry':[6.12,6.37,5.72],'oak':[6.13,7.15,6.74],'maple':[5.87,5.62,5.86],
              'gold':[7.48,6.38,6.56]}[kind][var]
        base={'cherry':.26,'oak':.323,'maple':.245,'gold':.249}[kind]
        trunk=[v(-.016,-.32,.04),v(.01,.08,.016)]+[v(x,high*.08333*(i+1),z) for i,(x,z) in enumerate(profile)]
        radii=[base*r for r in (1.48,1.22,1.,.9,.8,.71,.63,.54,.48,.41,.34,.26,.18,.1)]
        self.branch(trunk,radii)
        self.roots(trunk[2],base*1.17)
        rand=self.arb.uniform
        keys={
            'maple': # variations in inclination keep light through the lower forks
                [(4,.18,2.89,2.71),(5,3.22,3.26,3.21),(7,4.88,2.42,3.47),(8,1.76,2.31,4.35),
                 (9,.39,2.84,4.34),(10,2.89,2.01,5.15),(11,4.49,1.66,5.43)],
            'gold':[(4,.16,2.1,3.37),(5,2.68,2.11,3.81),(6,4.42,1.94,4.16),
                    (7,1.43,1.76,4.85),(9,3.09,1.62,5.14),(10,.17,1.41,5.43),(11,4.59,1.32,6.08)],
            'cherry':[(4,3.53,3.19,3.37),(5,.21,2.71,3.18),(6,1.82,2.86,3.89),
                    (7,5.42,2.41,4.15),(8,3.03,2.52,4.54),(9,.61,2.22,5.16),(10,4.64,1.87,5.51)],
            'oak':[(4,.29,2.94,3.27),(5,3.05,2.79,3.87),(6,1.7,2.43,4.29),
                 (7,5.05,2.93,4.45),(8,.51,2.31,4.83),(10,3.03,1.94,5.63),(11,5.89,1.74,5.79)]
        }
        # The second variant leans away from its longest fork. The third
        # is a compact survivor with a split low limb and taller crown.
        stretch={'cherry':[1.02,.93,1.11],'oak':[1.08,.9,.98],'maple':[1.,1.02,.91],'gold':[.83,1.2,1.02]}[kind][var]
        angle0=[0.,.42,-.57][var]
        def grouping(p,az,scale,up,light=.5):
            n=3
            angle=rand(-.18,.19)
            for j in range(n):
                sign=j-1
                phi=az+angle+sign*rand(.86,1.24)
                rises=up+(.28 if sign==0 else -.1)
                reach=scale*rand(.34,.66)
                span=scale*rand(.82,1.06)
                reach*=.93 if not sign else 1.15
                tip=p+rad(phi)*reach+Y*rises*scale
                mid=p+.47*(tip-p)+Y*(.089 if maple or cherry else -.036)
                if self.lod==2:self.branch([p,tip],[.02,.007])
                else:self.branch([p,mid,tip],[.027*scale,.017,.007])
                self.crown(tip,span,phi,rises*.58,light+(.12 if sign==0 else -.065)+rand(-.04,.08))
        for i,(level,a,extent,height) in enumerate(keys[kind]):
            delta=rand(-.2,.2)
            a+=angle0+delta
            if var==1:a=-a
            if var==2 and i%3==0:extent*=1.17
            r=rand(.84,1.13)*extent*stretch
            h=height*(high/6.56 if gold else high/6.13)+rand(-.26,.26)
            if maple:h+=.12
            if cherry and var==1:
                if i<2:h+=.52
                if i==0:r*=.79
            p=trunk[level]
            thickness=radii[level]*(.62 if i<4 else .66)
            yaw=rand(-.27,.28)
            bend=(.28 if maple else -.18 if oak else -.08)
            rise=h-p[1]
            if i<2:rise=max(rise,.61)
            N=6 if i<3 else 5
            limb=self.arm(p,thickness,a,rise,r,yaw,bend,n=N)
            for k,sign in enumerate([(-1 if i%2 else 1),(1 if i%2 else -1)]):
                base=limb[3+2*k if N==6 else 3+k]
                az=a+yaw+sign*rand(.78,1.38)
                reach=rand(.83,1.56)*stretch
                step=rand(.07,.42)+(0 if maple else .31)+k*.16
                if gold:step+=.42
                height0=step if not maple else step*.7
                twig=self.arm(base,thickness*(.44-.11*k),az,height0,reach,rand(-.28,.28),bend*.58,3)
                # One of the rear forks remains open to the sky.
                if (i+k*2+var)%7==5 and k==1:continue
                size=rand(.69,.85)*(.9 if cherry and var==1 else 1.)
                if k==1 and i>1 and i%2==0:
                    grouping(twig[-1],az,size,.15,.41+.04*i)
                else:
                    self.crown(twig[-1],size*1.21,az,.05 if maple else .37,.39+.03*i)
                    if self.lod==0:self.stob(limb[1],a+1.79,.41)
            scale=rand(.73,.97)*(.87 if cherry and var==1 else 1.)
            grouping(limb[-1],a+yaw,scale,.025 if maple else .29,.483+.024*i)
        top=trunk[-1]
        grouping(top,angle0+1.27,1.03,.22,.73)
        for i in [3,6,9]:self.stob(trunk[i],i*2.613+var*.511,rand(.39,.68))
