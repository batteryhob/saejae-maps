extends SceneTree
# The only placement is before each take. Live input, controller and camera after that.
signal advanced
const FPS:=15
const RATE:=4
const KEYS=["move_left","move_right","move_forward","move_back","look_left","look_right","look_up","look_down"]
func _initialize():
    run.call_deferred()

func after():
    advanced.emit()

func stop(reason):
    push_error(reason)
    quit(3)

func v3(a:Vector3):
    return [a.x,a.y,a.z]

func apply_stick(v:Vector2, first:int):
    var vals:=[-v.x,v.x,-v.y,v.y]
    for i in 4:
        if vals[i]>0.000001:Input.action_press(KEYS[first+i],minf(1,vals[i]))
        elif Input.is_action_pressed(KEYS[first+i]):Input.action_release(KEYS[first+i])

func turn(yaw:float,pitch:float,cam):
    var delta:=Vector2(-angle_difference(cam.yaw,yaw)*60./deg_to_rad(170.),(cam.pitch-pitch)*60./deg_to_rad(110.))
    var strength:=clampf(sqrt(delta.length()*.38),0,1)
    var control:=delta.normalized()*(.2+.8*strength) if strength>.05 else Vector2.ZERO
    apply_stick(control,4)

func run():
    var args:=OS.get_cmdline_user_args()
    var id:=args[0]
    var folder:=args[1]
    var rows=JSON.parse_string(FileAccess.get_file_as_string(args[2]))
    var mode:=args[3]
    if change_scene_to_file("res://maps/"+id+".tscn")!=OK:return stop("Scene load")
    await scene_changed
    var stage=current_scene
    if not stage.snapshot().playable:await stage.playable
    var player=stage.player
    var cam=player.camera
    var layer=stage.piece("ground").get_node_or_null("Skin/"+("Dressing" if id=="d" else "SeasonStudy"))
    if not layer or Engine.physics_ticks_per_second!=60:return stop("Art missing")
    var entry:=Vector2(player.global_position.x,player.global_position.z)
    for k in 224:await process_frame
    var choose=JSON.parse_string(FileAccess.get_file_as_string(args[4]))
    print("PRODUCTION CAMERA ",root.size," MSAA ",root.msaa_3d)
    var mannequin:Node
    for node in player.find_children("*","Node3D",true,false):
        if node.get_script()!=null and node.get_script().resource_path.ends_with("pose.gd"):
            mannequin=node
    print("POSE ",mannequin)
    for row in rows:
        var name:String=row[0]
        if not name.begins_with(id) or not choose.has(name):continue
        var distance:=100000.
        var start:=Vector2(row[1],row[2])
        var target:=Vector2(row[3],row[4])
        var line:=start.direction_to(target)
        var bearing:=atan2(-line.x,-line.y)
        var initial_yaw:=bearing+deg_to_rad(row[5])
        var duration:int=roundi(row[9]*FPS)
        var speed:=minf(1.,start.distance_to(target)/(duration/float(FPS)*4.))
        var grounded:=0
        var far:=0.
        var nearest:=100.
        var error:=0.
        var y:float=stage.ground.height(start.x,start.y) if row.size()<11 or row[10]==null else float(row[10])
        var old:=Vector3.ZERO
        var frames:=0
        var d:=Time.get_ticks_msec()
        var feet:Array=[]
        var prior:float=0.
        var link:FileAccess=FileAccess.open(folder.path_join(name+".jsonl"),FileAccess.WRITE)
        print("TAKE ",name," ",Time.get_datetime_string_from_system())
        for tick in range(-78,duration*RATE):
            await physics_frame
            if tick==-78:player.place(Transform3D(Basis(Vector3.UP,initial_yaw),Vector3(start.x,y,start.y)))
            var u:=smoothstep(.02,.95,clampf(float(tick)/(duration*RATE-1),0.,1.))
            var yaw:=lerpf(initial_yaw,bearing+deg_to_rad(row[6]),u)
            var aim:=deg_to_rad(lerpf(row[7],row[8],u))
            if tick>=-72:turn(yaw,aim,cam)
            if tick>=0:
                var local:Vector2=line.rotated(cam.yaw)
                apply_stick(local*(.2+.8*speed),0)
            await process_frame
            after.call_deferred()
            await advanced
            if mannequin:
                var phase:float=mannequin._phase
                if tick>=0 and player.is_on_floor() and ((phase>=.5 and prior<.5) or phase<prior-.5):feet.append(tick/60.)
                prior=phase
            if tick<0:continue
            if current_scene!=stage or root.get_camera_3d()!=cam or not stage.get_node("Hud").visible:return stop("Scene, game camera, MSAA or HUD changed")
            var p:Vector3=player.global_position
            var point:=Vector2(p.x,p.z)
            if tick==0:old=p
            if player.is_on_floor():grounded+=1
            far=maxf(far,old.distance_to(p))
            nearest=minf(nearest,p.distance_to(cam.global_position))
            distance=minf(distance,point.distance_to(entry))
            error=maxf(error,absf((point-start).cross(line)))
            old=p
            if tick%RATE!=RATE-1:continue
            var index:=int(tick/float(RATE))
            link.store_line(JSON.stringify([index,v3(p),v3(cam.global_position),cam.fov,rad_to_deg(cam.yaw),rad_to_deg(cam.pitch),player.is_on_floor(),point.distance_to(entry)]))
            if float(index) not in choose[name]:continue
            if index==60:_flora_probe(stage,name,index)
            if id!="d":
                print("CENSUS ",name," ",index," ",JSON.stringify([layer.last.x,layer.last.y,layer.counts.get("grass",0),layer.counts.get("azalea",0),layer.counts.get("fern",0),layer.counts.get("silver",0)]))
            if mode=="test" or (mode=="scout" and index not in [0,int(duration/2.),duration-1]):continue
            if mode=="still" and index!=int(duration/2.):continue
            var path:=folder.path_join("%s-%03d.png"%[name,index])
            if FileAccess.file_exists(path):continue
            RenderingServer.force_draw(false,1./FPS)
            var img:=root.get_texture().get_image()
            print("DRAW ",name," ",index," ",root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)," ",root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
            if img.get_size()!=root.size or img.save_png(path)!=OK:return stop("Could not save frame")
            frames+=1
            if frames%10==0:
                print("FPS ",name," frame ",index," elapsed ",(Time.get_ticks_msec()-d)*.001)
        link.close()
        var steps:=FileAccess.open(folder.path_join(name+".steps"),FileAccess.WRITE)
        steps.store_string(JSON.stringify(feet))
        steps.close()

        for key in KEYS: Input.action_release(key)
        var end:=Vector2(old.x,old.z)
        print("END ",name," ",JSON.stringify([duration,frames,snappedf(end.distance_to(start),.01),grounded,duration*RATE,snappedf(far,.001),snappedf(error,.01),snappedf(nearest,.01),snappedf(distance,.1),snappedf(end.distance_to(target),.01)]))
    quit()

func _flora_probe(stage, route, index):
    var kinds={}
    var seen={}
    var models={}
    for v in stage.find_children("*","MultiMeshInstance3D",true,false):
        var m=v.multimesh
        var k=str(v.get_meta("catalog",""))
        if k=="" or m==null or m.mesh==null or m.instance_count<=0:continue
        var species=k.get_slice("_",0)
        if species not in ["grass","silver","azalea","yellow","flower","pine","oak","fern","cherry","birch","maple","gold"]:continue
        if not kinds.has(species):kinds[species]=[0,0,0]
        var stats=kinds[species]
        stats[0]+=m.instance_count
        var g=v.global_transform
        for i in m.instance_count:
            var xf=g*m.get_instance_transform(i)
            stats[1]+=hash(xf.origin)
            stats[2]+=hash(xf)
        if species not in ["grass","silver","azalea"] or seen.has(m.mesh):continue
        seen[m.mesh]=true
        var ranges={}
        for s in m.mesh.get_surface_count():
            var a=m.mesh.surface_get_arrays(s)
            var p=a[Mesh.ARRAY_VERTEX]
            var uv=a[Mesh.ARRAY_TEX_UV]
            if uv==null:continue
            for i in p.size():
                var part=floori(uv[i].y)
                if not ranges.has(part):ranges[part]=[0,999.,-999.]
                var r=ranges[part]
                r[0]+=1
                r[1]=minf(r[1],p[i].y)
                r[2]=maxf(r[2],p[i].y)
        models[k]=ranges
    print("COVERAGE ",route," ",index," ",JSON.stringify(kinds))
    print("GEOMETRY ",route," ",index," ",JSON.stringify(models))
