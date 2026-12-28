"""Small rock formations for Yeoul. One metre along local X, deterministic.
The generator outputs geometry only. It never reads or edits map data.
"""
import argparse
import csv
import json
import math
from pathlib import Path
import numpy as np
from scipy.spatial import ConvexHull
from scipy.spatial.transform import Rotation

SEED = 370516
TYPES = {
    # UV2 tag, broad shader category, occurrence counts, placement inset
    "talus": (1, 2, (6, 9, 13), .023),
    "gravel": (2, 1, (11, 16, 21), .008),
    "tor": (3, 0, (3, 4, 5), .048),
    "bedrock": (4, 1, (2, 3, 4), .028),
}

# x,z, major/minor diameters, exposed crest, yaw, preferred fracture tilt
# The long axis of each plate follows the local fall line obliquely.
TALUS = [
    [
        (-.187,-.055,.468,.312,.362,-.30,-.26),
        (.134,-.118,.297,.335,.207, .74,-.08),
        (-.33,.151,.208,.161,.119,.23,.19),
        (-.109,.147,.253,.164,.160,.32,-.12),
        (.143,.10,.245,.167,.095,-.37,.14),
        (.394,.154,.139,.084,.088,.48,-.14),
    ],[
        (-.374,.042,.192,.197,.159,-.28,.19),
        (-.123,-.145,.306,.214,.251,.79,-.29),
        (-.174,.136,.181,.147,.098,.88,-.08),
        (.108,.028,.315,.386,.390,-.67,.31),
        (.338,-.151,.214,.130,.092,.97,-.07),
        (.335,.046,.183,.143,.117,.69,.14),
        (.298,.228,.115,.104,.057,.59,.19),
        (.028,.24,.148,.116,.099,.46,-.17),
        (-.397,-.146,.107,.079,.087,-.53,.04),
    ],[
        (-.292,-.043,.300,.190,.173,.24,-.34),
        (-.302,.086,.173,.138,.136,-.17,-.28),
        (-.424,.215,.157,.117,.072,-.085,.14),
        (-.156,.217,.138,.122,.093,.533,.21),
        (-.086,.034,.186,.166,.142,-.834,.24),
        (-.065,-.191,.278,.219,.291,.114,-.34),
        (.125,-.128,.134,.138,.153,-.36,-.09),
        (.156,.057,.282,.229,.132,.426,-.12),
        (.084,.252,.106,.091,.054,.21,.23),
        (.324,.216,.119,.118,.092,.43,-.23),
        (.362,-.056,.191,.117,.132,-.52,.26),
        (.465,.038,.068,.073,.043,-.79,.16),
        (.334,-.233,.166,.149,.111,.571,-.18),
    ]
]

# Main and return joint planes. Each cut trims one of the resulting pieces.
# Names a and b denote the negative and positive half of the split.
FORMATIONS = {
    "tor": [
        # A leaning tower and a low, broken shoulder.
        ([(-.52,-.213),(-.319,-.317),(.301,-.278),(.50,-.18),(.43,.209),(.237,.308),(-.341,.278),(-.504,.163)],
         [("",1.,.237,-.036),("b",-.296,1.,-.033)],
         {"a":(.732,-.103,-.057),"ba":(.522,-.254,.075),"bb":(.283,.091,-.177)}, (.145,-.079)),
        # A diagonal fault between two higher masses, with a foot in front.
        ([(-.532,-.24),(-.183,-.366),(.334,-.311),(.49,-.148),(.442,.172),(.179,.304),(-.256,.295),(-.421,.187)],
         [("",-.281,1.,.077),("a",1.,.236,.008),("b",1.,.306,-.228)],
         {"aa":(.567,.225,-.113),"ab":(.748,-.082,.041),"ba":(.25,.103,.071),"bb":(.319,-.227,.012)},(-.08,.029)),
        # Lower, widely stepped outcrop.
        ([(-.565,-.105),(-.349,-.306),(.219,-.289),(.471,-.141),(.51,.21),(.25,.317),(-.114,.30),(-.478,.145)],
         [("",1.,-.192,-.168),("b",1.,-.192,.289),("ba",.207,1.,.064),("bb",.207,1.,-.072)],
         {"a":(.275,.258,-.05),"baa":(.514,.103,.071),"bab":(.32,.107,-.23),"bba":(.419,.23,-.19),"bbb":(.15,-.151,-.11)},(-.27,-.071))
    ],
    "bedrock": [
        # A broad table with a low separated toe.
        ([(-.519,.147),(-.405,-.224),(-.121,-.372),(.182,-.341),(.488,-.196),(.517,.172),(.21,.332),(-.30,.289)],
         [("",1.,-.41,.174)],{"a":(.177,-.041,-.052),"b":(.107,-.084,-.116)},(-.14,.087)),
        # Parallel weathering grooves make a low, tapering tongue.
        ([(-.566,.082),(-.47,-.162),(-.23,-.236),(.385,-.204),(.52,-.014),(.468,.085),(.089,.225),(-.361,.193)],
         [("",.154,1.,-.044),("b",1.,.374,-.19)],
         {"a":(.103,.087,-.065),"ba":(.127,-.043,-.053),"bb":(.084,-.039,-.085)},(.03,-.214)),
        # A broad descending, polygonal apron divided by two cross-joints.
        ([(-.56,-.174),(-.408,-.296),(.23,-.37),(.512,-.22),(.432,.223),(.22,.357),(-.17,.339),(-.507,.202)],
         [("",-.253,1.,.038),("a",1.,.408,-.063),("b",1.,.408,.231)],
         {"aa":(.194,-.145,-.065),"ab":(.143,.039,-.072),"ba":(.118,.042,-.109),"bb":(.082,-.034,-.083)},(.084,.173)),
    ]
}

def trim(poly,a,b,c,sgn,gap):
    """Convex polygon intersection with one open halfspace in plan."""
    n=np.array([a,b])
    def d(p): return sgn*(p@n-c)-gap*.5*np.linalg.norm(n)
    out=[]
    for i,p in enumerate(poly):
        q=poly[i-1]
        dp,dq=d(p),d(q)
        if dp*dq<0:
            out.append(q+(p-q)*(dq/(dq-dp)))
        if dp>=0:out.append(p)
    assert len(out)>=3
    return np.array(out)

def formation(kind,var,rng):
    outline,cuts,surfaces,shear=FORMATIONS[kind][var]
    plates={"":np.array(outline)}
    flat=kind=="bedrock"
    for parent,a,b,c in cuts:
        loop=plates.pop(parent)
        for hand,sgn in (("a",-1.),("b",1.)):
            plates[parent+hand]=trim(loop,a,b,c,sgn,.008 if flat else .012)
    parts=[]
    for label,poly in plates.items():
        h,sx,sz=surfaces[label]
        mid=poly.mean(axis=0)
        cloud=[]
        # Truncated corners meet the nearby joint at unequal distances.
        corners=[]
        for i,p in enumerate(poly):
            q=poly[i-1]
            r=poly[(i+1)%len(poly)]
            reach=rng.uniform(.028,.091) if not flat else rng.uniform(.033,.107)
            c1=p+(q-p)*min(.32,reach/np.linalg.norm(q-p))
            c2=p+(r-p)*min(.26,reach*.57/np.linalg.norm(r-p))
            corners.extend((c1,c2))
        burial=.087 if flat else .139
        bands=[(-.112,.87),(0.,.977),(.34,1.),(.76,.966),(.958,.878),(1.,.715)] if flat else [
            (-.13,.91),(.07,.997),(.63,.987),(.845,.937),(.978,.795),(1.,.661)]
        for idx,c in enumerate(corners):
            weather=rng.uniform(.036,.105)
            if (idx%3)==1:weather*=1.33
            for j,(rise,frac) in enumerate(bands):
                rim=frac-weather*max(0.,rise-.62)
                u,z=mid+(c-mid)*rim
                # One shear across the whole formation keeps adjacent joints aligned.
                if j==0:
                    y=-burial
                else:
                    y=h*rise+(u-mid[0])*sx+(z-mid[1])*sz
                    y+=rng.uniform(-1.,1.)*(.018 if not flat else .007)*(.38 if j==5 else 1.)
                cloud.append([u+shear[0]*y,y,z+shear[1]*y])
        parts.append((np.array(cloud),rng.uniform(.08,.97)))
    return parts

def broken(var,rng):
    parts=[]
    for i,(cx,cz,w,d,h,yaw,slant) in enumerate(TALUS[var]):
        theta=rng.uniform(-.35,.35)
        n=int(rng.integers(5,8))
        points=[]
        lean=rng.uniform(-.25,.25)
        tip=rng.uniform(-.29,.29)
        for k in range(n):
            angle=math.tau*(k+rng.uniform(-.25,.25))/n+theta
            x=math.cos(angle)*rng.uniform(.73,1.112)
            z=math.sin(angle)*rng.uniform(.84,1.174)
            corners=[(-.054,.72),(rng.uniform(.004,.033),1.),(h*(.60+slant*x+lean*z),rng.uniform(.447,.92))]
            for j,(y,scale) in enumerate(corners):
                u=x*scale+(j-1)*tip
                v=z*scale-.16*(j-1)
                points.append([.5*w*u,y,.5*d*v])
        points.extend([[w*tip,h,0.],[-w*tip*.4,h*.9,.13*d]])
        xyz=np.array(points)@Rotation.from_euler("y",yaw).as_matrix().T
        xyz+=np.array([cx,0.,cz])
        parts.append((xyz,rng.uniform(.034,.939)))
    return parts

def gravel(var,rng):
    # Ellipses in a curved bar, a broken patch and a tight crescent.
    # Reject overly close centres while varying size along the deposit.
    count=TYPES["gravel"][2][var]
    radii=np.exp(np.linspace(np.log([.128,.113,.091][var]),np.log(.035),count))
    rows=[]
    for i,r in enumerate(radii):
        for trial in range(650):
            x=rng.uniform(-.48+r,.48-r)
            if var==0:
                z=.146*math.sin(5.43*x+.28)+rng.uniform(-.108,.104)
            elif var==1:
                z=.232*math.cos(3.13*x)*rng.uniform(-1.,1.)-.034*x
            else:
                z=1.24*x*x-.13+rng.uniform(-.164,.151)
            if not any(math.hypot(x-a,z-b)<(r+radius)*.936 for a,b,radius in rows):
                rows.append((x,z,r))
                break
        else:raise ValueError("Gravel layout failed")
    parts=[]
    for i,(cx,cz,r) in enumerate(rows):
        axis=rng.uniform(.583,.90)
        yaw=rng.uniform(-1.28,1.28)
        cap=rng.uniform(.405,.80)*r+.009
        slant=rng.uniform(-.13,.13)
        n=8 if i<4 else 6
        cloud=[[0.,cap,0.],[0.,-.032,0.]]
        for k,(rise,radius) in enumerate([(-.012,.833),(.302*cap,1.),(.815*cap,.635)]):
            for j in range(n if k<2 else n-2):
                angle=math.tau*(j+.41*(k%2)+rng.uniform(-.082,.082))/(n if k<2 else n-2)
                x=math.cos(angle)*radius*r*rng.uniform(.92,1.07)
                z=math.sin(angle)*axis*radius*r*rng.uniform(.935,1.06)
                cloud.append([x,rise+x*slant+rng.uniform(-.061,.056)*cap,z])
        xyz=np.array(cloud)@Rotation.from_euler("y",yaw).as_matrix().T
        xyz+=np.array([cx,0.,cz])
        parts.append((xyz,rng.uniform(.04,.96)))
    return parts

def hull(xyz):
    h=ConvexHull(xyz)
    lookup={int(p):i for i,p in enumerate(h.vertices)}
    pts=xyz[h.vertices]
    faces=[]
    normals=np.zeros_like(pts)
    edges=set()
    for simplex,plane in zip(h.simplices,h.equations):
        f=np.array([lookup[int(v)] for v in simplex])
        a,b,c=pts[f]
        outward=plane[:3]
        # Godot front faces are clockwise.
        if np.cross(b-a,c-a)@outward>0:f=f[::-1]
        for j in range(3):
            i=int(f[j])
            k=int(f[(j+1)%3])
            l=int(f[(j+2)%3])
            u,v=pts[k]-pts[i],pts[l]-pts[i]
            w=math.atan2(np.linalg.norm(np.cross(u,v)),u@v)
            normals[i]+=outward*w
            assert (i,k) not in edges
            edges.add((i,k))
        faces.append(f.tolist())
    normals/=np.linalg.norm(normals,axis=1)[:,None]
    assert all((j,i) in edges for i,j in edges)
    assert len(pts)-len(edges)//2+len(faces)==2
    return pts,normals,np.array(faces)

def bake(kind,var):
    tag,bucket,counts,sink=TYPES[kind]
    rng=np.random.default_rng(SEED+tag*101+var*3301)
    if kind=="talus":parts=broken(var,rng)
    elif kind=="gravel":parts=gravel(var,rng)
    else:parts=formation(kind,var,rng)
    assert len(parts)==counts[var]
    allpts=np.vstack([p for p,t in parts])
    span=np.ptp(allpts,axis=0)
    centre=.5*(allpts.max(axis=0)+allpts.min(axis=0))
    centre[1]=0.
    key=kind+'_'+str(var)
    row={"id":key,"group":kind,"variant":var,"bucket":bucket,"tag":tag,"inset":sink,"points":[],"normals":[],"faces":[],"channel":[],"counts":[]}
    summaries=[]
    for k,(xyz,accent) in enumerate(parts):
        normalized=(xyz-centre)/span[0]
        pts,norm,faces=hull(normalized)
        peak=pts[:,1].max()
        assert peak>sink+.006 and pts[:,1].min()<0.
        indices=faces+len(row['points'])
        row['points'].extend(pts.tolist())
        row['normals'].extend(norm.tolist())
        row['faces'].extend(indices.reshape(-1).tolist())
        row['channel'].extend([[y/peak,-float(tag)-accent*.875] for y in pts[:,1]])
        row['counts'].append([len(pts),len(faces)])
        extent=np.ptp(pts,axis=0)
        summaries.append([key,k,tag,bucket,len(pts),len(faces),round(accent,5)]+
            list(np.round([pts[:,0].mean(),pts[:,2].mean(),extent[0],extent[2],peak,peak-sink],5)))
    return row,summaries

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("out",type=Path)
    target=parser.parse_args().out
    target.mkdir(exist_ok=True,parents=True)
    records=[]
    with (target/"parts.csv").open("w",newline="") as f:
        writer=csv.writer(f)
        writer.writerow("id part tag shader_uv_class vertices triangles tint x_mean z_mean width depth y_top exposed_at_recommended_inset".split())
        for key in TYPES:
            for variant in range(3):
                row,report=bake(key,variant)
                records.append(row)
                writer.writerows(report)
                print(row["id"],len(report),"pieces,",len(row['faces'])//3,"triangles")
    (target/"source.json").write_text(json.dumps(records,separators=(',',':'))+"\n")

if __name__=="__main__":main()
