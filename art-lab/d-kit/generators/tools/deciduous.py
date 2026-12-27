"""Mountain cherry and Korean maple, metre scale Y-up, built from fork to twig.

Crown and branch habits:
https://plants.ces.ncsu.edu/plants/prunus-sargentii/
https://www.treesandshrubsonline.org/articles/acer/acer-pseudosieboldianum/
The colours, dimensions and billow shapes are art direction for this test.
"""
from math import sin, cos, pi
from random import Random
import numpy as np


def vec(x, y, z):
    return np.array((x, y, z), dtype=float)


def radial(angle):
    return vec(cos(angle), 0, sin(angle))


UP = vec(0, 1, 0)


def unit(x):
    return x / max(np.linalg.norm(x), 1e-8)


def build(m, seed, lod=0, kind='cherry'):
    # Separate seeded growth and leaf draws keep the main forks between LODs.
    tree = Random(int(seed))
    spur = Random(int(seed) + 1451).uniform
    rand = tree.uniform
    leaves = Random(int(seed) + 2117)
    noise = leaves.uniform
    maple = kind in ('maple','gold')
    wood = '#6e5143' if maple else '#683b36'
    twig = '#80533b' if maple else '#854b46'

    def limb(points, widths, sides, bark=wood):
        # Keep every child attachment at exactly the same position.
        if lod and len(points) >= 6:
            if len(points)==8:
                use = [0,1,3,5,7] if lod==1 else [0,3,5,7]
            else:
                use = [0,2,3,4,5] if lod==1 else [0,3,4,5]
            points = [points[k] for k in use]
            widths = [widths[k] for k in use]
        if bark == wood:
            base = '#554539' if maple else '#503831'
            sun = '#85654a' if maple else '#905342'
            bark = [base if p[1]<.5 else sun if w<.046 else wood
                    for p,w in zip(points,widths)]
        m.tube(points, widths, bark, sides=max(3, sides-lod*2))

    # Modulate light by both crown height and the branch's outer envelope.
    def tint(y, edge):
        t = min(1., max(0., .62*edge + .135*(y-3.) + noise(-.17,.23)))
        low, high = ((185,108,116),(255,253,216)) if maple else ((192,134,170),(255,255,249))
        if kind=='oak': low,high=(100,148,133),(233,255,252)
        if kind=='gold': low,high=(206,140,106),(255,255,235)
        return '#' + ''.join('%02x'%round(a+(b-a)*t) for a,b in zip(low,high))

    def spray(origin, angle, rise, length, width, edge, roll):
        axis = radial(angle)
        d = unit(axis + UP*rise)
        tip = origin+d*length
        light = unit(axis*noise(.38,.93)+UP*noise(.52,1.3))
        m.card(kind, origin, tip, width, color=tint(tip[1],edge),
               normal=light, bend=length*(.08 if maple else .055), roll=roll)

    def fan(base, a, slope, scale, central):
        # Five divergent branchlets form a fan.
        if lod==2:
            for i in range(2 if central else 1):
                spray(base-.32*radial(a),a+(-.46 if i else .46),slope+noise(-.22,.19),
                      1.76*scale,2.23*scale,.45,(-1 if i else 1)*noise(.68,1.23))
            return
        for j in range(5):
            phi = a + (j-2)*.61 + noise(-.21,.21)
            tilt = slope + noise(-.63,.65)
            axis = radial(phi)
            span = noise(.52,.87)*scale
            end = base+unit(axis+UP*tilt)*span
            knee = base+(end-base)*.53+radial(phi+pi*.5)*noise(-.13,.13)+UP*(.08 if maple else -.035)
            if lod==1:
                spray(base,phi,tilt,span+.56,1.07*scale,.46,noise(-1.32,1.32))
                if j%2==1:
                    spray(knee,phi+.51,tilt-.36,.89*scale,.98*scale,.63,noise(-1.5,1.5))
                continue
            limb([base,knee,end],[.014,.009,.0032],3,twig)
            # Fine flower spurs on both sides, plus an upturned terminal.
            for k in range(3):
                root = (knee+base)*.5 if k==0 else (knee if k==1 else end)
                side = (-1 if (k+j)%2 else 1)
                direction = phi + (side*noise(.7,1.45) if k<2 else noise(-.36,.36))
                pitch = tilt+noise(-.31,.45)
                start = root+unit(radial(direction)+UP*pitch)*noise(.10,.24)*scale
                limb([root,start],[.0058,.002],3,twig)
                for q in range(3):
                    lean = direction+noise(-.34,.34)+(q-1)*.84
                    up = pitch*.43+noise(-.58,.44)+(-.29 if maple else .28)
                    size = noise(.36,.64)*scale
                    spray(start,lean,up,size,size*noise(.92,1.39),.24+k*.25,
                          noise(-.52,.52)+(q-1)*1.01)

    if maple:
        return _maple(m, rand, lod, fan)

    # Root flare, then one bent trunk with successively narrower leaders.
    theta = rand(-.36,.36)+tree.choice([0,pi])
    wind = radial(theta)
    across = radial(theta+pi/2)
    height = .79 if maple else 1.95
    radius = .211 if maple else .302
    sway = rand(.23,.48)
    trunk = [vec(0,-.17,0), UP*.07, UP*(height*.19)+wind*.05,
             UP*(height*.46)+wind*sway*.67+across*.045,
             UP*(height*.73)+wind*sway+across*.21,
             UP*height+wind*sway*.8+across*.18]
    limb(trunk,[radius*r for r in (1.45,1.26,1,.88,.79,.68)],12)
    for i in range(8):
        axis=radial(theta+i*pi*.25+rand(-.18,.18))
        w=radius*rand(.31,.6)
        span=rand(.54,1.12)
        if lod!=2:
            limb([trunk[2]+axis*radius*.55,axis*radius*1.14+UP*.11,
                  axis*span*.73+UP*.037,axis*span-UP*.055],[w,w*.86,w*.48,.009],6)
    # Each leader has two side forks, then a smaller crown at the end.
    # Stagger the low boughs and keep one leader high above the others.
    for i in range(4):
        a = theta + i*2.39996 + rand(-.27,.27)
        u,v = radial(a),radial(a+pi*.5)
        start = trunk[[3,4,5,5][i]]
        reach = [2.06,1.69,1.21,.49][i]*rand(.82,1.15)
        high = [3.38,4.24,5.08,5.99][i]+rand(-.22,.22)-(.21 if maple else 0)
        end = u*reach+wind*.29+UP*high
        lead = [start]
        for j in range(1,8):
            t=j/7
            arch = sin(pi*t)*(.32 if maple else -.09)
            lead.append(start+(end-start)*t+UP*arch
                        +v*(sin(t*pi*1.73)*.21+rand(-.1,.1))
                        +u*(sin(t*pi)*rand(-.11,.22)))
        r = (radius*.46 if i<2 else radius*.53)*rand(.91,1.09)
        limb(lead,[r*w for w in (1,.94,.83,.76,.61,.48,.36,.25)],9)
        # Shorter lateral shoots under the living crown. Sparse forked ends
        # pick out the trunk against sky, particularly at player height.
        if lod==0:
            for j in (2,4,6):
                foot=lead[j]
                u=radial(a+(1 if j==4 else -1)*spur(.89,1.94))
                crooked=foot+u*spur(.24,.51)+UP*spur(-.08,.14)
                node=crooked+u*spur(.17,.31)+UP*spur(.12,.34)+v*.10
                end=node+u*.23+UP*.07
                limb([foot,crooked,node,end],[.032,.021,.011,.002],4)
                limb([crooked,crooked+u*.15+UP*.2-v*.26,
                      crooked+u*.16+UP*.46-v*.35],[.014,.008,.002],3,twig)
                limb([node,node+UP*.22+v*.11],[.008,.002],3,twig)
        for k in range(3):
            base=lead[[3,5,7][k]]
            # Alternate the lateral forks to leave a notch between sprays.
            angle = a + (-1 if i%2 else 1)*[-.64,.77,.1][k]+rand(-.2,.2)
            extent = (2.89 if maple else 2.78) - [0,.08,.51,1.1][i]
            extent *= rand(.85,1.07)
            if i==3 and k==2:
                extent=.61
            top = high+[(-.57 if i==0 else -.87),.12,.51][k]+rand(-.27,.27)
            tip = radial(angle)*extent+wind*.29+UP*top
            side = radial(angle+pi/2)
            fork = [base]
            for j in range(1,6):
                t=j*.2
                arc = (.34 if maple else -.18)*sin(pi*t)
                fork.append(base+(tip-base)*t+UP*arc+side*rand(-.15,.15)+UP*rand(-.085,.085))
            radius2 = r*[.51,.37,.26][k]
            limb(fork,[radius2*w for w in (1,.91,.72,.56,.45,.28)],6)
            for j in range(3):
                depart = fork[3+j]
                phi=angle+[1.33,-1.15,.06][j]+rand(-.31,.31)
                rise = rand(-.26,.53) if maple else rand(.14,.79)
                span=rand(.35,.76)
                outer=depart+unit(radial(phi)+UP*rise)*span
                middle=(depart+outer)*.5+UP*(.085 if maple else -.075)+side*rand(-.1,.1)
                if lod<2:
                    limb([depart,middle,outer],[.021,.014,.006],4,twig)
                else:
                    limb([depart,outer],[.022,.008],3,twig)
                fan(outer,phi,rise,rand(.78,1.12),j==2)


def _maple(m, rand, lod, fan):
    """One continuous leader. Stagger the laterals on its outer bends."""
    yaw = rand(-.22, .22)
    x_axis = radial(yaw)*rand(.91, 1.04)
    z_axis = radial(yaw+pi/2)*rand(.96, 1.07)
    lean = rand(-.069, .069)
    bow = rand(-.15, .12)
    high = rand(.97, 1.04)

    def branch(origin, r, *knots):
        points, radii = [origin], [r]
        for x,y,z,width in knots:
            sweep = lean*y+bow*sin(1.02*y)
            p = (x+sweep)*x_axis + y*high*UP + z*z_axis
            points.append(p)
            radii.append(width)
        shades = ['#513e35' if p[1]<.56 else '#63483b' if w>.09 else
                  '#77543f' if w>.035 else '#865640' for p,w in zip(points,radii)]
        sides = (12,8,6)[lod] if r>.19 else (8,6,4)[lod]
        m.tube(points,radii,shades,sides=sides)
        return points

    # The low right bough peels away from the convex side. The trunk then
    # rolls back over its roots and carries the top slightly off centre.
    t = branch(vec(0,-.26,0),.37,
        (-.025,.05,.01,.305),(-.025,.35,.08,.249),
        (.10,.88,.12,.221),(.21,1.31,.10,.197),(.17,1.63,.02,.172),
        (-.04,2.03,-.05,.158),(-.31,2.45,-.11,.139),
        (-.46,2.87,-.16,.116),(-.48,3.35,-.1,.103),
        (-.36,3.73,.02,.087),(-.04,4.14,.11,.076),
        (.16,4.52,.12,.062),(.21,4.96,-.02,.049),
        (.09,5.43,-.23,.038),(-.21,5.81,-.31,.027),
        (-.47,6.09,-.29,.016))
    for j in range(7):
        a=j*2*pi/7+rand(-.20,.20)
        d=radial(a)
        if lod<2:
            m.tube([t[2]+d*.083,d*.31+UP*.15,radial(a+.12)*.59+UP*.05,
                    d*rand(.77,1.06)-UP*.12],[.123,.096,.055,.009],
                   '#58463a',sides=6)
    # Shoot positions are centreline knots on the parent. The two flanks
    # carry unequal masses, with a lower shelf on the long leeward side.
    low = branch(t[4],.108,(.46,1.66,.19,.099),(.82,1.96,.29,.085),
        (1.29,2.16,.34,.071),(1.78,2.25,.25,.058),(2.28,2.42,.09,.041),
        (2.68,2.74,.01,.029),(2.95,3.10,-.04,.016))
    left = branch(t[7],.098,(-.72,2.75,-.10,.086),(-1.13,2.89,-.04,.073),
        (-1.62,3.07,.15,.062),(-2.01,3.36,.29,.047),
        (-2.32,3.69,.34,.034),(-2.78,3.86,.24,.017))
    back = branch(t[8],.078,(-.30,3.20,-.61,.067),(.04,3.49,-1.03,.053),
        (.44,3.63,-1.56,.042),(.76,3.86,-2.16,.034),
        (1.13,4.30,-2.57,.017))
    near = branch(t[10],.069,(-.61,4.00,.47,.057),(-.92,4.15,1.06,.049),
        (-1.03,4.17,1.64,.041),(-1.05,4.34,2.21,.028),
        (-1.17,4.65,2.58,.017))
    right = branch(t[11],.063,(.48,4.39,.31,.053),(1.09,4.53,.39,.047),
        (1.62,4.83,.41,.035),(2.04,5.02,.47,.026),(2.51,5.14,.62,.016))
    high_left = branch(t[13],.041,(-.24,5.16,-.51,.037),
        (-.89,5.34,-.88,.030),(-1.44,5.60,-1.03,.024),
        (-1.96,5.72,-1.11,.015))
    # Angle of the crown fan in plan, elevation at the tip, relative size.
    # A fork holds a pair of softer lateral clusters and a central crest.
    def tuft(root, angle, rise, scale):
        a = yaw+angle+rand(-.18,.18)
        out = radial(a)
        side = radial(a+pi/2)
        for j in (-1,0,1):
            extent=scale*rand(.80,1.08)
            v = out*(.32 if j else .47)+side*j*.46
            delta = extent*(v+UP*(rise+(.32 if j==0 else .03)+rand(-.10,.15)))
            middle = root+delta*.44+UP*.062
            tip = root+delta
            m.tube([root,middle,tip],[.017,.010,.004],'#815539',sides=4 if lod==0 else 3)
            fan(tip,a+j*.89,rand(-.24,.20)+(.31 if j==0 else .04),extent,j==0)
    # Smaller forks emerge at different heights, often reaching out in Z
    # to keep an open silhouette when seen from the reverse or side.
    def side_shoot(p, x,y,z, a, slope, scale):
        end=(x+lean*y+bow*sin(1.02*y))*x_axis+y*high*UP+z*z_axis
        sweep=radial(a+pi/2)*rand(-.19,.19)
        m1=p+(end-p)*.33+sweep*.8+UP*.097
        m2=p+(end-p)*.69+sweep-UP*.03
        m.tube([p,m1,m2,end],[.036,.026,.018,.011],'#77543f',sides=(6,4,3)[lod])
        tuft(end,a,slope,scale)

    side_shoot(low[3],1.66,2.63,1.78,1.03,.01,.91)
    side_shoot(low[4],2.42,3.12,-1.41,-.86,.14,.82)
    tuft(low[-1],.11,.05,.89)
    side_shoot(left[2],-1.96,3.08,-1.47,-2.44,.10,.89)
    side_shoot(left[3],-2.25,3.17,1.44,2.48,-.10,.81)
    tuft(left[-1],3.24,.18,.98)
    side_shoot(back[2],-.96,4.27,-2.36,-1.85,.24,.91)
    tuft(back[-1],-.95,.12,.95)
    tuft(near[-1],1.80,.21,.92)
    side_shoot(near[2],.59,4.76,1.87,1.06,.08,.90)
    side_shoot(right[2],1.89,4.45,1.90,.77,-.06,.88)
    tuft(right[-1],.09,.13,.96)
    side_shoot(t[14],1.21,5.86,-.89,-.52,.16,.96)
    tuft(high_left[-1],-2.84,.12,.9)
    tuft(t[-1],1.18,.11,1.05)
