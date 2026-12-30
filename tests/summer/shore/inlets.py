"""Use existing survey capture and focused probes; no new run of the game."""
from pathlib import Path
import math,json,sys,csv,hashlib
game=Path(sys.argv[1])
shore=Path(sys.argv[2])
def read(p): return json.loads(Path(p).read_text())
def xz(v):return (v[0],v[2])
def gap(a,b):return math.dist(xz(a),xz(b))
def closest(pt,a,b):
    vx,vz=b[0]-a[0],b[2]-a[2]
    t=max(0,min(1,((pt[0]-a[0])*vx+(pt[2]-a[2])*vz)/max(vx*vx+vz*vz,1.e-10)))
    d=math.hypot(pt[0]-a[0]-t*vx,pt[2]-a[2]-t*vz)
    return d,t
files={}
profiles=[]
inlets=[]
adjacent=[]
for k in 'ghi':
    data=read(f'survey-{k}.json')
    for key,value in read(shore/f'{k}.json')['sha'].items():
        digest=hashlib.sha256((game/key[6:]).read_bytes()).hexdigest()
        assert digest==value
        files[key]=value
    for f in data['falls']:
        if f['from'] not in ['g_s1','g_s8','i_s1','i_s2','i_s6']: continue
        r=data['reaches'][f['from']][-1]
        a,b,c,t=r['left'],r['right'],r['center'],f['top']
        w=gap(a,b)
        dh=abs(r['surface']-t[1])
        separation=closest(t,a,b)[0]
        along=math.sqrt(max(0,gap(c,t)**2-separation**2))
        overlap=w-along
        inlets.append((f['id'],w,separation,dh,overlap,overlap/w))
        assert dh<0.0001 and separation<0.0001
    for row in read(shore/f'{k}-profiles.json'):
        reach=row['reach']
        rows=data['reaches'][reach]
        spans=row['profile']
        p0=spans[1]
        rewet=next((p['at'] for p in spans[7:] if p.get('wet')),None)
        profiles.append((reach,row['bank'],row["flow_dot_normal"],row['arc'],p0['depth'],spans[5].get('depth',0),spans[6].get('depth',0),rewet,','.join(f"{h['id']}@{h['dist']:.3f}"for h in row['wall'])))
        for p in spans[7:]:
            if p['at'] not in (.30,.75,1.5,2.,3.):continue
            spot=p['xyz']
            best=None
            for a,b in zip(rows,rows[1:]):
                dist,t=closest(spot,a[row['bank']],b[row['bank']])
                level=a['surface']+t*(b['surface']-a['surface'])
                run=a['run']+t*(b['run']-a['run'])
                if not best or dist<best[0]:best=dist,level,run
            adjacent.append((reach,p['at'],row['up']-spot[1],best[0],best[1]-spot[1],best[2]))
def emit(name,header,rows):
    with open(name+'.csv','w') as stream:
        writer=csv.writer(stream, lineterminator=chr(10))
        writer.writerow(header.split())
        for row in rows:writer.writerow([round(x,8)if type(x)==float else x for x in row])
emit('inlets','id width_m inlet_line_gap_xz_m inlet_gap_y_m projected_overlap_m projected_overlap_fraction',inlets)
emit('profiles','reach bank flow_dot_normal arc_m depth0_m depth20_m depth25_m rewet_m wall',profiles)
emit('adjacent','reach offset_m raw_upstream_gap_m nearest_edge_m local_reference_gap_m nearest_run_m',adjacent)
rocks=read('outlet-rocks.json')
covered=[]
for r in rocks['bank']:
    for x,z,d,(top,bottom) in r['profile']:
        covered.append([r['run'],x,z,d,top[0],top[1],bottom[1],r['up']])
emit('rocks','run_m x z offset_m id highest_hit_m lowest_hit_m upstream_m',covered)
print('covered',len(covered),set(p[4]for p in covered))
print('above water at edge',min(p[6]-p[7] for p in covered if p[3]==0.))
print('above water at all',min(p[6]-p[7] for p in covered))
print('axis occluded',min(z for z,row in rocks['axis'] if row[0]),max(z for z,row in rocks['axis'] if row[0]))
files.update({str(f):hashlib.sha256((game/f).read_bytes()).hexdigest() for f in ('src/geo/solids.gd','art/shared/hydro/summer.gd','art/shared/hydro/drop.gd')})
Path('hashes.json').write_text(json.dumps(files,indent=2))
