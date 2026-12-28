extends SceneTree
# One place() before each cut. From then on only input actions may move the
# actor and the camera. Do not frame-step or interpolate the result in post.
signal after_idle
var path=OS.get_environment("OUT")
var size=Vector2i(int(OS.get_environment("WIDTH")),int(OS.get_environment("WIDTH"))*9/16)
var step_count=maxi(1,int(OS.get_environment("STRIDE")))
var every=maxi(1,int(OS.get_environment("EVERY")))
var pick=OS.get_environment("PICK").split(",",false)
var trace_only=OS.get_environment("TRACE")=="1"

func _initialize():
    root.set_deferred("size",size)
    run.call_deferred()

func idle():
    after_idle.emit()

func perform(inputs, tick):
    for seq in inputs:
        var action=seq[0]
        if tick<int(seq[1]) or tick>int(seq[2]):continue
        var strength=seq[3]
        if seq.size()==5 and seq[4]>0:
            var fade=clampf(minf(tick-seq[1],seq[2]-tick)/float(seq[4]),0.,1.)
            strength*=smoothstep(0.,1.,fade)
        if tick==seq[2] or strength<=.001:
            Input.action_release(action)
        else:
            Input.action_press(action,strength)

func run():
    var rows=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("SAMPLES")))
    change_scene_to_file("res://maps/d.tscn")
    await scene_changed
    var m=current_scene
    if not m.snapshot().playable:await m.playable
    var p=m.player
    for i in 235:await process_frame
    for row in rows:
        var cut=row[0]
        if not pick.is_empty() and not pick.has(cut):continue
        var r=row[1]
        var x=float(r[0])
        var z=float(r[1])
        var y=m.ground.height(x,z) if r.size()<5 else float(r[4])
        var direction="look_up" if r[3]>0 else "look_down"
        for tick in range(1,84):
            await physics_frame
            if tick==1:p.place(Transform3D(Basis(Vector3.UP,deg_to_rad(r[2])),Vector3(x,y,z)))
            if tick==6 and r[3]!=0:Input.action_press(direction,0.55)
            if tick==6+abs(r[3]) and r[3]!=0:Input.action_release(direction)
            await process_frame
        var start=Engine.get_physics_frames()
        var n=int(row[2])/step_count
        var last=0
        print("CUT ",cut," frames=",n," step=",step_count)
        for i in n:
            for j in step_count:
                await physics_frame
                perform(row[3],i*step_count+j)
                await process_frame
            idle.call_deferred()
            await after_idle
            var tick=Engine.get_physics_frames()-start
            if tick!=(i+1)*step_count or Engine.physics_ticks_per_second!=60 or Engine.time_scale!=1:
                push_error("Time base mismatch")
                quit(2)
                return
            if p.camera!=root.get_camera_3d() or not m.get_node("Hud").visible:
                push_error("Not the game camera / HUD")
                quit(3)
                return
            var dt=float(tick-last)/60.
            if (i%every==0 or i==n-1) and not trace_only:
                RenderingServer.force_draw(false,dt)
                var img=root.get_texture().get_image()
                if img.get_size()!=size or img.save_png(path.path_join("%s-%04d.png"%[cut,i]))!=OK:
                    quit(4)
                    return
                last=tick
            print("FRAME ", JSON.stringify({"cut":cut,"frame":i,"tick":tick,"dt":dt,"player":str(p.global_position),"floor":p.is_on_floor(),"state":p.snapshot().state,"cam":str(p.camera.global_position),"rot":str(p.camera.global_rotation_degrees),"time":Time.get_ticks_msec()}))
        for seq in row[3]:Input.action_release(seq[0])
    quit()
