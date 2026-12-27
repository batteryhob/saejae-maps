"""Small meadow assets in metres, Y up. Geometry stays constant across frames.

Shape references (NC State Extension Plant Toolbox):
https://plants.ces.ncsu.edu/plants/miscanthus-sinensis/
https://plants.ces.ncsu.edu/plants/cosmos-bipinnatus/
"""
import math
import random

import numpy as np


UP = np.array([0., 1., 0.])
TAU = math.tau
GOLDEN = math.pi * (3 - math.sqrt(5))


def _unit(a):
    return a / max(1.e-9, np.linalg.norm(a))


def _dir(a):
    return np.array([math.cos(a), 0., math.sin(a)])


def _blend(a, b, t):
    return '#' + ''.join('%02x' % round((1-t)*int(a[i:i+2],16)+t*int(b[i:i+2],16))
                         for i in [1,3,5])


def _cane(m, points, width, palette, angle, lod):
    """Two crossed strips share a centreline. Stem narrows above the sheaths."""
    for side in range(2 if lod == 0 else 1):
        across = _dir(angle+side*math.pi/2)*width*.5
        normal = _unit(UP*.6+_dir(angle+(side+1)*math.pi/2))
        p = points[0]
        a,b = p-across,p+across
        c = palette[0]
        for j,q in enumerate(points[1:], 1):
            v = across * (1.-.52*j/(len(points)-1))
            d,e = q-v,q+v
            f = palette[min(j,len(palette)-1)]
            m.tri(a,b,d,[c,c,f],normal=normal)
            m.tri(b,e,d,[c,f,f],normal=normal)
            a,b,c = d,e,f


def _blade(m,r,base,angle,length,width,end,colors,n,start=.15,reach=1.):
    """A twisting strap with tangent rotating from vertical into an arch."""
    direction,side = _dir(angle),_dir(angle+math.pi/2)
    twist, skew = r.uniform(-1.6,1.6),r.uniform(-.25,.25)
    normal = _unit(direction*.64+UP)
    # Tilt tends to increase toward the tip. Use constant arc length per section.
    p = base
    a,b = p-side*width*.33,p+side*width*.33
    c = colors[0]
    for j in range(1,n+1):
        t = j/n
        h = start+(end-start)*((j-.5)/n)**1.17
        tangent = reach*math.sin(h)*direction+math.cos(h)*UP
        p = p+length/n*(tangent+side*(skew*t))
        if j==n:
            m.tri(a,b,p,[c,c,colors[2]],normal=normal)
            break
        # The strap rotates around the local tangent instead of facing the camera.
        roll = twist*t
        across = side*math.cos(roll)+(direction*math.cos(h)-UP*math.sin(h))*math.sin(roll)
        half = across*width*.5*(1.-t**2.5)
        d,e = p-half,p+half
        f = _blend(colors[1],colors[2],max(0.,2*t-1))
        m.tri(a,b,d,[c,c,f],normal=normal)
        m.tri(b,e,d,[c,f,f],normal=normal)
        a,b,c = d,e,f


_STRAW = [
    ('#634527','#ae7737','#e0bd72'),
    ('#69482a','#cd994d','#f2d794'),
    ('#614628','#9c7332','#ebc66d'),
    ('#594425','#928039','#d1b158'),
    ('#674826','#b8863f','#f0c47b'),
    ('#66492b','#cf9b52','#e8c680'),
    ('#4a4026','#8c7535','#c6a463'),
    ('#67452b','#ac6833','#ddab63'),
]
_GRASS = [
    ('#293720','#658034','#a7b850'),
    ('#283621','#728a40','#b5bb66'),
    ('#25351e','#536e32','#98b047'),
    ('#35391b','#849238','#c4c669'),
    ('#343920','#978a38','#d6bd59'),
    ('#25351e','#587735','#a5b958'),
]


def _silver(m,r,lod):
    # A single prevailing wind inclines the inflorescences, with separate
    # radial lean for each cane. Keep these anchors identical across LODs.
    wind = r.random()*TAU
    phase = r.random()*TAU
    seeds = [r.randrange(2**30) for _ in range(11)]
    for i,seed in enumerate(seeds[:(11,10,8)[lod]]):
        g = random.Random(seed)
        angle = phase+GOLDEN*i
        radial = _dir(angle)
        d = math.sqrt(i/11)
        foot = radial*(.015+.106*d)-.055*UP
        h = g.uniform(1.17,1.44)-.18*d
        lean = radial*(.055+.235*d)+_dir(wind)*g.uniform(.06,.17)
        def stem(t):
            return foot + UP*h*t+lean*(t*.32+.68*t*t)
        p = stem(1.)
        plume_angle = wind+g.uniform(-.88,.88)
        axis = _unit(UP+lean*1.35+_dir(plume_angle)*g.uniform(.16,.47))
        length = g.uniform(.275,.41)
        width = length*g.uniform(.265,.365)*(1.,1.15,1.36)[lod]
        tip = p+axis*length
        hue = g.choice(['#fff9ee','#ffeacc','#fffefa','#fbe4cc','#fff5dc'])
        _cane(m, [stem(t) for t in ((0,.45,.75,1.) if lod==0 else (0,.58,1.))],
              (.0095,.012,.014)[lod], ('#71502a','#ac823e','#d4a961','#dfbd82'),angle,lod)
        roll = g.uniform(-1.1,1.1)
        for k in range((2,2,1)[lod]):
            n = _unit(UP+_dir(angle+k)*.43)
            m.card('silver',p-axis*.012,tip,width,hue,normal=n,roll=roll+k*math.pi/2)
        # Loose, splayed silky racemes glint past the perimeter of the main head.
        if lod==0:
            for j in range(8):
                t = (j+.5)/12
                u = _dir(j*GOLDEN+angle)
                a = p+axis*length*t
                b = a+axis*(length*.23)+u*width*.29
                c = a+axis*(length*g.uniform(.31,.52))+u*width*.53
                x = _dir(j*GOLDEN+angle+1.57)*g.uniform(.0018,.0038)
                m.tri(a,b+x,b-x,['#ba8650','#edd1a4','#fff4d8'],normal=UP)
                m.tri(b-x,b+x,c,['#edd3af','#fff2d6','#fff9ec'],normal=UP)
        # The two highest leaf sheaths alternate sides and diminish upward.
        for j in range((2,1,0)[lod]):
            t = (.31,.52)[j]+g.uniform(-.1,.1)
            _blade(m,g,stem(t),angle+j*math.pi+g.uniform(-.65,.65),
                   g.uniform(.43,.64)-.09*j,(.018,.025,.03)[lod],
                   g.uniform(1.38,2.4),g.choice(_STRAW),(5,3,2)[lod],reach=.76)
    # Young blades near the centre, older blades falling outward at the edge.
    for i in range((36,28,18)[lod]):
        g = random.Random(seeds[i%11]+i*3571)
        a = phase+GOLDEN*i+g.uniform(-.22,.22)
        d = g.uniform(.08,1.)**.68
        foot = _dir(a)*(.098*d)-.057*UP
        _blade(m,g,foot,a+g.uniform(-.48,.48),g.uniform(.83,1.23)-d*.29,
               g.uniform(.020,.032)*(1.,1.44,2.1)[lod],
               g.uniform(.7,1.22)+d**1.5*1.94,g.choice(_STRAW),
               (5,3,2)[lod],start=.1+d*.17,reach=.7)


def _grass(m,r,lod,small=False):
    a0 = r.random()*TAU
    seeds = [r.randrange(2**30) for _ in range(43)]
    scale = .56 if small else 1.
    for i,seed in enumerate(seeds[:(22,12,6)[lod] if small else (29,18,11)[lod]]):
        g = random.Random(seed)
        a = a0+i*GOLDEN+g.uniform(-.3,.3)
        d = math.sqrt(g.uniform(.03,1))
        point = _dir(a)*d*(.155 if small else .118)-UP*.032
        h = g.uniform(.38,.60)*(1.-.49*d**1.8)*scale
        _blade(m,g,point,a+g.uniform(-.68,.68),h,
               g.uniform(.016,.032)*(1.,1.51,2.25)[lod],
               g.uniform(.27,.96)+d*d*1.44,g.choice(_GRASS),(4,2,2)[lod])


def _bloom(m,g,centre,normal,radius,palette,lod,yellow):
    # A shallow cup of ray florets. Tips vary separately and have a small
    # centre notch. The disk is raised, so the flowers read from low angles.
    u = _unit(np.cross(normal,np.array([1.,0.,0.])))
    v = np.cross(normal,u)
    def radial(t):
        return u*math.cos(t)+v*math.sin(t)
    colour,mid,edge = palette
    phase = g.random()*TAU
    count = (10 if yellow else 8) if lod<2 else 7
    disk = .27 if yellow else .207
    for i in range(count):
        a = phase+i*TAU/count
        h = g.uniform(.07,.32)
        along = radial(a)*radius*g.uniform(.92,1.08)
        across = radial(a+math.pi/2)*radius*(math.pi/count)*g.uniform(.82,1.05)
        top = normal*radius
        n = _unit(normal-.2*radial(a)+UP*.2)
        root = centre+along*(disk*.42)
        shoulder = centre+along*.64+top*h*.5
        left,right = shoulder-across*.77,shoulder+across*.77
        tip = centre+along+top*h
        if lod==0:
            seam = shoulder-top*.094
            l,r = tip-across*.71,tip+across*.71
            notch = tip-along*.063-top*.024
            # Lower ray widens from the calyx, with a vein in the centre.
            a1,a2 = root-across*.26,root+across*.26
            m.tri(a1,left,seam,[colour,mid,mid],normal=n)
            m.tri(a1,seam,a2,[colour,mid,colour],normal=n)
            m.tri(a2,seam,right,[colour,mid,mid],normal=n)
            m.tri(left,l,seam,[mid,edge,mid],normal=n)
            m.tri(seam,l,notch,[mid,edge,edge],normal=n)
            m.tri(seam,notch,r,[mid,edge,edge],normal=n)
            m.tri(seam,r,right,[mid,edge,mid],normal=n)
        elif lod==1:
            m.tri(root,left,right,[colour,mid,mid],normal=n)
            m.tri(left,tip-across*.54,right,[mid,edge,mid],normal=n)
            m.tri(right,tip-across*.54,tip+across*.54,[mid,edge,edge],normal=n)
        else:
            m.tri(root,tip-across*.96,tip+across*.96,[colour,edge,edge],normal=n)
    core = centre+normal*radius*.15
    for i in range(count):
        a = phase+i*TAU/count
        l = centre+radial(a)*radius*disk
        r = centre+radial(a+TAU/count)*radius*disk
        m.tri(l,r,core,['#b65210','#d77b14','#ffc043' if yellow else '#ffd852'],normal=normal)
        if lod==0:
            middle = .5*(l+r)
            peak = middle*.65+core*.35+normal*radius*g.uniform(.04,.12)
            m.tri(middle,l,peak,['#bf620a','#e3961f','#fff377'],normal=normal)
            # Green involucre immediately under the petals.
            m.tri(l,r,centre-normal*radius*.14,'#738430',normal=normal)


def _flowers(m,r,lod,yellow):
    _grass(m,r,lod,small=True)
    phase = r.random()*TAU
    palette = r.choice([
        ('#be345b','#ed7198','#ffc0ca'),
        ('#b82556','#eb4d84','#ff90a8'),
        ('#db7f7d','#ffe9dc','#fffdf1'),
        ('#bc3661','#f183ab','#ffd7e0'),
    ])
    if yellow:
        palette = ('#d7790b','#ffbe1d','#fff18c')
    for i in range((8 if yellow else 6) - (1 if lod==2 else 0)):
        g = random.Random(r.randrange(2**30))
        angle = phase+GOLDEN*i
        radial = _dir(angle)
        d = math.sqrt(i/8)
        base = radial*(.118*d)-UP*.036
        h = g.uniform(.40,.56)-.09*d if yellow else g.uniform(.48,.62)-.105*d
        lean = radial*(.06+.075*d)+_dir(phase)*g.uniform(.013,.066)
        def point(t):
            return base+UP*t*h+lean*math.sin(t*1.35)
        n = _unit(UP+_dir(angle+g.uniform(-.75,.75))*g.uniform(.4,1.05))
        size = g.uniform(.021,.031) if yellow else g.uniform(.033,.050)
        color = palette if yellow or i%3!=2 else ('#dfae8d','#fff4dc','#fffef6')
        _cane(m,[point(t) for t in ((0,.45,.76,1.) if lod==0 else (0,.58,1.))],
              (.0055,.007,.0085)[lod],('#384124','#697c32','#849a44','#8b9b42'),angle,lod)
        _bloom(m,g,point(1.),n,size*(1.,1.1,1.23)[lod],color,lod,yellow)
        for j in range((4,2,1)[lod]):
            t = (.25,.44,.55,.69)[j]
            a = angle+j*math.pi+g.uniform(-.4,.4)
            axis = _dir(a)
            side = _dir(a+math.pi/2)
            p = point(t)
            rachis = (axis+UP*g.uniform(.15,.55))*(.15-.021*j)
            tip = p+rachis
            width = .011 if yellow else .006
            rib = side*width
            m.tri(p-rib*.38,p+rib*.38,tip,['#49602d','#52632c','#a0b04c'],normal=UP)
            if lod==0:
                for k in (-1,1):
                    for step in (1,2):
                        b = p+rachis*(.21*step)
                        end = b+rachis*.44+side*.041*k+UP*.012
                        m.tri(b-rib*.72,b+rib*.72,end,['#556323','#6e862b','#96b553'],normal=UP)


def build(m, seed, lod=0, kind='silver'):
    """Add one clump rooted at the origin. Accepts LOD 0 (close), 1 and 2."""
    r = random.Random(int(seed))
    lod = min(2,max(0,int(lod)))
    if kind=='silver':
        _silver(m,r,lod)
    elif kind=='grass':
        _grass(m,r,lod)
    elif kind in ('flower','yellow'):
        _flowers(m,r,lod,kind=='yellow')
    else:
        raise ValueError(f'Unknown meadow plant: {kind}')
    return m
