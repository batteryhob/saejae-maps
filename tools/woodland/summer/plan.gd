extends SceneTree
## Summer stands are settled in one pass on their own terrain. The ledger contains
## final positions (no inherited A–F moves). Trees use the widest of all 3 LODs.
const Land = preload("res://src/geo/land.gd")
const Siting = preload("res://art/shared/siting.gd")
const FIT = preload("res://art/shared/grove_layout.gd")
const CELL := 10.
var site
var land
var guard
var rng := RandomNumberGenerator.new()
var roots := {}
var debris := {}
var trees := []
var young := []
var herbs := []
var stones := []
var samples := []
var assets := {}
var sizes := {}
var done := false

func _initialize():
    _run.call_deferred()

func _run():
    var arg := OS.get_cmdline_user_args()
    if arg.size()!=2 or not arg[0] in ["g","h","i"]:
        quit(2)
        return
    if change_scene_to_file("res://maps/"+arg[0]+".tscn")!=OK:
        quit(3)
        return
    await scene_changed
    if not current_scene.snapshot().playable:await current_scene.playable
    await physics_frame
    if not site or not done or trees.is_empty() or young.is_empty() or herbs.is_empty() or stones.is_empty():
        push_error("No complete summer plan")
        quit(4)
        return
    var folder:=arg[1]
    var contact=load(get_script().resource_path.get_base_dir().path_join("../placement/runtime/contact.gd"))
    var adults:={}
    for row in trees:adults[Vector2(row[1],row[2])]=true
    if contact.bake(folder.path_join("contact.res"),site.stage,assets,samples,adults)!=OK:
        quit(5)
        return
    var stats=guard.stats()
    stats.selected={"trees":trees.size(),"young":young.size(),"herbs":herbs.size(),"outcrops":stones.size()}
    for key in ["siting","edge","banks"]:
        var fp:=FileAccess.open(folder.path_join(key+".json"),FileAccess.WRITE)
        if not fp:
            quit(6)
            return
        var item
        match key:
            "siting":item={"map":site.index,"version":2,"stats":stats,"trees":trees,"stones":stones}
            "edge":item={"young":young,"herbs":herbs}
            "banks":item=_banks()
        fp.store_string(JSON.stringify(item,"",true,true)+"\n")
        fp.close()
    print("SUMMER ",site.index," ",stats)
    quit()

func _banks():
    var cuts:=[]
    for river in land.water.rivers():
        for reach in river.reaches:
            var prev:Dictionary={}
            for cut in land.water.sections(reach):
                var a:Vector3=cut.left
                var b:Vector3=cut.right
                if not prev.is_empty():
                    var steps:=ceili(maxf(a.distance_to(prev.left),b.distance_to(prev.right))/.25)
                    for i in range(1,steps):
                        var l:=a.lerp(prev.left,float(i)/steps)
                        var r:=b.lerp(prev.right,float(i)/steps)
                        cuts.append([l.x,l.z,r.x,r.z])
                cuts.append([a.x,a.z,b.x,b.z])
                prev=cut
    return cuts

func survey_instance(key:String,mesh:Mesh,pose:Transform3D,data:Color,stone:bool,crest:=false,locked:=false):
    if not assets.has(mesh):assets[mesh]=assets.size()
    samples.append([key,assets[mesh],pose,data,stone,crest,locked])

func _add(key:String,p:Vector2,s:float,angle:float,sapling:bool):
    var cell:=Vector2i((p/CELL).floor())
    if not roots.has(cell):roots[cell]=[]
    roots[cell].append([p,key,s])
    if sapling:
        young.append([key.get_slice("_",0),p.x,p.y,s,angle,int(key.get_slice("_",2))])
    else:
        trees.append([key,p.x,p.y,s,angle])

func _family(key:String)->Vector2:
    if not sizes.has(key):
        var size:=Vector2.ZERO
        for lod in 3:
            var model:="%s_%d_%s"%[key.get_slice("_",0),lod,key.get_slice("_",2)]
            size=size.max(guard._size(site._mesh(model),true))
        sizes[key]=size
    return sizes[key]

func _neighbours(p:Vector2,grid:Dictionary):
    var all:=[]
    var id:=Vector2i((p/CELL).floor())
    for y in range(-1,2):
        for x in range(-1,2):
            var key:=id+Vector2i(x,y)
            if grid.has(key):all.append_array(grid[key])
    return all

func _species(p:Vector2,here:Dictionary,slope:float)->String:
    var v:=rng.randf()
    # Long damp hollows favour broad crowns. Willows stay close to the banks.
    if not here.water.is_empty() and here.water.shore<8. and slope<.43 and v<.72:return "willow"
    var sheltered:=sin(.055*p.x+.063*p.y)+.72*cos(.11*p.x-.074*p.y)
    if slope>.49 or here.pos.y>177.:return "pine" if v<.72 else "oak"
    if slope<.34 and v<(.55 if site.index=="g" else .4):return "zelkova"
    if sheltered>.4:return "hornbeam" if v<.82 else "oak"
    if sheltered<-.6:return "pine" if v<.78 else "hornbeam"
    return "oak" if v<.78 else "pine"

func _stand(p:Vector2,here:Dictionary,slope:float,patch:float):
    var used:={}
    var near:=INF
    for other in _neighbours(p,roots):
        var dist:=p.distance_to(other[0])
        if dist<2.8:return
        if dist<9.:used[other[1]]=true
        near=minf(near,dist)
    var sapling:=near<6.4 and rng.randf()<.195
    var space:=lerpf(5.8,3.8,smoothstep(-1.,1.4,patch))
    if near<space and not sapling:return
    var first:=_species(p,here,slope)
    for k in [first,"hornbeam","pine"]:
        var v:=rng.randi_range(0,2)
        for j in 3:
            var key:="%s_0_%d"%[k,(v+j)%3]
            if used.has(key):continue
            var dims:=_family(key)
            var scale:=rng.randf_range(.43,.58) if sapling else rng.randf_range(.71,1.08)
            if k!=first:scale*=.81
            scale=minf(scale,5.92/dims.x)
            var size:=dims*scale
            # Include all three canopy shapes when testing cover, sight and camera.
            guard.checked+=1
            var reasons=land.bars(p.x,p.y,"tree",size)
            if reasons.is_empty():
                guard.accepted.tree+=1
                _add(key,p,scale,rng.randf()*TAU,sapling)
                return
            for why in reasons:guard.rejected[why]=guard.rejected.get(why,0)+1
            if reasons.has("water") or reasons.has("path") or reasons.has("wall"):return
            break

func _rocks(p:Vector2,grad:Vector2):
    # A broken tabular outcrop and its train of smaller fragments.
    var axis:=grad.angle()+rng.randf_range(-.85,.85)
    var kind:String=site.STONE[rng.randi_range(2,4)]
    for i in rng.randi_range(2,5):
        var angle:=axis+rng.randf_range(-.6,.6)
        var q:=p+Vector2.from_angle(angle)*.68*i
        if not site.bounds.grow(-1.6).has_point(q):continue
        var mask:Color=site._reserve_cell(q)
        if mask.b>.5 or mask.r>.25:continue
        var k:String=kind if not i else site.STONE[rng.randi_range(0,1)]
        var key:="%s_%d"%[k,rng.randi_range(0,2)]
        var scale:=rng.randf_range(.89,2.1) if not i else rng.randf_range(.3,.74)
        var mesh:Mesh=site._mesh(key)
        var r:float=guard._size(mesh,false).x*scale
        var free:=true
        for other in _neighbours(q,roots):
            if q.distance_to(other[0])<r+2.25*other[2]+.3:
                free=false
                break
        if not free:continue
        for stone in _neighbours(q,debris):
            if q.distance_to(stone[0])<.77*(r+stone[1]):
                free=false
                break
        if not free or guard.allow(mesh,q,scale,false)<=0.:continue
        var id:=Vector2i((q/CELL).floor())
        if not debris.has(id):debris[id]=[]
        debris[id].append([q,r])
        stones.append([key,q.x,q.y,scale,angle])

func _edge(p:Vector2):
    var shade:float=site._shelter(p,site._slope(p))
    var moist:bool=not land.water.at(p.x,p.y).is_empty()
    var kinds:=["hosta","fern","clubmat","rockfern"] if moist or shade>.3 else ["daylily","clubmat","fern"]
    var kind:String=kinds[rng.randi_range(0,kinds.size()-1)]
    var axis:=rng.randf()*TAU
    for i in rng.randi_range(3,6):
        var q:=p+Vector2.from_angle(axis+i*2.4)*sqrt(i)*.83
        if not site.bounds.grow(-1.).has_point(q):continue
        var mask:Color=site._reserve_cell(q)
        if mask.b>.5 or mask.r>.35:continue
        var grad:Vector2=site._slope(q)
        if grad.length()>.61:continue
        var key:="%s_0_%d"%[kind,rng.randi_range(0,2)]
        var mesh:Mesh=site._mesh(key)
        var scale:=rng.randf_range(.72,1.15)
        var size:Vector2=guard._size(mesh,true)*scale
        var free:=true
        for stone in _neighbours(q,debris):
            if q.distance_to(stone[0])<size.x+stone[1]+.15:free=false
        if not free or not land.bars(q.x,q.y,"low",size).is_empty():continue
        var y:float=site.ground.height(q.x,q.y)-.035-.06*grad.length()
        herbs.append([key,q.x,y,q.y,scale,rng.randf()*TAU])

func plan_sites(layer):
    site=layer
    rng.seed=site.stem_seed
    land=Land.of(site.stage)
    guard=Siting.new(land)
    for row in site.stage.data.solids:
        if row.kind!="pine":continue
        for at in row.at:
            _add("pine_0_%d"%rng.randi_range(0,2),Vector2(at[0],at[2]),row.size.y/8.5,deg_to_rad(at[3]),false)
    var cells:=[]
    var stone_sites:=[]
    var box:Rect2=site.bounds.grow(-1.6)
    var step:float=site.ground.cell
    for z in int(box.size.y/step):
        for x in int(box.size.x/step):
            var p:=box.position+Vector2(x+rng.randf(),z+rng.randf())*step
            var rise:float=land.normal(p.x,p.y).y
            if rise<.65:continue
            var mask:Color=site._reserve_cell(p)
            if mask.b>.5 or mask.r>.23:continue
            if rise>.82:cells.append(p)
            if rng.randf()<.105:stone_sites.append(p)
    for i in range(cells.size()-1,0,-1):
        var j:=rng.randi_range(0,i)
        var p= cells[i]
        cells[i]=cells[j]
        cells[j]=p
    print("PROPOSALS ",site.index," ",cells.size()," ",stone_sites.size())
    for p:Vector2 in cells:
        var patch:=sin(.087*p.x+.048*p.y)+.75*sin(.113*p.y-.051*p.x)+.43*cos(.238*p.x-.082*p.y)
        if rng.randf()>.08+.63*smoothstep(-.86,.52,patch):continue
        var here:Dictionary=land.at(p.x,p.y)
        if here.edge<1.6 or here.area & (Land.KEEP|Land.CLIFF|Land.BRINK|Land.WATER):continue
        var slope:float=site._slope(p).length()
        if slope<.70:_stand(p,here,slope,patch)
    print("STANDS ",trees.size()," ",young.size())
    for p:Vector2 in stone_sites:
        var here:Dictionary=land.at(p.x,p.y)
        if here.edge<.85 or here.area & (Land.KEEP|Land.CLIFF|Land.BRINK|Land.WATER):continue
        var grad:Vector2=site._slope(p)
        if grad.length()<.94:_rocks(p,grad)
    print("STONES ",stones.size())
    for i in range(0,cells.size(),12):_edge(cells[i])
    site.layout=FIT.new(site.index,site.clearance)
    var all:=trees.duplicate()
    for row in young:all.append(["%s_0_%d"%[row[0],row[5]],row[1],row[2],row[3],row[4]])
    site._woodland(all)
    site._outcrops(stones)
    done=true
