"""D ledger root-tip audit. Read-only except an explicit --out directory."""
import argparse, ast, csv, gzip, json, math
from collections import Counter, defaultdict
from pathlib import Path
import numpy as np

HERE = Path(__file__).resolve().parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--kit', type=Path, default=HERE.parents[1])
parser.add_argument('--native', type=Path, default=HERE/'reference/native.csv', help='Godot result from native.gd')
parser.add_argument('--tracks', type=Path, help='directory of six original capture CSVs')
parser.add_argument('--out', type=Path, help='write details to a new directory')
args = parser.parse_args()
kit = args.kit
from root_shapes import model, root_axes, load_models, gdscript
from fit import root_mesh, place, vertices
load_models(kit)

field = kit/'design/field'
info = json.loads((field/'routes.json').read_text())
terrain = np.fromfile(field/'terrain.bin', '<f4').reshape(info['size'][::-1])
site = kit/'patch/art/d/site'
ledger = json.loads((site/'ledger.json').read_text())
overrides = json.loads((site/'silhouettes.json').read_text())
silhouettes = {(x,z):(form,yaw,profile) for x,z,form,yaw,profile in overrides}
assert len(silhouettes)==len(overrides), 'duplicate silhouette assignment'
assert all(form in (0,1,2) and profile in (0,1,2) and math.isfinite(yaw)
           for form,yaw,profile in silhouettes.values())
tree_sites = {(row[1],row[2]) for batch in ledger.values() for row in batch
              if row[0] in ('oak','deciduous','pine','zelkova','hornbeam','birch','willow')}
assert set(silhouettes)<=tree_sites, 'silhouette without a ledger tree'
SEASONS = dict(crest='autumn', shelf='autumn', snow='winter', bend='spring',
               streamside='summer', falls='summer')
WARNING = .10  # QA triage policy, metres, not a visibility threshold
MOVES = [
    ('falls', 'zelkova', 3.75, -62.25, 1.893, -8.25, -60.75),
    ('streamside', 'zelkova', 29.25, -11.25, 1.43, 10.75, -14.75),
    ('shelf', 'oak', 98.25, 14.75, 2.357, 107.25, 27.75),
]

def height(x, z):
    # src/geo/ground.gd height(): select the smaller of the two diagonal rises.
    gx = (x-info['origin'][0])/info['cell']
    gz = (z-info['origin'][1])/info['cell']
    ix, iz = np.floor(gx).astype(int), np.floor(gz).astype(int)
    valid = (gx>=0)&(gx<=terrain.shape[1]-1)&(gz>=0)&(gz<=terrain.shape[0]-1)
    ix = np.clip(ix,0,terrain.shape[1]-2)
    iz = np.clip(iz,0,terrain.shape[0]-2)
    u, v = gx-ix, gz-iz
    a, b = terrain[iz,ix], terrain[iz,ix+1]
    c, d = terrain[iz+1,ix], terrain[iz+1,ix+1]
    h = np.where(abs(a-d)<=abs(b-c),
        np.where(u>=v, a+(b-a)*u+(d-b)*v, a+(d-c)*u+(c-a)*v),
        np.where(u+v<=1, a+(b-a)*u+(c-a)*v, d+(c-d)*(1-u)+(b-d)*(1-v)))

    return np.where(valid,h,np.nan)

def base(x, z):
    h = height(x,z)
    return h-.078-min(.55,.54*(abs(h-height(x+.29,z))+abs(h-height(x,z+.29))))

def species(row, season):
    # Mirror D field.gd stand() for the four eligible ledger groups.
    kind,x,z,_,_,variant = row
    if kind in ('zelkova','pine'): return kind
    assert kind in ('oak','deciduous')
    patch = math.sin(.127*x+.067*z)+math.cos(.083*z-.038*x)
    if kind=='deciduous':
        if season=='winter': return 'birch'
        if season=='spring': return 'cherry'
        if season=='autumn': return 'maple' if patch<.48 else 'gold'
        return 'oak'
    if season=='winter': return 'pine'
    if season=='spring' and patch>.78: return 'cherry'
    if season=='autumn' and not (abs(x-37)<4.5 and -341<z<-337):
        if patch>.37 or variant==1: return 'gold' if patch>.94 else 'maple'
    return 'oak'

def resolved(original,season):
    # Evaluate stand() first. The original form also determines the autumn
    # species of an oak. Only the rendered form and yaw change after that.
    kind,x,z,size,yaw,form = original
    name = species(original,season)
    form,yaw,profile = silhouettes.get((x,z),(form,yaw,0))
    return name, [kind,x,z,size,yaw,form], profile

def probe(row, name):
    _, x,z,s,yaw,form = row
    b = base(x,z)
    c, sn = math.cos(yaw), math.sin(yaw)
    pos = root_axes(name,form) @ np.array([[c,0,-sn],[0,1,0],[sn,0,c]]) * s + [x,b,z]
    tips = pos[:,1,:]
    gap = tips[:,1]-height(tips[:,0],tips[:,2])
    return float(b), pos, gap

def read_tracks():
    tracks = defaultdict(list)
    if args.tracks:
        for name in SEASONS:
            with (args.tracks/(name+'.csv')).open(newline='') as f:
                tracks[name] = list(csv.DictReader(f))
    else:
        with gzip.open(HERE/'tracks.csv.gz','rt',newline='') as f:
            for row in csv.DictReader(f): tracks[row['track']].append(row)
    for name in SEASONS:
        rows = tracks[name]
        assert rows, name
        frames = np.asarray([int(r['frame']) for r in rows])
        assert np.all(np.diff(frames)==1)
        eye,actor,angles = [np.array([ast.literal_eval(r[k]) for r in rows])
                          for k in ('eye_xyz','actor_xyz','eye_angles_deg')]
        pitch,yaw,roll = np.deg2rad(angles.T)
        assert np.max(abs(roll))<.001
        cp,sp,cy,sy = np.cos(pitch),np.sin(pitch),np.cos(yaw),np.sin(yaw)
        axes = np.stack((np.c_[cy,roll,-sy], np.c_[sy*sp,cp,cy*sp], np.c_[-sy*cp,sp,-cy*cp]),1)
        yield name, (frames,eye,actor,axes)

def project(point, eye, axes, fov):
    camera = np.einsum('fij,fj->fi',axes,point-eye)
    depth = camera[:,2]
    px = 360./math.tan(math.radians(fov/2))/np.maximum(.08,depth)
    u,v = 640+camera[:,0]*px, 360-camera[:,1]*px
    return np.c_[u,v], (depth>.08)&(u>=0)&(u<1280)&(v>=0)&(v<720)

def clear_terrain(eye, tip):
    # Test the height mesh only. Scenery, actor, bridge decks etc. may mask
    # a candidate. A projected tip is never labelled a confirmed visual defect.
    n = max(2,math.ceil(np.max(np.linalg.norm(eye-tip,axis=1))/.10))
    q = eye[:,None,:]+np.linspace(0.,1.,n+1)[None,:,None]*(tip-eye[:,None,:])
    return (q[:,:,1]>=height(q[:,:,0],q[:,:,2])-.001).all(1)

def check_view(track, data, row, name, segments, gaps):
    frames,eye,actor,axes = data
    k,x,z,_,_,form = row
    tile_d = np.floor(actor[:,[0,2]]/10)-[x//10,z//10]
    active = (tile_d**2).sum(1)<=9
    if not active.any(): return
    for i in np.flatnonzero(gaps>WARNING):
        shoulder,tip = segments[i]
        uv,screen = project(tip,eye,axes,65)
        _,wide = project(tip,eye,axes,72)
        indices = np.flatnonzero(active & wide)
        if not len(indices): continue
        indices = indices[clear_terrain(eye[indices],tip)]
        if not len(indices): continue
        regular = indices[screen[indices]]
        select = regular if len(regular) else indices
        f = select[np.argmin(np.linalg.norm(eye[select]-tip,axis=1))]
        fov = 65 if len(regular) else 72
        if fov==72: uv,_ = project(tip,eye,axes,72)
        shoulder_uv,also = project(shoulder,eye,axes,fov)
        length = np.linalg.norm(shoulder_uv[f]-uv[f]) if also[f] else None
        yield [track,k,x,z,form,name,i,round(gaps[i],4),len(regular),len(indices),
               frames[f],fov,*uv[f].round(1),round(np.linalg.norm(eye[f]-tip),3),
               round(length,2) if length is not None else '']

def crown_radius(name, form, scale):
    # Upper bound on horizontal displacement including wind=1, COLOR.b<=1.
    high = 0.
    for lod in range(3):
        m,_ = model(name,form,lod,True)
        if name=='zelkova':
            wood,leaf = m.wood.vertices,m.leaves.vertices
            c,k = .021,.006
        else:
            wood,leaf = m.wood.pos,m.leaf.pos
            c,k = .032,.007
        for points,sway in ((wood,False),(leaf,True)):
            p = np.asarray(points)
            r = np.linalg.norm(p[:,[0,2]],axis=1)
            if sway: r += abs(c+k*p[:,1])*math.hypot(1.46,.35)
            high = max(high,r.max()*scale)
    return high

def moves(tracks):
    for track,k,ox,oz,yaw,x,z in MOVES:
        [row] = [r for r in ledger[f'{int(x//10)},{int(z//10)}'] if r[:3]==[k,x,z]]
        name, rendered, profile = resolved(row,SEASONS[track])
        assert rendered==row and profile==0, ('moved tree must stay pinned',track,row)
        orig = [k,ox,oz,row[3],yaw,row[5]]
        assert name==species(orig,SEASONS[track])
        before,_,old_gap = probe(orig,name)
        after,_,new_gap = probe(row,name)
        frames,eye,actor,_ = tracks[track]
        eye,actor = eye[:,[0,2]],actor[:,[0,2]]
        d = actor-eye
        t = np.clip((([x,z]-eye)*d).sum(1)/(d*d).sum(1),0.,1.)
        nearest = np.linalg.norm(eye+d*t[:,None]-[x,z],axis=1).min()
        radius = crown_radius(name,row[5],row[3])
        # Every interpolated point between sampled poses is within half the
        # maximum step of one endpoint, also for the reverse sweep.
        step = max(np.linalg.norm(np.diff(a,axis=0),axis=1).max() for a in (eye,actor))
        margin = nearest-radius-step*.5-1.5
        assert margin>0 and new_gap.max()<0
        yield [track,k,ox,oz,round(before,5),x,z,round(after,5),row[4],row[5],
               len(new_gap),round(old_gap.max(),4),round(new_gap.max(),4),
               len(frames),round(nearest,4),round(radius,4),round(margin,4)]

def write_csv(name, header, rows):
    if args.out:
        with (args.out/(name+'.csv')).open('w',newline='') as f:
            writer = csv.writer(f)
            writer.writerow(header.split())
            writer.writerows(rows)

def quality_gate():
    # Keep sampling code, vertex mask and model geometry in sync.
    field_source = (kit/'patch/art/d/field.gd').read_text()
    assert gdscript().strip() in field_source, "regenerate ROOT_ENDS with root_shapes.py"
    for path in ('looks/light/wood.gdshader','mountain/weathered.gdshader'):
        shader = (kit/'patch/art/d'/path).read_text().replace(' ','')
        limit = '.86' if 'weathered' in path else '.78'
        for token in ('INSTANCE_CUSTOM.b>.5','VERTEX.y<.43','COLOR.g<'+limit,
                      'smoothstep(.15,.43,VERTEX.y)','smoothstep(-.19,.175,VERTEX.y)'):
            assert token in shader, (path,token)
    with args.native.open(newline='') as f:
        rows = list(csv.DictReader(f))
    by_key = {(r['season'],r['ledger'],float(r['x']),float(r['z'])):r for r in rows}
    keys = [(season,*row[:3]) for batch in ledger.values() for row in batch
            if row[0] in ('deciduous','oak','zelkova','pine')
            for season in ('summer','spring','autumn','winter')
            if species(row,season)!='birch']
    assert len(rows)==len(keys)==len(by_key) and set(keys)==set(by_key)
    for name in ('oak','zelkova','cherry','maple','gold','pine'):
        for form in range(3):
            for lod in (0,1): root_mesh(name,form,lod)
    for season in ('summer','spring','autumn','winter'):
        sample = [r for r in rows if r['season']==season]
        print('Godot',season,len(sample),'trees,',sum(int(r['ring_vertices']) for r in sample),
              'terminal mesh vertices, max gap',max(max(float(r[k]) for k in ('after_m','near_ring_m','mid_ring_m')) for r in sample))
    assert max(max(float(r[k]) for k in ('after_m','near_ring_m','mid_ring_m')) for r in rows)<0.
    return by_key

def check_fit(row,name,b,segments,gaps,ref):
    if np.isnan(gaps).any():
        return False  # native.gd checks these with the full map solver
    scale,drop,h,ng,out = place(row,b,segments,height)
    expected = [float(ref[key]) for key in ('before_m','reach','drop_m','after_m')]
    actual = [gaps.max(),scale,drop,h.max()]
    assert np.max(np.abs(np.array(actual)-expected))<.001, (row,name,actual,expected)
    for key,(max_y,omitted,above) in zip(('near_ring_m','mid_ring_m'),vertices(row,name,b,height,scale,drop)):
        if omitted: return False
        assert above==0 and abs(max_y-float(ref[key]))<.001, (row,key,max_y)
    return True

def main():
    if args.out: args.out.mkdir(parents=True,exist_ok=False)
    tracks = dict(read_tracks())
    native = quality_gate()
    cross_checked,unique = 0,0
    views = []
    for group in ledger.values():
        for original in group:
            k,x,z = original[:3]
            if k not in ('oak','zelkova','deciduous','pine'): continue
            checked = {}
            for season in ('summer','spring','autumn','winter'):
                name,row,_ = resolved(original,season)
                if name=='birch': continue
                form = row[5]
                ref = native[season,k,x,z]
                assert ref['shape']==f'{name}_{form}', (season,original,row,ref['shape'])
                if name not in checked:
                    b,segments,gaps = probe(row,name)
                    unique += 1
                    cross_checked += check_fit(row,name,b,segments,gaps,ref)
                    checked[name] = (segments,gaps)
                else:
                    segments,gaps = checked[name]
                if np.nanmax(gaps)>WARNING:
                    for track,data in tracks.items():
                        if SEASONS[track]==season:
                            for hit in check_view(track,data,row,name,segments,gaps):
                                views.append(hit+[round(float(ref['after_m']),5)])
    print('Silhouette overrides in D',len(overrides),'across all tree families')
    print('Independent mesh and terrain cross-check',cross_checked,'within grid,',
          unique-cross_checked,'tree/model pairs checked only by Godot at map edge')
    travel = list(moves(tracks))
    for entry in travel: print(*entry)
    print('projected root candidates by track',dict(Counter(r[0] for r in views)))
    write_csv('views','track ledger x z form model tip raw_gap_m frames_65 frames_72 nearest_frame fov px py range_m last_segment_px fitted_tree_max_gap_m',views)
    write_csv('moves','track family old_x old_z old_base_y x z base_y yaw form tips old_max_gap_m max_gap_m frames min_line_m radius_m margin_m',travel)

if __name__=='__main__': main()
