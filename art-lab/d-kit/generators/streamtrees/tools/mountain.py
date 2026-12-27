"""Three Y-up woodland families. Metres, external two-surface Godot meshes.

The large scaffold in each variant is invariant across all three levels.
Lightness on the leaf surface uses the crown's height and radial exposure.
"""
import argparse
from math import cos, sin, tau, pi
from pathlib import Path
from random import Random
import struct
import numpy as np


def v(x, y, z):
    return np.array((x, y, z), dtype=np.float64)


X, Y, Z = np.eye(3)


def unit(p):
    return p/max(float(p@p)**.5, 1.e-9)


def radial(a):
    return X*cos(a) + Z*sin(a)


def mix(a, b, t):
    return a + (b-a)*t


def cubic(a, b, c, d, t):
    return a*(1-t)**3 + 3*b*t*(1-t)**2 + 3*c*t*t*(1-t) + d*t**3


class Surface:
    def __init__(self):
        self.vertices = []
        self.indices = []

    def add(self, p, n, u, v, r, g, b, a=1.):
        self.vertices.append((*p, *n, u, v, r, g, b, a))

    def quad(self, a, b, c, d):
        self.indices.extend((a, b, c, a, c, d))

    def export(self, f, material):
        pts = np.array(self.vertices, dtype="<f4")
        pts[:, 8:] = np.clip(pts[:, 8:], 0., 1.)
        triangles = np.array(self.indices, dtype="<u4")
        assert np.isfinite(pts).all() and triangles.max() < len(pts)
        assert np.max(abs(np.linalg.norm(pts[:, 3:6],axis=1)-1)) < .0001
        f.write(struct.pack("<III", len(material), len(pts), len(triangles)))
        f.write(material.encode())
        f.write(pts.tobytes())
        f.write(triangles.tobytes())


KINDS = ("zelkova", "hornbeam", "willow")


class Tree:
    def __init__(self, kind, variant, lod):
        self.kind, self.variant, self.lod = kind, variant, lod
        self.code = KINDS.index(kind)
        self.seed = 98843 + 773*self.code + 211*variant
        self.geometry = Random(self.seed).uniform
        self.bark = Random(self.seed+1836).uniform
        self.wood = Surface()
        self.leaves = Surface()
        self.knots = set()
        self.armatures = []
        self.crowns = []
        self.whips = []

    def export(self, out):
        name = f"{self.kind}_{self.lod}_{self.variant}"
        with (out / (name+".bin")).open("wb") as file:
            file.write(struct.pack("<I",2))
            self.wood.export(file,"gorge_bark")
            self.leaves.export(file,self.kind)
        pts=np.asarray(self.leaves.vertices+self.wood.vertices)[:,:3]
        counts=[len(s.indices)//3 for s in [self.wood,self.leaves]]
        print(name, sum(counts), "tris", counts, "spans", np.round(np.ptp(pts,axis=0),2),
              "crowns", len(self.crowns), "whips", len(self.whips), flush=True)

    def branch(self, points, radii, root=False, scaffold=True):
        """Transport smooth, fluted rings along the limbs. Preserve all joins."""
        assert len(points)==len(radii)
        if self.knots and not root:
            assert tuple(points[0]) in self.knots, ("loose base",points[0])
        self.knots.update(map(tuple,points))
        if scaffold and not root:
            self.armatures.extend(points)
        width=max(radii)
        lod=self.lod
        tone=(.13,.495,.859)[self.code]
        sf=self.wood
        if root and lod==2:
            return points
        # The finest twigs are crossed strokes. The dark core survives the
        # common viewing angles when seen through the leaves in winter.
        # Keep the eight old zelkova limbs round even in the last mesh.
        # Flat strokes lose their upper snow edge and become uniformly dark.
        low_limb=.137 if self.kind=="zelkova" else .275
        if (lod==2 and width<low_limb) or (lod==1 and width<.099) or (lod==0 and width<.018):
            shape=2 if width > (.059 if lod==2 else .038) else 1
            prev=None
            for i,(p,q) in enumerate(zip(points,points[1:])):
                axis=unit(q-p)
                if prev is None:
                    plane=unit(np.cross(axis,X if abs(axis[0])<.77 else Z))
                else:
                    plane=unit(prev-axis*float(prev@axis))
                across=unit(np.cross(axis,plane))
                prev=plane
                for a,b in [(plane,across),(across,plane)][:shape]:
                    index=len(sf.vertices)
                    for j in (0,1):
                        for sign in (-1,1):
                            w=radii[i+j]*(1.09+.057*lod)
                            sf.add(points[i+j]+a*sign*w,b,.5+sign*.25,i*.14+.14*j,
                                   tone,w*3.4,.51)
                    sf.quad(index,index+1,index+3,index+2)
            return points
        sides=[(14,9,5),(10,6,4),(7,4,3),(4,3,3)][
            0 if width>.24 else 1 if width>.105 else 2 if width>.039 else 3][lod]
        if root:sides=(6,3,3)[lod]
        if self.kind=="zelkova" and lod==2 and width<.275:
            sides=3
            radii=[r*1.153 for r in radii]
        rings=[]
        phase=self.bark(-1.67,1.67)
        step=0.
        for i,(a,b) in enumerate(zip(points,points[1:])):
            length=float(np.linalg.norm(b-a))
            div=1
            if lod==0 and not root and width>.073:
                div=min(5,max(2,int(length/.29)+1))
            elif lod==1 and width>.29:
                div=min(2,max(1,int(length/.56)+1))
            c=a+unit(b-points[max(0,i-1)])*length*.33
            d=b-unit(points[min(len(points)-1,i+2)]-a)*length*.33
            for k in range(div):
                t=k/div
                radius=mix(radii[i],radii[i+1],t)*(1.-.034*sin(pi*t))
                rings.append((cubic(a,c,d,b,t),radius,step+t*length))
            step+=length
        rings.append((points[-1],radii[-1],step))
        normal=None
        for i,(pt,r,arc) in enumerate(rings):
            tangent=unit(rings[min(i+1,len(rings)-1)][0]-rings[max(0,i-1)][0])
            if normal is None:normal=X if abs(tangent[0])<.87 else Z
            normal=unit(normal-tangent*float(normal@tangent))
            aside=np.cross(normal,tangent)
            for k in range(sides+1):
                u=k/sides
                theta=u*tau
                n=normal*cos(theta)+aside*sin(theta)
                lateral=aside*cos(theta)-normal*sin(theta)
                # Hornbeam ribs twist slowly along the bole. A narrower
                # second rhythm suggests the hollows between muscle bands.
                h=theta*4+phase+arc*.96+sin(arc*1.76)*.40
                l=theta*3-phase*.7-arc*.61
                amp=(.057,.145,.084)[self.code]*(1.19 if pt[1]<.8 else 1.)
                fluting=amp*(sin(h)+.46*sin(l))
                n0=unit(n-lateral*amp*(2.5*cos(h)+.81*cos(l)))
                sf.add(pt+n*r*(1.+fluting),n0,u,arc*.57,tone,r*3.4,.5+fluting*2.35)
                z=len(sf.vertices)-1
                if i and k:sf.quad(z-sides-2,z-1,z,z-sides-1)
        if width>.084 and not root and lod==0:
            end=len(sf.vertices)-1-sides
            for k in range(1,sides-1):sf.indices.extend((end,end+k,end+k+1))
        return points

    def roots(self,foot,width):
        local=Random(self.seed+65).uniform
        count=(9,7,6)[self.code]
        for j in range(count):
            angle=tau*j/count+local(-.14,.11)
            d=radial(angle)
            span=width*local(2.1,3.54)
            r=width*local(.231,.418)
            points=[foot+width*d*.25,foot*.34+d*width*.71+Y*.08,
                    d*span*.61+Y*.053,radial(angle+.08)*span*.89-Y*.061,
                    radial(angle+.18)*span-Y*.25]
            self.branch(points,[r*1.21,r,r*.636,r*.281,.008],root=True)

    def form(self,rows):
        return self.branch([v(*r[:3]) for r in rows],[r[3] for r in rows])

    def crown(self,foot,size,a,tilt,value):
        assert tuple(foot) in self.knots
        self.crowns.append((foot,size,a,tilt,value))

    def twig(self,p,d,radius=.042,arch=.085):
        mid=p+d*.47+Y*arch
        return self.branch([p,mid,p+d],[radius,radius*.67,.006])[-1]

    def card(self,start,end,roll,width,normal,light,grain,bow=0.,ribbon=False,primary=True):
        assert tuple(start) in self.knots
        axis=unit(end-start)
        flat=unit(np.cross(axis,Y if abs(axis[1])<.94 else X))
        front=np.cross(flat,axis)
        across=flat*cos(roll)+front*sin(roll)
        front=np.cross(across,axis)
        sf=self.leaves
        for t in ((0.,.49,1.) if bow else (0.,1.)):
            center=mix(start,end,t)+front*bow*sin(pi*t)
            for u in (-.5,.5):
                n=unit(normal+across*u*.65+axis*.189*t)
                sf.add(center+u*across*width,n,u+.5,t,light+.13*t,grain,t,
                       (.4 if primary else .11) if ribbon else (1. if primary else .66))
            k=len(sf.vertices)
            if t:sf.quad(k-4,k-3,k-1,k-2)

    def tuft(self,p,s,a,tilt,key,j):
        """Share three outer leaf fans and their winter fork at every LOD."""
        lod=self.lod
        s*=(1.124,1.228,1.089)[self.code]
        f=Random(self.seed+31179+j*103).uniform
        stain=f(.08,.955)
        tips=[]
        for i in range(3):
            phi=a+(i-1)*2.086+f(-.181,.194)
            u=radial(phi)
            slope=tilt+(.16,.565,-.181)[i]+f(-.319,.248)
            direction=unit(u+Y*slope)
            tip=p+direction*s*f(1.214,1.346)
            normal=unit(Y+u*.779)
            self.card(p,tip,(.946,-1.23,.037)[i]+f(-.288,.216),s*f(1.677,1.783),
                      normal,key+f(-.082,.054),stain)
            tips.append((phi,u,slope,direction,tip))
        if lod==2:return
        for i,(az,u,pitch,d,tip) in enumerate(tips):
            edge=az+1.013
            shoulder=unit(radial(edge)+Y*(pitch*.471+f(-.116,.413)))
            leaf_normal=unit(Y+radial(edge)*.728)
            self.card(p,p+shoulder*s*1.065,(.121,.938,-.737)[i],s*1.262,leaf_normal,
                      key-.009,stain,primary=False)
            if lod==1:continue
            base=mix(p,tip,.501)
            mid=mix(p,tip,.297)
            self.branch([p,mid,base],[.014*s,.011*s,.004],scaffold=False)
            for k in range(6):
                root=base if k>1 else mid
                phi=az+(k-2.37)*.696+f(-.44,.36)
                ray=radial(phi)
                rise=pitch*.476+f(-.61,.547)
                direction=unit(ray+Y*rise)
                n=unit(Y+ray*.68+u*.36)
                length=s*f(.481,.716)
                self.card(root,root+direction*length,(-1.18,.32,1.21,-.19,.817,-.36)[k]+f(-.4,.39),
                          length*f(1.1,1.443),n,key+f(-.172,.081),stain,
                          bow=length*.111 if k==1 else 0.,primary=False)

    def pendants(self,p,s,az,span,key,j):
        """Match three hanging lines at all levels, with finer leaves close up."""
        f=Random(self.seed+40257+211*j).uniform
        stain=f(.08,.955)
        spread=radial(az+pi*.5)
        for i in range(3):
            offset=(.0,-.771,.696)[i]
            end=p+s*radial(az+offset)*f(.263,.54)+spread*s*offset*.624
            fall=span*f(.723,1.235)
            swing=radial(az+f(-1.31,1.24))*s*.198
            pole=mix(p,end,.67)+Y*.189
            bottom=end+swing-Y*fall
            n=unit(Y+radial(az+offset)*.73)
            self.card(p,bottom,(.916,-.633,.13)[i]+.19*offset,s*1.113,n,key-.086,stain,ribbon=True)
            if self.lod==2:continue
            self.branch([p,pole],[.012,.003],scaffold=False)
            self.card(pole,mix(pole,bottom,.964),(-.468,.87,-.893)[i]+.41*offset,
                      s*.835,n,key-.116,stain,bow=.183*s,ribbon=True,primary=False)
            if self.lod==1:continue
            tip=mix(pole,bottom,.493)+swing*.31
            self.branch([pole,tip],[.007,.003],scaffold=False)
            self.card(tip,bottom+spread*(i-1)*.177,(-.233,1.37,.319)[i],s*.71,n,key-.014,
                      stain,bow=.13*s,ribbon=True,primary=False)

    def zelkova(self):
        # Zelkova serrata. A broad, weighty buttress and an abrupt high split.
        # The old arms turn from upright to near-horizontal, leaving a skylit fan.
        idx=self.variant
        f=self.geometry
        starts=[
            [(0,-.4,0,.817),(.035,.12,.02,.72),(.09,.46,.04,.57),
             (.143,1.04,.024,.487),(.199,1.58,.071,.45),(.19,1.89,.114,.449),
             (.126,2.24,.09,.392),(.21,2.49,.14,.319),(.395,2.91,.263,.234)],
            [(0,-.36,0,.78),(-.012,.05,.07,.668),(-.14,.42,.14,.546),
             (-.243,.901,.207,.445),(-.43,1.451,.234,.416),(-.71,1.92,.201,.354),
             (-.769,2.36,.274,.32),(-.91,2.816,.39,.295),(-.85,3.14,.49,.231)],
            [(0,-.4,0,.852),(.046,.09,.05,.756),(.21,.41,.13,.61),
             (.42,.87,.159,.524),(.51,1.221,.175,.479),(.61,1.57,.196,.409),
             (.81,1.874,.318,.347),(.98,2.285,.45,.258),(1.069,2.62,.50,.217)]]
        shaft=self.form(starts[idx])
        self.roots(shaft[2],(.57,.53,.607)[idx])
        # Knot number, azimuth, span, final level, lateral turn, foliage scale.
        frameworks=[
           [(4,.12,4.87,4.23,.17,1.09),(5,2.95,4.41,4.6,-.18,1.14),
            (5,4.51,3.98,5.63,.19,.956),(6,1.48,4.14,5.39,.14,1.02),
            (7,2.24,2.874,6.11,.26,1.02),(7,5.52,3.14,6.43,.27,1.004),
            (8,3.96,2.19,7.01,-.16,.98),(8,.749,1.67,7.49,-.13,1.06)],
           [(4,3.36,4.38,4.73,.19,1.05),(5,.21,3.726,5.32,-.22,.96),
            (6,2.012,4.27,5.61,.12,.95),(6,4.536,4.139,5.91,-.32,1.03),
            (7,5.612,3.212,6.745,-.36,.914),(7,.876,3.117,7.42,.19,.971),
            (8,2.96,2.39,7.65,.17,.986),(8,4.66,1.371,8.255,-.27,.93)],
           [(4,3.17,4.982,4.25,-.17,1.056),(4,4.87,3.269,4.5,-.35,.98),
            (5,.21,4.738,4.577,-.28,1.005),(6,1.69,3.97,5.33,.16,.945),
            (7,2.85,4.061,5.98,-.19,1.16),(7,5.341,3.65,5.86,.13,1.063),
            (8,.771,2.788,6.78,-.31,1.03),(8,3.216,1.58,7.51,.313,1.05)]]
        for j,(k,a,length,level,turn,size) in enumerate(frameworks[idx]):
            root=shaft[k]
            d=radial(a)
            across=radial(a+pi*.5)
            rise=level-root[1]
            end=root+d*length+Y*rise+across*length*turn
            arm=[root]
            for t in (.167,.366,.591,.825,1.):
                x=t*t*.534+.466*t+sin(t*tau)*.054*cos(j*2.7+idx)
                y=t+.097*sin(t*pi)+.06*sin(t*pi*2.)+sin(t*pi)*.093*sin(1.374*j+idx)
                z=x*turn+.047*sin(t*pi*2.)+.118*sin(t*pi)*cos(j*1.893)
                arm.append(root+d*length*x+Y*rise*y+across*length*z)
            width=.229-.012*j+(.026 if j==0 else .0)
            self.branch(arm,[width*q for q in (1.,.817,.668,.436,.247,.086)])
            # Side forks always leave the inner reaches bare.
            for h,(nearest,side) in enumerate(((3,1),(4,-1))):
                p=arm[nearest]
                az=a+turn+side*f(.73,1.13)
                leafway=radial(az)
                span=f(1.12,1.69)*size
                up=(.261 if h else .757)+f(-.337,.307)+.354*sin(2.435*j+idx)
                u=p+leafway*span+Y*up
                q=mix(p,u,.56)+Y*(.17 if h else .124)
                self.branch([p,q,u],[width*(.36 if h else .49),.031,.007])
                self.crown(u,size*f(.763,1.04),az,.03,.35+.077*(u[1]-3.))
                lateral=radial(az-side*1.19)*size*f(.61,.95)+Y*f(.25,.48)
                bud=self.twig(q,lateral,.026,.057)
                self.crown(bud,size*.791,az-side*.72,.153,.351+.077*(bud[1]-3.))
            self.crown(arm[-1],size,a+turn,.156,.395+.072*(level-3.))
            end=self.twig(arm[-2],Y*f(.771,1.21)-d*f(.157,.547),.039)
            self.crown(end,size*.806,a-.59,.163,.47+.065*(level-3.))

    def hornbeam(self):
        # Carpinus laxiflora. A taller shaded oval crown, ridged muscle bark
        # and a dominant, crooked leader. Lower limbs bend down before rising.
        idx=self.variant
        f=self.geometry
        axes=[
            [(.02,.07),(.17,.18),(.114,.23),(-.017,.301),(-.131,.276),(-.13,.185),
             (.097,.086),(.188,.017),(.133,-.09),(.331,-.12),(.491,-.25),
             (.361,-.14),(.154,.027),(.234,.177)],
            [(-.107,.023),(-.218,.17),(-.294,.129),(-.401,.197),(-.441,.351),
             (-.603,.29),(-.711,.18),(-.769,.071),(-.681,.013),(-.843,-.13),
             (-1.107,-.187),(-1.156,-.244),(-1.28,-.178),(-1.59,.07)],
            [(.071,-.06),(.249,-.081),(.38,-.14),(.335,-.266),(.491,-.37),
             (.617,-.405),(.633,-.29),(.84,-.176),(.963,-.13),(.911,.08),
             (.817,.18),(.919,.267),(1.041,.371),(1.09,.427)]]
        height=(8.279,7.41,8.51)[idx]
        radius=(.311,.36,.33)[idx]
        stem=[v(.0,-.31,.0),v(.01,.097,.012)]
        stem.extend(v(x,height*(i+1)/14,z) for i,(x,z) in enumerate(axes[idx]))
        self.branch(stem,[radius*q for q in (1.55,1.31,1.,.89,.8,.727,.67,.574,.49,
                     .41,.31,.248,.199,.139,.103,.059)])
        self.roots(stem[2],radius*1.223)
        if idx==0:
            keys=[(5,.18,2.344,.63),(5,3.21,2.046,.92),(6,4.76,2.04,1.37),
                  (7,1.72,2.147,1.11),(7,2.77,2.676,1.62),(8,.527,2.434,1.87),
                  (9,5.15,1.93,2.06),(10,2.08,1.988,1.394),(11,3.715,1.741,1.496),
                  (12,.877,1.47,1.72),(13,5.11,1.188,1.19)]
        elif idx==1:
            keys=[(4,3.24,2.33,.61),(5,.49,2.107,1.41),(6,4.621,2.364,1.062),
                  (6,2.27,2.888,1.39),(7,5.882,2.437,1.236),(8,3.34,2.104,1.68),
                  (8,1.138,2.63,1.981),(9,4.86,2.143,1.929),(10,.494,2.013,1.634),
                  (11,2.12,1.569,1.827),(12,4.066,1.492,1.048)]
        else:
            keys=[(5,.233,2.19,1.119),(5,3.02,2.511,1.068),(6,1.398,2.16,1.7),
                  (7,4.922,2.124,1.321),(8,2.611,2.535,1.819),(8,.172,2.046,1.968),
                  (9,3.613,2.011,1.874),(10,1.38,1.965,2.112),(11,5.27,1.763,2.039),
                  (12,2.04,1.193,1.592)]
            # Split the leader upward starting low on a secondary trunk.
            p=stem[4]
            q=[p,v(-.17,2.477,-.54),v(-.647,3.363,-.613),v(-.871,4.06,-.79),
               v(-1.12,4.895,-.57),v(-1.298,5.91,-.625),v(-1.442,6.73,-.791)]
            self.branch(q,[.187,.141,.125,.11,.08,.063,.023])
            for j in (2,4,5,6):
                az=3.36+(-1 if j%2 else 1)*f(.16,.76)
                u=self.twig(q[j],radial(az)*f(.821,1.55)+Y*f(.21,1.19),.06,-.14)
                self.crown(u,.936,az,-.08,.41+.04*(u[1]-4.))
        for j,(k,a,length,rise) in enumerate(keys):
            p=stem[k]
            d=radial(a)
            turn=radial(a+pi*.5)*f(-.331,.316)
            arm=[p]
            for t in (.27,.564,.772,1.):
                lift=rise*t-(.262 if j<4 else .076)*sin(t*pi)+.153*sin(t*tau)*sin(2.4*j)
                arm.append(p+d*t*length+Y*lift+turn*(t+.4*sin(t*5.)))
            thick=.118-.006*j
            self.branch(arm,[thick*q for q in (1.,.688,.435,.291,.089)])
            self.crown(arm[-1],f(.783,.981),a,-.138,.32+.04*(arm[-1][1]-3.))
            for h,sign in enumerate((-1,1)):
                angle=a+sign*f(.944,1.471)
                off=radial(angle)*f(.658,1.017)+Y*(f(-.291,.71)+.493*sin(j*2.914+h*3.013+idx))
                bud=self.twig(arm[2+h],off,.036,-.113)
                self.crown(bud,f(.762,.956),angle,-.147,.321+.056*(bud[1]-3.))
            if j%3==2:
                bud=self.twig(arm[1],Y*.92-d*.32,.037,.034)
                self.crown(bud,.941,a,.135,.322+.052*(bud[1]-3.))
        for j in range(4):
            angle=tau*j/4+f(-.121,.299)
            end=self.twig(stem[-2],radial(angle)*.867+Y*f(.52,.866),.035,.188)
            self.crown(end,.841,angle,.32,.685)
        self.crown(stem[-1],1.04,.41,.4,.694)

    def willow(self):
        # A leaning, split streamside willow. Long flexible branchlets drape
        # from a second layer of short spurs at the arch of each main bough.
        idx=self.variant
        f=self.geometry
        shafts=[
            [(0,-.36,.0,.621),(-.04,.11,.021,.517),(-.16,.471,.054,.416),
             (-.42,.908,.067,.37),(-.576,1.41,.11,.306),(-.577,1.984,.13,.27),
             (-.718,2.583,.312,.163),(-.651,3.263,.491,.12)],
            [(0,-.31,0,.59),(.031,.07,.02,.52),(.132,.438,.098,.421),
             (.235,.871,.167,.346),(.521,1.203,.251,.31),(.842,1.586,.314,.273),
             (1.21,2.125,.36,.179),(1.453,2.757,.279,.124)],
            [(0,-.39,.0,.711),(.049,.061,.02,.616),(.03,.418,.077,.496),
             (-.169,.811,.211,.378),(-.387,1.266,.363,.321),(-.444,1.828,.479,.259),
             (-.39,2.433,.592,.213),(-.45,3.104,.591,.138)]]
        stem=self.form(shafts[idx])
        self.roots(stem[2],.532)
        tables=[
            [(3,.16,3.47,3.76),(4,3.24,3.45,3.724),(4,1.821,2.649,4.358),
             (5,4.862,3.221,4.518),(6,2.35,2.388,4.953),(6,.988,2.821,5.392),
             (7,3.975,2.147,5.536),(7,6.109,1.269,6.041)],
            [(3,3.176,2.3,3.097),(4,.161,3.751,3.842),(5,1.892,2.971,4.07),
             (6,4.717,2.99,4.327),(6,.85,2.631,4.791),(7,2.897,2.014,5.212),
             (7,5.681,2.421,5.31)],
            [(2,.268,3.919,3.804),(3,3.182,3.18,3.94),(4,4.876,3.419,4.485),
             (5,1.472,2.971,5.073),(5,.32,3.048,4.933),(6,2.957,2.669,5.116),
             (6,5.568,2.415,5.701),(7,4.126,1.881,5.933),(7,1.065,1.497,6.249)]]
        for j,(k,az,span,y) in enumerate(tables[idx]):
            p=stem[k]
            out=radial(az)
            curve=radial(az+pi*.5)*f(-.523,.624)
            arm=[p]
            for t in (.185,.347,.569,.779,1.):
                delta=out*span*(.61*t+.39*t*t)+curve*(sin(pi*t)+t*.16)
                lift=(y-p[1])*(t+.27*sin(pi*t))+.20*sin(t*pi)
                arm.append(p+delta+Y*lift)
            thick=.189-.0131*j
            self.branch(arm,[thick*u for u in (1.,.81,.626,.402,.228,.088)])
            self.crown(arm[-1],.852,az,.07,.39+.061*j)
            self.whips.append((arm[-1],1.,az,f(1.85,2.974),.38+.054*j))
            for h,sign in enumerate((1,-1)):
                a=az+sign*f(.641,1.367)
                bud=self.twig(arm[3+h],radial(a)*f(.877,1.381)+Y*f(.137,.669),.066,.193)
                self.crown(bud,.766,a,.11,.372+.049*j)
                self.whips.append((bud,.92,a,f(1.694,3.121),.388+.054*j))
            a=az+1.655
            u=self.twig(arm[3],radial(a)*.631+Y*.723,.042,.125)
            self.crown(u,.836,a,.284,.547+.026*j)

    def build(self):
        getattr(self,self.kind)()
        for j,crown in enumerate(self.crowns):
            self.tuft(*crown,j)
        for j,whip in enumerate(self.whips):
            self.pendants(*whip,j)


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("out",type=Path)
    parser.add_argument("kinds",nargs="*")
    args=parser.parse_args()
    args.out.mkdir(parents=True,exist_ok=True)
    for name in args.kinds or KINDS:
        if name not in KINDS:parser.error("Unknown tree family "+name)
        for variant in range(3):
            previous=None
            for lod in range(3):
                tree=Tree(name,variant,lod)
                tree.build()
                anchors=np.array([*tree.armatures,*[c[0] for c in tree.crowns],*[w[0] for w in tree.whips]])
                if previous is not None:assert np.array_equal(previous,anchors)
                previous=anchors
                tree.export(args.out)


if __name__=="__main__":
    main()
