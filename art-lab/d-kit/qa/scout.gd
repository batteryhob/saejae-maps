extends SceneTree
signal after_idle
var path=OS.get_environment("OUT")
var size=Vector2i(int(OS.get_environment("WIDTH")),int(OS.get_environment("WIDTH"))*9/16)
func _initialize():
    root.set_deferred("size",size)
    run.call_deferred()

func idle():
    after_idle.emit()

func run():
    var rows=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("SAMPLES")))
    change_scene_to_file("res://maps/d.tscn")
    await scene_changed
    var m=current_scene
    if not m.snapshot().playable: await m.playable
    var p=m.player
    for i in 235: await process_frame
    for r in rows:
        var x=float(r[1])
        var z=float(r[2])
        var y=m.ground.height(x,z) if r.size()<6 else float(r[5])
        var direction="look_up" if r[4]>0 else "look_down"
        for tick in range(1,84):
            await physics_frame
            if tick==1:p.place(Transform3D(Basis(Vector3.UP,deg_to_rad(r[3])),Vector3(x,y,z)))
            if tick==6 and r[4]!=0:Input.action_press(direction,0.55)
            if tick==6+abs(r[4]) and r[4]!=0:Input.action_release(direction)
            await process_frame
        idle.call_deferred()
        await after_idle
        if p.camera!=root.get_camera_3d() or not m.get_node("Hud").visible:
            quit(2)
            return
        var art=m.piece("d_pine1").get_node_or_null("Skin")
        var painted=art!=null and art.has_method("plant_rows")
        var brush_on=bool(art.brush_layer.visible) if painted else false
        print("QUALITY ",JSON.stringify({"id":r[0],"msaa":int(root.msaa_3d),"post_aa":int(root.screen_space_aa),"scale":root.scaling_3d_scale,"brush":brush_on,"ink":art.ink_layer if painted else false,"eco":art.eco_layer if painted else false,"fov":p.camera.fov}))
        if root.msaa_3d!=Viewport.MSAA_4X or brush_on:
            push_error("Map AA or brush changed")
            quit(4)
            return
        RenderingServer.force_draw(false,0.0)
        var img=root.get_texture().get_image()
        if img.get_size()!=size or img.save_png(path.path_join(str(r[0])+".png"))!=OK:
            quit(3)
            return
        var skin=m.piece("d_pine1").get_node_or_null("Skin")
        if skin and skin.has_method("plant_rows"):census(skin.scenery,p.global_position,r[0])
        print("VIEW ",JSON.stringify({"row":r,"player":str(p.global_position),"floor":p.is_on_floor(),"state":p.snapshot().state,"cam":str(p.camera.global_position),"rot":str(p.camera.global_rotation_degrees)}))
    quit()

func census(grove,actor,id):
    var near={}
    var active={}
    for obj in grove.find_children("*","Node3D",true,false):
        if not obj.has_meta("catalog") or not obj.is_visible_in_tree():continue
        var mm=obj.multimesh if obj is MultiMeshInstance3D else null
        var key=str(obj.get_meta("catalog")).get_slice("_",0)
        var qty=mm.instance_count if mm else 1
        var xf=obj.global_transform
        active[key]=active.get(key,0)+qty
        for i in qty:
            var pos=xf*mm.get_instance_transform(i).origin if mm else xf.origin
            if pos.distance_squared_to(actor)<=18.*18.:
                near[key]=near.get(key,0)+1
    print("CENSUS ",JSON.stringify({"id":id,"near":near,"active":active}))
