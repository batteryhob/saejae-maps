extends SceneTree
# Diagnostic camera, D level, actual light pigment. No UI, no postprocessing.
var out=OS.get_environment("TRACE_DIR")
func _initialize():
    run.call_deferred()
func run():
    RenderingServer.render_loop_enabled=false
    change_scene_to_file("res://maps/d.tscn")
    await scene_changed
    var stage=current_scene
    if not stage.snapshot().playable:await stage.playable
    var p=stage.player
    for i in 145:await process_frame
    var x=13.3
    var z=12.8
    var y=stage.ground.height(x,z)
    var pos=Vector3(x,y,z)
    p.place(Transform3D(Basis(),Vector3(10.,stage.ground.height(10.,7.),7.)))
    for i in 80:await process_frame
    var camera=Camera3D.new()
    stage.add_child(camera)
    camera.fov=52
    camera.global_position=pos+Vector3(-3.3,4.4,2.4)
    camera.look_at(pos)
    camera.make_current()
    stage.get_node("Hud").visible=false
    for i in 4:
        for j in 24:await process_frame
        RenderingServer.force_draw(true,0.400)
        var img=root.get_texture().get_image()
        print("Shot ",i," ",img.get_size()," ",camera.global_position)
        img.save_png(out.path_join(OS.get_environment("TAKE")+str(i)+".png"))
    quit()
