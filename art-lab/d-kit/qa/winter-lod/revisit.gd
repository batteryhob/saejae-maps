extends SceneTree
# Target the real D map cycle. Place once, then drive the player with actions.
signal settled
var out=OS.get_cmdline_user_args()[0]
func _initialize():
    run.call_deferred()

func idle():
    settled.emit()

func walk(m,skin,x,z,yaw,cell,name):
    var p=m.player
    p.place(Transform3D(Basis(Vector3.UP,deg_to_rad(yaw)),Vector3(x,m.ground.height(x,z),z)))
    for i in range(60):await process_frame
    var prev=-1
    var sequence=[]
    for tick in range(130):
        await physics_frame
        if tick==0:Input.action_press("move_forward")
        if tick==49:
            Input.action_release("move_forward")
            Input.action_press("move_back")
        if tick==114:Input.action_release("move_back")
        await process_frame
        idle.call_deferred()
        await settled
        if root.get_camera_3d()!=p.camera or not skin.cells.has(cell):
            push_error("Scene not playable or no target")
            quit(2)
            return
        var batch=skin.cells[cell]
        var lod=batch.get_meta("lod")
        if lod!=prev:
            sequence.append(lod)
            var focus={}
            for part in batch.get_children():
                var key=str(part.get_meta("catalog",""))
                if not(key.begins_with("pine_") or key.begins_with("birch_")):continue
                var at=part.multimesh.get_instance_transform(0).origin
                var top=at+Vector3.UP*4.
                focus[key]=[str(at),str(p.camera.unproject_position(top)),p.camera.global_position.distance_to(top)]
            print("SWITCH ",JSON.stringify([name,tick,prev,lod,str(p.position),str(p.camera.global_position),str(p.camera.global_rotation_degrees),focus,p.is_on_floor()]))
            prev=lod
        if (OS.get_environment("CHECK_ALL")=="1" and tick==0) or (str(tick) in OS.get_environment("TICKS").split(",")):
            print("DRAW ",JSON.stringify([name,tick,lod,str(p.position),str(p.camera.global_position),str(p.camera.global_rotation_degrees),p.is_on_floor()]))
            RenderingServer.force_draw(false,0.0)
            var frame=root.get_texture().get_image()
            if frame.save_png(out.path_join(name+"-%03d.png"%tick))!=OK:
                quit(3)
                return
    print("CYCLE ",name," ",sequence)
    if OS.get_environment("TICKS")!="" and sequence!=[1,0,1]:
        push_error("Missing LOD transition")
        quit(4)

func run():
    change_scene_to_file("res://maps/d.tscn")
    await scene_changed
    var m=current_scene
    if not m.snapshot().playable:await m.playable
    for i in 235:await process_frame
    var skin=m.piece("d_pine1").get_node("Skin")
    m.get_node("Hud").visible=false
    if not skin.winter or skin.brush_layer.visible or skin.active_style!="light":
        push_error("Expected D winter light with screen layer off")
        quit(5)
        return
    var candidates=[[-15.,30.85,0.,-2,1,"grove"],[-14.,-29.15,0.,-2,-5,"ridge"],[-16.,.85,0.,-2,-2,"bank"],[-15.,10.85,0.,-2,-1,"fall"],[25.,30.85,0.,2,1,"birch"]]
    for v in candidates:
        if OS.get_environment("PICK")!="" and OS.get_environment("PICK")!=v[5]:continue
        await walk(m,skin,v[0],v[1],v[2],Vector2i(v[3],v[4]),v[5])
    quit()
