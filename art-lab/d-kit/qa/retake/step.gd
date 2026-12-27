extends SceneTree
# D. Direct mouse look. Leave world, projection, following arm and pawn under game control.
signal after_idle
var path=OS.get_environment("OUT")
var size=Vector2i(int(OS.get_environment("WIDTH")),int(OS.get_environment("WIDTH"))*9/16)
var slug=OS.get_environment("PICK")
var step=int(OS.get_environment("STRIDE"))
var bench=int(OS.get_environment("BENCH"))
var runs=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("SAMPLES")))

func _initialize():
    root.set_deferred("size",size)
    run.call_deferred()

func idle():
    after_idle.emit()

func smooth(t,fade):
    t=clamp(t,0.,1.)
    if t<fade:return (.5*t*t/fade)/(1.-fade)
    if t>1.-fade:return 1.-(.5*(1.-t)*(1.-t)/fade)/(1.-fade)
    return (t-.5*fade)/(1.-fade)

func angles(shot,t):
    var keys=shot.track
    if t<=0.:return Vector2(keys[0][1],keys[0][2])
    for j in range(1,len(keys)):
        var a=keys[j-1]
        var b=keys[j]
        if t<=b[0]:
            return Vector2(a[1],a[2]).lerp(Vector2(b[1],b[2]),smooth((t-a[0])/(b[0]-a[0]),min(.32,.68/(b[0]-a[0]))))
    return Vector2(keys[-1][1],keys[-1][2])

func aim(cam,deg):
    var turn=Vector2(rad_to_deg(angle_difference(deg_to_rad(deg.x),cam.yaw)),rad_to_deg(cam.pitch)-deg.y)
    var event=InputEventMouseMotion.new()
    event.screen_relative=turn/.12
    event.relative=event.screen_relative
    cam._input(event)

func check(ok,msg):
    if not ok:
        push_error(msg)
        quit(2)
        assert(false,msg)

func run():
    var shot=runs[slug]
    change_scene_to_file("res://maps/d.tscn")
    await scene_changed
    var m=current_scene
    if not m.snapshot().playable:await m.playable
    var p=m.player
    for i in 235:await process_frame
    var x=shot.x
    var z=shot.z
    var y=shot.get("y",m.ground.height(x,z))
    var cam=p.camera
    var begin=angles(shot,0.)
    var hud=m.get_node("Hud")
    for tick in range(1,84):
        await physics_frame
        if tick==1:p.place(Transform3D(Basis(Vector3.UP,deg_to_rad(begin.x)),Vector3(x,y,z)))
        Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
        if tick>=3:aim(cam,begin)
        await process_frame
    var skin=m.piece("d_pine1").get_node("Skin")
    var plate
    for n in skin.get_children():
        if n is CanvasLayer and n.layer==2:plate=n
    check(plate and plate.get_child(0).material==skin.brush,"brush missing")
    check(skin.brush.shader.resource_path.ends_with("looks/light/stroke.gdshader"),"bad brush")
    check(not plate.visible,"post must be OFF at boot")
    var subset=OS.get_environment("FRAMES").split(",",false)
    var selected={}
    for part in subset:
        var w=part.split("-")
        for t in range(int(w[0]),int(w[1])+1 if len(w)>1 else int(w[0])+1,int(w[2]) if len(w)>2 else 1):
            selected[t]=true
    var prev=-1
    var last=int(OS.get_environment("REVERSE"))
    var start=Engine.get_physics_frames()
    var duration=shot.track[-1][0]
    var count=int(duration*60)/step
    if bench>0:count=bench
    var run=Time.get_ticks_msec()
    print("READY ",size," ",slug," ",count," cam ",cam.global_rotation_degrees," HUD ",hud.visible)
    if bench>0:duration=count*step/60.0
    var full=count
    full+=60
    for i in full:
        for j in step:
            await physics_frame
            aim(cam,angles(shot,min(duration,(i*step+j+1)/60.)))
            if i>=count:
                var u=(i-count)*step+j
                if u==0:Input.action_press("move_forward")
                if u==29:Input.action_release("move_forward")
                if u==45:Input.action_press("move_back")
                if u==103:Input.action_release("move_back")
                if u==118:Input.action_press("move_forward")
                if u==147:Input.action_release("move_forward")
            await process_frame
        idle.call_deferred()
        await after_idle
        var tick=Engine.get_physics_frames()
        var t0=Time.get_ticks_msec()
        check(tick-start==step*(i+1) and cam==root.get_camera_3d(),"ticks or camera")
        check(p.is_on_floor(),"lost ground")
        hud.visible=false
        check(not plate.visible,"post toggled")
        if not selected.is_empty() and not selected.has(i):continue
        RenderingServer.force_draw(false,(i-prev)*step/60.0)
        prev=i
        var raw=root.get_texture().get_image()
        check(raw.get_size()==size,"size")
        var t1=Time.get_ticks_msec()
        var t2=t1
        raw.convert(Image.FORMAT_RGB8)
        if OS.get_environment("RAWDATA")=="1":
            var dest=FileAccess.open(path.path_join("%04d.dat"%i),FileAccess.WRITE)
            dest.store_buffer(raw.get_data())
            dest.close()
        else:
            check(raw.save_png(path.path_join("%04d.png"%i))==OK,"save")
        check(Engine.get_physics_frames()==tick,"time drift")
        var t3=Time.get_ticks_msec()
        print("PAN ",JSON.stringify({"id":slug,"i":i,"t":tick-start,"xyz":str(cam.global_position),"eye":str(cam.global_rotation_degrees),"yaw":rad_to_deg(cam.yaw),"pitch":rad_to_deg(cam.pitch),"actor":str(p.global_position),"floor":p.is_on_floor(),"dt":[t1-t0,t2-t1,t3-t2,t3-run]}))
    print("DONE ",slug," ",count)
    quit()
