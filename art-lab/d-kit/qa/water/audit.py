"""Reproduce the west D bank and audit field data. Reads kit files only."""
from pathlib import Path
import csv, json, sys
import numpy as np
from scipy import ndimage as ndi

out=Path(__file__).resolve().parent
base=Path(sys.argv[1]) if len(sys.argv)>1 else out.parent/'forest/design/field'
I=json.loads((base/'routes.json').read_text())
origin=np.array(I['origin'])
cell=I['cell']
field=np.fromfile(base/'terrain.bin','<f').reshape(I['size'][::-1]).astype(float)
site=np.fromfile(base/'site.bin','u1').reshape((I['size'][1]-1)*3,(I['size'][0]-1)*3,4)
def smooth(a,b,s):
    t=np.clip((s-a)/(b-a),0,1)
    return t*t*(3-2*t)
def ground(xz):
    # src/geo/ground.gd::height() with exactly its choice of triangle.
    grid=(xz-origin)/cell
    x,z=np.moveaxis(grid.astype(int),-1,0)
    fx,fz=np.moveaxis(grid%1,-1,0)
    a,b,c,d=field[z,x],field[z,x+1],field[z+1,x],field[z+1,x+1]
    ad=np.abs(a-d)<=np.abs(b-c)
    dx=np.where(np.where(ad,fx>=fz,fx+fz<=1),b-a,d-c)
    dz=np.where(np.where(ad,fx<fz,fx+fz<=1),c-a,d-b)
    y0=np.where(~ad & (fx+fz>1),b+c-d,a)
    return y0+fx*dx+fz*dz,np.degrees(np.arctan(np.hypot(dx,dz)/cell))
def g(xz):
    uv=(xz-origin)*2-.5
    return ndi.map_coordinates(site[:,:,1],np.moveaxis(uv[...,::-1],-1,0),order=1,mode='nearest',output=float)/255
def west():
    # design/river.py, d_f1
    a=np.array(I['floors']['d_f1']['rows'])
    q=a[:,[0,2]]
    j=np.argmin(((q-[8,142])**2).sum(axis=1))
    i=np.argmin(((q-[-45,97])**2).sum(axis=1))
    t=a[i,3]-a[:,3]
    active=smooth(-4,8,t)*(1-smooth(t[j]-5,t[j]+2,t))
    v=np.gradient(q,axis=0)
    v/=np.linalg.norm(v,axis=1,keepdims=True)
    normal=np.column_stack([v[:,1],-v[:,0]])
    trail=(.91+.14*np.sin(t*.27))*active
    rows=np.arange(i-11,j+13,-1)
    s=t[rows]
    off=1.48+.38*np.sin(s*.279+.59)+.15*np.sin(s*.59)
    center=q[rows]+normal[rows]*off[:,None]
    width=1.065+.18*np.sin(.35*s)+.17*np.sin(.69*s+.72)
    assert np.abs(center-np.loadtxt(base/'west.csv',delimiter=',',skiprows=1)[:,:2]).max()<.0001
    return q[rows],normal[rows],-trail[rows],off,center,width,a[rows,4:6]
axis,N,D,W,C,widths,span=west()
trail=axis+N*D[:,None]
(out/'route.json').write_text(json.dumps(trail.tolist()))
print('Path',trail[[0,132,-1]],'G',g(trail).max(),'d_f1',span[[0,132,-1]],'slope',ground(trail)[1].max())
print('Wet',C[[0,132,-1]],'elevation over trail',(ground(C)[0]-ground(trail)[0])[[0,132,-1]])
def split(poly):
    # Height is affine on each triangle. Include endpoints, grid lines and both diagonals.
    xy=(poly-origin)/cell
    lines=np.column_stack([xy,xy[:,0]-xy[:,1],xy[:,0]+xy[:,1]])
    samples=[]
    for n,(s,t) in enumerate(zip(lines,lines[1:])):
        times={0.}
        for u,v in zip(s,t):
            for cut in range(int(np.floor(min(u,v)))+1,int(np.ceil(max(u,v)))):
                times.add((cut-u)/(v-u))
        for t in sorted(times):
            samples.append(poly[n]+(poly[n+1]-poly[n])*t)
    return np.vstack([samples,poly[-1]])
def length(line):
    return np.linalg.norm(np.diff(line,axis=0),axis=1).sum()
def report_profile(name,line):
    pts=split(np.array(line))
    y=ground(pts)[0]
    rise=y-np.minimum.accumulate(y)
    j=rise.argmax()
    i=y[:j+1].argmin()
    info=[name,len(pts),length(pts),y[0],y[-1],float(rise[j]),*pts[i],y[i],*pts[j],y[j],float(g(pts).min())]
    print(name,round(rise[j],6),pts[i],pts[j],'minG',info[-1])
    return info
def export(name,keys,rows):
    with (out/(name+'.csv')).open('w',newline='') as f:
        w=csv.writer(f)
        w.writerow(keys.split())
        for row in rows:
            w.writerow([round(float(s),6) if isinstance(s,(float,np.floating)) else s for s in row])
lines={}
for key,f in I['floors'].items():
    if f['kind']!='stream':continue
    a=np.array(f['rows'])
    q=a[:,[0,2]]
    if key=='d_f5':
        t=smooth(2,12,a[:,3])
        q[:,0]+=4.96*(1.-t)
        q[:,1]+=2.16*(1.-t)
        q=q[a[:,3]<a[-1,3]-3.2]
    if key=='d_s2':q[:,0]+=1.93*smooth(231.,243.,q[:,1])
    lines[key]=q
lines.update(west_in=[[-49.,99.61],[-47.7,99.25],C[0]],west_branch=C,
             west_join=[C[-1],[4.4,143.5],[5.3,143.8]],
             pool_out=[[-25.5,-137.3],[-22.1,-133.7],[-16.1,-130.2],[-11.8,-128],[-9,-123.3],[-5.5,-117.8],[-2,-109]],
             south_link=[[6,20],[10.95,25.9],[13.2,32],[14.5,39.4],[14,50]],
             south_out=[[3.93,246],[3.15,247.29],[2.65,248.2],[2.3,249.63],[2.,250.3]])
export('profiles','line samples length_m y_start y_end rise_m low_x low_z low_y high_x high_z high_y min_g',[report_profile(k,v) for k,v in lines.items()])
# Conservative width with 1 cm horizontal sampling, explicitly capped by d_f1 floor.
across=np.arange(-500,501)*.01
qs=axis[:,None]+N[:,None]*across[None,:,None]
h,slope=ground(qs)
wet=g(qs)>=.5
valid=(across>=-span[:,1,None])&(across<=span[:,0,None])&(slope<=40)&(~wet)
lo=np.max(np.where((across<D[:,None])&~valid,across,-5),axis=1)+.01
hi=np.min(np.where((across>D[:,None])&~valid,across,5),axis=1)-.01
dry=hi-lo
print("Dry (3, min, nearest gap to either edge)",dry[[0,132,-1]],dry.min(),min((hi-D).min(),(D-lo).min()))
print("Min width",dry.argmin(),trail[dry.argmin()])
print("Wet over path",np.count_nonzero(ground(C)[0]>ground(trail)[0]),(ground(C)[0]-ground(trail)[0]).max())
# Basic earth track width in pigment.gdshader before brush jitter (1.34 m).
def sample_channel(buf,k,xz):
    return ndi.map_coordinates(buf[:,:,k],np.moveaxis(((xz-origin)*2-.5)[...,::-1],-1,0),order=1,mode='nearest',output=float)/255
assert np.all(g(trail)<.5) and np.all(g(C)>.5)
assert np.all(hi>D) and np.all(lo<D)
visible=valid&((1.-sample_channel(site,0,qs))*4.5<=1.34)
left=np.max(np.where((across<D[:,None])&~visible,across,-5),axis=1)+.01
right=np.min(np.where((across>D[:,None])&~visible,across,5),axis=1)-.01
road=right-left
water_y=ground(C)[0]
trail_y=ground(trail)[0]
relief=water_y-trail_y
chain=np.r_[0,np.cumsum(np.linalg.norm(np.diff(C,axis=0),axis=1))]
export('sections','station chain_m axis_x axis_z normal_x normal_z wet_x wet_z wet_ground_y trail_x trail_z trail_ground_y wet_minus_trail_m dry_low_m dry_high_m dry_width_m base_track_width_m brush_half_width_m',
       [[i,chain[i],*axis[i],*N[i],*C[i],water_y[i],*trail[i],trail_y[i],relief[i],lo[i],hi[i],dry[i],road[i],widths[i]] for i in range(len(C))])
cross=[0,132,264,int(dry.argmin()),int(relief.argmax())]
export('cross','station lateral_m x z ground_y slope_deg g wet dry base_track',
       [[i,across[k],*qs[i,k],h[i,k],slope[i,k],g_i[k],int(wet[i,k]),int(valid[i,k]),int(visible[i,k])] for i in cross for g_i in [g(qs[i])] for k in range(len(across))])
print('dry and track min',dry.min(),road.min(),'tracks',road[cross])
print('Stations',cross,'width',dry[cross],'trail Y',trail_y[cross],'wet Y',water_y[cross])
print('counts',ndi.label(site[:,:,1]>=128)[1], 'anchor G',g(np.array([[-45.,97.],[8.,142.]])))
# Validate uphill advective streak displacements before and after the shader masks.
from pools import weight
wash=np.fromfile(base/'wash.bin','u1').reshape(site.shape)
measure=[]
for key,line in lines.items():
    p=split(np.array(line))
    p=(p[1:]+p[:-1])*.5
    v=np.column_stack([sample_channel(wash,i,p)-.5+.0002 for i in [0,1]])
    v=v/np.linalg.norm(v,axis=1,keepdims=True)
    rise=(ground(p+.001*v)[0]-ground(p)[0])/.001
    w=weight(p)
    before=np.count_nonzero(rise>.0001)
    after=np.count_nonzero(rise*w>.0001)
    measure.append([key,len(p),before,after,np.count_nonzero(w==0),np.count_nonzero(w<1),rise.max(),(rise*w).max()])
    assert after==0, key
export('drift','line samples adverse_before adverse_after still tapered_or_still max_grade_before max_grade_after',measure)
print('Adverse midpoint grade',np.sum([r[2] for r in measure]),'->', np.sum([r[3] for r in measure]))
for mode in ['walk','extended']:
    trace=out/(mode+'.csv')
    if not trace.exists(): continue
    a=np.loadtxt(trace,delimiter=',',skiprows=1)
    assert np.all(np.diff(a[:,1])==1)
    xz=a[:,[2,4]]
    # Per-tick centre plus 32 circumference samples for r=0.35 m.
    angle=np.linspace(0,np.pi*2,32,endpoint=False)
    pts=xz[:,None,:]+.35*np.column_stack([np.cos(angle),np.sin(angle)])
    centre=g(xz)
    hull=np.maximum(centre,g(pts).max(axis=1))
    print(mode,len(a),'center+radius wet',np.count_nonzero(centre>=.5),np.count_nonzero(hull>=.5),'max G',hull.max(),'foot y delta',np.max(np.abs(a[:,3]-a[:,7])),'height error',np.max(np.abs(ground(xz)[0]-a[:,7])))
    print(mode,'floor',np.sum(a[:,5]),'wall',np.sum(a[:,6]),'distance',length(xz),'wet start',xz[centre>=.5][0] if np.any(centre>=.5) else '-')
    assert np.all(a[:,5]==1) and np.all(a[:,6]==0)
    assert np.max(np.abs(ground(xz)[0]-a[:,7]))<.0001
    if mode=='walk':assert hull.max()<.5
