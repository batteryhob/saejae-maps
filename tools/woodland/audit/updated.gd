extends SceneTree
const Grid=preload("res://art/shared/stream_grid.gd")
const SKIP=["slab","stream","shard","gravel","bedrock","talus","tor"]
# Run with godot --headless --path /path/to/project --script /path/to/updated.gd.
# The trace records actual horizontal character locations from 14 review shots.
# Count the terrain trees in range, including those outside the camera frustum.
var walks=JSON.parse_string(FileAccess.get_file_as_string(get_script().resource_path.get_base_dir().path_join("walk_xz.json")))
var old_swaps=0
var old_min=INF
var new_swaps=0
var new_min=INF
var old_peak=0
var new_peak=0
var old_changed=0
var new_changed=0
var max_arrive=0.
var min_retreat=INF
var max_retreat=0.
var old_near=0
var new_near=0
var frames=0
var time=0
func _initialize():
    run.call_deferred()

func empty(_batch,_models):
    pass

func expect(value,tag):
    if not value:
        push_error(str(tag))
        quit(1)
        assert(false)

func walk(key:String):
    var m=key.left(1)
    var ledger=JSON.parse_string(FileAccess.get_file_as_string("res://art/d/site/ledger.json" if m=="d" else "res://art/"+m+"/siting.json"))
    var rows=[]
    if m=="d":
        for vals in ledger.values():
            for r in vals:
                if not r[0] in SKIP:rows.append(r)
    else:rows=ledger.trees
    var edge=JSON.parse_string(FileAccess.get_file_as_string("res://art/shared/edge/"+m+".json"))
    rows.append_array(edge.young)
    var plan=preload("res://art/shared/grove_layout.gd").new(m,preload("res://art/shared/clearance.gd").new(m))
    expect(not plan.moves.is_empty(), "Missing plan "+m)
    var initial=Vector2(walks[key][0][0],walks[key][0][1])
    var points={}
    for r in rows:
        var p=plan.foot(Vector2(r[1],r[2]))
        if p.distance_to(initial)>85.:continue
        var id=Vector2i((p/10.).floor())
        if not points.has(id):points[id]={"pine_0_1":[]}
        points[id].pine_0_1.append(Transform3D(Basis.IDENTITY,Vector3(p.x,0.,p.y)))
    var center=Vector2i(99999,99999)
    var forest=Grid.new()
    var host=Node3D.new()
    var previous={}
    var before=0
    var after=0
    var first_old=INF
    var first_new=INF
    var old_close=0
    var new_close=0
    var count=0
    for state in walks[key]:
        var at=Vector2(state[0],state[1])
        center=Grid.center(at,center)
        var start=Time.get_ticks_usec()
        forest.stream_trees(at,center,points,host,empty)
        time+=Time.get_ticks_usec()-start
        frames+=1
        var flips=0
        var baseline=0
        var nold=0
        var nnew=0
        for id in points:
            var i=0
            for t in points[id].pine_0_1:
                var p=Vector2(t.origin.x,t.origin.z)
                var d=at.distance_to(p)
                var old=Grid.surface_lod(id,center)
                var lod=forest.cells[id].get_meta("lod")[i] if forest.cells.has(id) else 2
                i+=1
                expect(lod==0 or d>27.49,[key,p,"too near",lod,d])
                expect(lod!=0 or d<36.51,[key,p,"too far",lod,d])
                expect(lod!=2 or d>43.49,[key,p,"too coarse",lod,d])
                expect(lod==2 or d<52.51,[key,p,"too fine",lod,d])
                if previous.has(p):
                    if previous[p][0]!=old:
                        baseline+=1
                        if old==0:
                            before+=1
                            first_old=minf(first_old,d)
                            old_min=minf(old_min,d)
                    if previous[p][1]!=lod:
                        flips+=1
                        if lod==0:
                            after+=1
                            first_new=minf(first_new,d)
                            new_min=minf(new_min,d)
                            max_arrive=maxf(max_arrive,d)
                        if previous[p][1]==0:
                            min_retreat=minf(min_retreat,d)
                            max_retreat=maxf(max_retreat,d)
                previous[p]=[old,lod]
                if old==0:nold+=1
                if lod==0:nnew+=1
        count+=1
        old_near+=nold
        new_near+=nnew
        old_close+=nold
        new_close+=nnew
        old_changed+=baseline
        new_changed+=flips
        new_peak=maxi(flips,new_peak)
        old_peak=maxi(baseline,old_peak)
    old_swaps+=before
    new_swaps+=after
    print(key," promotion ",before,"→",after," min ",snapped(first_old,.1),"→",snapped(first_new,.1)," mean near ",snapped(old_close/float(count),.1),"→",snapped(new_close/float(count),.1))
    host.free()

func run():
    for key in walks:walk(key)
    expect(frames==1680,"trace missing positions")
    expect(new_peak<old_peak,"multi-tree jumps too large")
    expect(new_min>27.49 and max_arrive<=32.01,"near tier arrival band")
    expect(min_retreat>=31.99 and max_retreat<36.51,"near tier release band")
    print("ALL frames ",frames," near approaches old/new ",old_swaps," ",new_swaps," nearest old/new ",old_min," ",new_min," latest ",max_arrive," retreat ",min_retreat,"..",max_retreat)
    print("tier flips peak ",old_peak,"→",new_peak," total ",old_changed,"→",new_changed," mean near ",float(old_near)/frames,"→",float(new_near)/frames," measured updates us/frame (excluding mesh build) ",float(time)/frames)
    quit()
