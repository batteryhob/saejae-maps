"""A wind-shaped Pinus densiflora. Branches point up at their tips, leaving
daylight between the tiers. X/Y is the silhouette from the primary view.
The three levels share scaffolds and the same individual crown centres.
The split leader, exposed inner boughs and tuft spacing refer to photos at
https://en.wikipedia.org/wiki/File:Pinus_densiflora_01.JPG
https://en.wikipedia.org/wiki/File:Japanese_Red_Pine_(Japanese_garden).JPG
The silhouette and dimensions are original choices for this sample.
"""
import math
import random

import numpy as np


def build(m, seed, lod=0):
    rng = random.Random(int(seed))
    up = np.array([0., 1., 0.])
    # Small variations in the bend, independent of the detail level.
    shear, twist, spread = rng.uniform(-.06,.08), rng.uniform(-.13,.14), rng.uniform(.93,1.05)

    def axis(t):
        return np.array([math.cos(t), 0., math.sin(t)])

    def limb(anchor, width, *knots):
        running = [anchor] if anchor is not None else []
        radii = [width] if anchor is not None else []
        for x,y,z,r in knots:
            running.append(np.array([x*spread + shear*y, y, z + twist*x]))
            radii.append(r)
        palette = ('#73534a', '#8e5441', '#a86043', '#c17953', '#ba6b49', '#975639')
        colors = [palette[0 if pt[1]<.9 else 1 if pt[1]<2 else 2 if r>.14 else
                          3 if r>.08 else 4 if r>.04 else 5] for pt,r in zip(running,radii)]
        m.tube(running, radii, colors, sides=((11,7,5) if width>.2 else (7,5,3))[lod])
        return running

    # Broken leader, then two successive replacements. Keep the low fork open.
    t = limb(None,.32, (0,-.34,0,.47), (0,.12,0,.38), (.09,.52,.06,.324),
             (.04,1.1,.10,.305),(-.27,1.91,.01,.287),(-.30,2.38,-.08,.284),
             (-.08,2.88,-.15,.269),(.14,3.52,-.12,.235),(.25,3.93,-.02,.216),
             (.75,4.52,.11,.182),(1.05,5.16,.22,.163),(.99,5.5,.3,.151),
             (.68,5.94,.37,.127),(.75,6.42,.24,.114),(1.04,6.65,.11,.097),
             (1.13,7.03,.04,.083),(1.01,7.43,.04,.055),(1.28,7.81,-.03,.03))
    if lod != 2:
        for i in range(7):
            a = i * 2*math.pi/7 + rng.uniform(-.12,.12)
            u = axis(a)
            m.tube([t[2]+u*.13, u*.35+up*.18, axis(a+.18)*.65+up*.052,
                    axis(a-.03)*rng.uniform(.92,1.43)-up*.17],
                   [.13,.139,.083,.012],'#785044',sides=6)
    # A long lower bough, drooping under its own weight then lifting back up.
    r = limb(t[7],.149,(.57,3.8,.15,.128),(1.08,3.85,.41,.117),
             (1.69,3.57,.65,.107),(2.28,3.38,.61,.09),(2.88,3.30,.86,.072),
             (3.17,3.48,.91,.059),(3.43,3.47,1.08,.054),(3.96,3.69,.99,.028))
    r1 = limb(r[4],.068,(2.43,3.56,1.09,.046),(2.47,3.48,1.59,.036),(2.81,3.68,1.92,.025))
    r2 = limb(r[5],.057,(3.12,3.62,.26,.043),(3.55,3.76,.04,.03),(3.91,3.86,-.41,.02))
    r3 = limb(r[3],.054,(1.89,3.85,.35,.045),(2.15,3.91,-.06,.029),(2.11,4.14,-.38,.019))
    # Secondary leader and two tiers spreading to the left.
    l = limb(t[6],.182,(-.55,3.35,-.1,.161),(-.96,3.46,-.19,.145),
             (-1.36,3.95,-.31,.129),(-1.73,4.26,-.27,.112),(-1.86,4.68,-.35,.105),
             (-1.79,4.91,-.32,.091),(-2.01,5.21,-.57,.076),(-2.12,5.67,-.59,.06),
             (-2.48,5.95,-.69,.028))
    l1 = limb(l[4],.094,(-2.21,4.33,-.27,.08),(-2.54,4.23,-.13,.07),
              (-3.04,4.22,.04,.054),(-3.29,4.38,.29,.046),(-3.7,4.51,.22,.029))
    l2 = limb(l1[2],.062,(-2.98,4.43,-.68,.041),(-3.33,4.81,-.92,.028))
    l3 = limb(l[6],.068,(-2.2,5.16,.13,.054),(-2.48,5.21,.53,.038),(-2.83,5.44,.86,.028))
    l4 = limb(l[7],.062,(-1.87,5.64,-.97,.052),(-1.33,5.88,-1.34,.039),(-1.23,6.17,-1.58,.024))
    b = limb(t[8],.125,(.05,4.18,-.56,.095),(.21,4.37,-1.15,.076),
             (.09,4.36,-1.74,.06),(.33,4.69,-2.14,.049),(.25,4.78,-2.68,.022))
    b1 = limb(b[3],.056,(-.42,4.61,-2.07,.037),(-.96,4.65,-2.32,.027))
    f = limb(t[9],.108,(.62,4.83,.56,.091),(.17,4.94,1.03,.075),
             (-.13,4.87,1.67,.065),(-.49,4.96,1.98,.044),(-.57,5.19,2.54,.022))
    f1 = limb(f[3],.054,(.21,5.13,2.06,.036),(.66,5.22,2.31,.025))
    h = limb(t[10],.108,(1.57,5.29,-.15,.09),(1.96,5.44,-.13,.076),
             (2.32,5.81,-.11,.056),(2.89,5.87,-.25,.04),(3.13,6.12,-.49,.026))
    h1 = limb(h[2],.074,(2.16,5.83,.29,.056),(2.03,6.16,.74,.042),(2.3,6.42,1.06,.023))
    h2 = limb(h[3],.054,(2.33,6.05,-.65,.039),(1.99,6.37,-1.24,.028))
    j = limb(t[12],.095,(.24,6.26,.28,.078),(-.16,6.32,.45,.069),
             (-.49,6.86,.27,.051),(-.94,7.02,.14,.026))
    j1 = limb(j[2],.059,(-.18,6.66,.97,.046),(-.12,6.74,1.45,.026))
    k = limb(t[13],.068,(.55,6.71,-.32,.056),(.65,7.07,-.71,.045),(.44,7.18,-1.19,.026))
    p = limb(t[15],.056,(1.49,7.12,.26,.048),(1.93,7.35,.12,.026))

    # Weathered branch stubs and partly denuded side branches.
    if lod == 0:
        for trunk,idx,angle,size in [(t,5,3.8,.55),(t,8,2.51,.76),(l,2,1.4,.72),
                                   (l1,3,2.3,.57),(r,3,1,.6),(t,10,1.4,.46),
                                   (l,5,4.6,.6),(r,5,-.9,.45),(f,2,2.4,.56)]:
            v = trunk[idx]
            mid = v+size*(axis(angle)*.55+up*.22)
            end = mid+size*(axis(angle+.28)*.46-up*.11)
            m.tube([v,mid,end],[.042,.024,.012],'#875643',sides=5)
            m.tube([mid,end+size*(axis(angle-.61)*.45-up*.23),
                    end+size*(axis(angle-.6)*.62-up*.39)],[.017,.009,.002],'#754c40',sides=4)

    crowns = [(r,1.),(r1,.81),(r2,.88),(l,1.04),(l1,.93),(l2,.77),(l3,.95),
              (l4,1.08),(b,1.1),(b1,.9),(f,1.),(f1,.79),(h,1.02),(h1,1.03),
              (h2,1.1),(j,1.07),(j1,.96),(k,1.03),(p,1.05),(t,1.14),(r3,.66)]

    for ci,(stem,size) in enumerate(crowns):
        q = stem[-1]
        rng = random.Random(int(seed)+ci*5003+37412)
        angle = math.atan2(q[2]-stem[-2][2], q[0]-stem[-2][0])
        if lod==2:
            for a in (angle, angle+2.25, angle-2.25):
                m.card('pine',q-axis(a)*.33*size,q+size*(axis(a)*1.20+up*.76),
                       size*1.72,'#e1ead5',normal=up)
            continue
        for ai in range(5):
            arm = random.Random(int(seed)+ci*15131+ai*5507)
            a = angle + ai*1.2566 + arm.uniform(-.32,.32)
            length = arm.uniform(.42,.79)*size
            mid = q+axis(a+arm.uniform(-.46,.46))*length*.52 + up*arm.uniform(.05,.23)*size
            end = q+axis(a)*length + up*(.43-length*.22+arm.uniform(-.10,.10))*size
            if lod==1:
                m.tube([q,mid],[.021*size,.009*size],'#8a5541',sides=3)
                for da,pitch,col in [(-.75,.41,'#bdcfb7'),(.8,.52,'#d4dfcb'),(.05,.82,'#f4f7e9')]:
                    d = axis(a+da)
                    m.card('pine', mid, end+size*(d*.57+up*pitch*.7),
                           size*1.05,col,normal=(up+d*.42)/math.sqrt(1+.42**2),roll=rng.uniform(-.32,.32))
                continue
            m.tube([q,mid,end],[.021*size,.014*size,.006*size],'#8a5541',sides=4)
            for bi,da in enumerate([-.98,.85,.14]):
                v = a+da+arm.uniform(-.3,.3)
                base = mid if bi==0 else end
                tip = base + size*(axis(v)*rng.uniform(.18,.34)+up*rng.uniform(.09,.24))
                m.tube([base,tip],[.008,.003],'#764e3c',sides=3)
                for n,offset in enumerate((-1.12,-.18,.97,2.91)):
                    theta = v+offset+rng.uniform(-.44,.44)
                    d = axis(theta)
                    pitch = (.49,.93,.46,1.23)[n]+rng.uniform(-.24,.24)
                    extent = size*rng.uniform(.35,.54)
                    normal = up + axis(a)*.45+d*.48
                    color = rng.choice(('#c5d2c1','#b2c5b6','#b8cdbb') if bi==0 else
                                     ('#f2f5e1','#d8e6d1','#fefad6','#e1e9d8','#cee1c9'))
                    m.card('pine',tip-up*.021,tip+extent*(d*math.cos(pitch)+up*math.sin(pitch)),
                           extent*rng.uniform(1.22,1.54),color,normal=normal/np.linalg.norm(normal),
                           roll=rng.uniform(-.65,.65))
