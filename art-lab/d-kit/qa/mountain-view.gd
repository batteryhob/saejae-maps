extends SceneTree
# Fixed camera and state. Four GPU variants for art attribution.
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
        var skin=m.piece("d_pine1").get_node_or_null("Skin")
        var state=p.snapshot()
        var start=Engine.get_physics_frames()
        var contour=[skin.shader_land,skin.shader_rock]
        for mountain in skin.scenery.get_node("DistantSpurs").get_children():
            contour.append(mountain.material_override)
        for option in ["off","surface","palette","all"]:
            for mat in contour:mat.set_shader_parameter("muk",option in ["surface","all"])
            skin.brush.set_shader_parameter("muk",option in ["palette","all"])
            RenderingServer.force_draw(false,0.0)
            var img=root.get_texture().get_image()
            if img.get_size()!=size or img.save_png(path.path_join(str(r[0])+"-"+option+".png"))!=OK:
                quit(3)
                return
            assert(Engine.get_physics_frames()==start)
            print("VARIANT ",JSON.stringify({"mode":option,"row":r,"player":str(p.global_position),"floor":p.is_on_floor(),"state":state.state,"cam":str(p.camera.global_position),"rot":str(p.camera.global_rotation_degrees),"tick":start}))
        for mat in contour:mat.set_shader_parameter("muk",true)
        skin.brush.set_shader_parameter("muk",true)
    quit()
