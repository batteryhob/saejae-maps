extends SceneTree
# Headless check of decorative d_w1 cap placement against actual D colliders.
const Bank = preload("res://art/d/fall/bank.gd")
const STONE_NAMES=["slab","stream","shard"]
func _initialize():
    run.call_deferred()

func run():
    var out=OS.get_environment("D_BANK_AUDIT")
    assert(out!="" and DirAccess.dir_exists_absolute(out))
    if change_scene_to_file("res://maps/d.tscn")!=OK:
        quit(1)
        return
    await scene_changed
    var m=current_scene
    if not m.snapshot().playable:await m.playable
    for i in 12:await physics_frame
    var field=m.piece("d_pine1").get_node("Skin")
    var state=m.get_world_3d().direct_space_state
    source_measure(field,state,m,out)
    var f=FileAccess.open(out.path_join("cap.csv"),FileAccess.WRITE)
    f.store_csv_line(PackedStringArray(["season","asset","n","x","y","z","u","v","scale_x","scale_y","top_y","buried","normal_y","near_lip_actor","outside_east_climb","outside_west_climb","min_u","max_u","min_lip_m"]))
    for s in ["summer","spring","autumn","winter"]:
        field.season=s
        field.autumn=s=="autumn"
        field.winter=s=="winter"
        var rows={}
        Bank.fill(field,rows,state)
        var summary={}
        var nearest=INF
        var nearest_vertex=INF
        var min_u=INF
        var max_u=-INF
        var outside=0
        var max_exposed=0.
        var max_width=0.
        var nearest_green=INF
        var n=0
        var rocks=0
        for key in rows:
            var i=0
            var fam=key.get_slice("_",0)
            var mesh=field.resource(key)
            assert(mesh is Mesh)
            var bound=mesh.get_aabb()
            for xf in rows[key]:
                i+=1
                n+=1
                var p=xf.origin
                var uv=Vector2((p-Bank.ORIGIN).dot(Bank.TAN),(p-Bank.ORIGIN).dot(Bank.OUT))
                var hit=Bank.contact(state,uv.x,uv.y)
                assert(not hit.is_empty() and hit.normal.y>=.70)
                var extent=xf*bound
                var burial=hit.position.y-p.y
                var actor=uv.distance_to(Vector2(20.78558,-.66788))
                var projection=Vector2(uv.x-20.78558,uv.y+.66788).normalized()
                var lo=INF
                var hi=-INF
                var sep=INF
                var height=-INF
                for j in mesh.get_surface_count():
                    for vert in mesh.surface_get_arrays(j)[Mesh.ARRAY_VERTEX]:
                        var v=xf*vert
                        var vu=(v-Bank.ORIGIN).dot(Bank.TAN)
                        var vv=(v-Bank.ORIGIN).dot(Bank.OUT)
                        sep=minf(sep,projection.dot(Vector2(vu-20.78558,vv+.66788)))
                        lo=minf(lo,vu)
                        hi=maxf(hi,vu)
                        height=maxf(height,v.y-hit.position.y)
                nearest_vertex=minf(nearest_vertex,sep)
                min_u=minf(min_u,lo)
                max_u=maxf(max_u,hi)
                var east=hi<23.3
                var west=lo>9.3
                if east and west:outside+=1
                if fam in STONE_NAMES:
                    rocks+=1
                    max_exposed=maxf(max_exposed,height)
                    nearest=minf(nearest,actor)
                    max_width=maxf(max_width,xf.basis.get_scale().x)
                else:
                    nearest_green=minf(nearest_green,actor)
                f.store_csv_line(PackedStringArray([s,key,str(i),str(p.x),str(p.y),str(p.z),str(uv.x),str(uv.y),str(xf.basis.get_scale().x),str(xf.basis.get_scale().y),str(extent.end.y),str(burial),str(hit.normal.y),str(actor),str(east),str(west),str(lo),str(hi),str(sep)]))
                summary[fam]=summary.get(fam,0)+1
        print("CAP PROJECTION ",s," min_lip_vertex_projection ",nearest_vertex," u [",min_u,",",max_u,"] outside ",outside,"/",n)
        print("D WATER AUDIT ",s," ",JSON.stringify(summary)," stone rows ",rocks," plant rows ",n-rocks," min_stone_lip_axis ",nearest," min_plant_lip_axis ",nearest_green," max_stone_vertex_above_centre ",max_exposed," max_width ",max_width)
    f.close()
    quit(0)

# Measure 47 cross sections of the modelled runnel against D collision.
# Excludes intentionally buried banks and the downstream spray particles.
func source_measure(field,state,m,out):
    var outlet=field.water_fx.get_node("YeoulRunnel")
    var points=outlet.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    var f=FileAccess.open(out.path_join("source.csv"),FileAccess.WRITE)
    f.store_csv_line(PackedStringArray(["row","u_center","v","y_center","collision_y","clear_m","visible_samples","lower_amplitude_visible_samples"]))
    var head=-1
    var breaks=[]
    var clearance=INF
    var centre_depth=0.
    var brim=Vector2(INF,-INF)
    var crest=0.
    for j in 47:
        var clear=0
        var firm=0
        var mid=[]
        for i in 33:
            var p=points[j*33+i]
            var u=(p-Bank.ORIGIN).dot(Bank.TAN)
            var v=(p-Bank.ORIGIN).dot(Bank.OUT)
            var hit=Bank.contact(state,u,v)
            if hit.is_empty():continue
            var delta=p.y-hit.position.y
            clear+=int(delta>0.)
            firm+=int(delta>.018*.83)
            if i==16:
                mid=[j,u,v,p.y,hit.position.y,delta]
                if head<0 and delta>.018*.83:head=j
                if head>=0:
                    if delta<=.018*.83:breaks.append(j)
                    clearance=minf(clearance,delta)
                centre_depth=maxf(centre_depth,delta)
            if j==46:
                brim.x=minf(brim.x,u)
                brim.y=maxf(brim.y,u)
                crest=p.y
        mid.append_array([clear,firm])
        f.store_csv_line(PackedStringArray(mid.map(func(x):return str(x))))
    f.close()
    print("SOURCE first visible row ",head," interruptions ",breaks," min centre m ",clearance," max centre m ",centre_depth," u ",brim)
    var falls=field.water_fx.get_node("YeoulFalls")
    var array=falls.mesh.surface_get_arrays(0)
    var verts=array[Mesh.ARRAY_VERTEX]
    var uv=array[Mesh.ARRAY_TEX_UV]
    var intervals=[]
    var a=0.
    var step_y=0.
    var wet=0
    var toe=0
    var sub=INF
    for i in verts.size():
        var p=verts[i]
        if uv[i].y==0.:
            var u=(p-Bank.ORIGIN).dot(Bank.TAN)
            step_y=maxf(step_y,absf(p.y-crest))
            if uv[i].x==0.:a=u
            if uv[i].x==1.:intervals.append(Vector2(a,u))
        if uv[i].y==1.:
            var burial=m.ground.height(p.x,p.z)-p.y
            toe+=1
            if burial>0:wet+=1
            sub=minf(sub,burial)
    intervals.sort_custom(func(x,y):return x.x<y.x)
    var front=brim.x
    var gap=0.
    for pair in intervals:
        gap=maxf(gap,pair.x-front)
        front=maxf(front,pair.y)
    gap=maxf(gap,brim.y-front)
    print("OUTLET ribbons ",intervals.size()," top y offset ",step_y," max uncovered u m ",gap," immersed toe vertices ",wet,"/",toe," min toe burial ",sub)
