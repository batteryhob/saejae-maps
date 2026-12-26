extends SceneTree
# QA-only probe, based on tests/network.gd and tests/viewpoints/views.gd.
# Isolated spawn once for each angle. Hold run + move_forward without steering.
var w
var a
var pad := PackedVector2Array()
var rows := []
var out
var bad := 0

func _initialize():
    call_deferred("go")

func go():
    RenderingServer.render_loop_enabled = false
    root.size = Vector2i(1280,720)
    out = FileAccess.open(OS.get_environment("REPORT"),FileAccess.WRITE)
    if change_scene_to_file("res://maps/b.tscn") != OK:
        quit(2)
        return
    await scene_changed
    w = current_scene
    if not w._open:
        await w.playable
    a = w.player
    for floor_data in w.data.floors:
        if floor_data.id == "b_p9":
            for xy in floor_data.poly:
                pad.append(Vector2(xy[0],xy[1]))
    if pad.size() < 3:
        push_error("missing target pad")
        quit(2)
        return
    for k in 120:
        await process_frame
    var spacing := float(OS.get_environment("SPACING"))
    var n := roundi(20.0/spacing)
    for i in n+1:
        await probe(i*spacing)
    out.close()
    print("sampled ", rows.size(), " headings. inconclusive ", bad)
    quit(0 if bad == 0 else 2)

func xyz(p):
    return [p.x,p.y,p.z]

func probe(degrees):
    Input.action_release("run")
    Input.action_release("move_forward")
    for k in 3:
        await process_frame
    var origin = Vector3(75.0,w.ground.height(75.0,-154.0),-154.0)
    var rotation = Basis(Vector3.UP,deg_to_rad(-degrees))
    a.place(Transform3D(rotation,origin))
    for k in 12:
        await process_frame
    var start = a.global_position
    var p := Vector3.ZERO
    var prev = start
    var reference = start
    var ticks = 0
    var status = "timeout"
    var max_err = 0.0
    var furthest = start.z
    var last_progress = 0
    var samples = []
    var drift = start.distance_to(origin)
    var start_ok = a.is_on_floor() and drift < 0.6
    Input.action_press("run",1.0)
    Input.action_press("move_forward",1.0)
    for t in 2400:
        await process_frame
        ticks += 1
        p = a.global_position
        var err = absf(wrapf(rad_to_deg(a.camera.yaw)+degrees,-180.0,180.0))
        max_err = maxf(err,max_err)
        furthest = minf(furthest,p.z)
        if t % 60 == 0:
            samples.append(xyz(p))
        if p.distance_to(prev)>1.0 or err>0.1 or not start_ok:
            status = "invalid"
            break
        prev = p
        if Geometry2D.is_point_in_polygon(Vector2(p.x,p.z),pad) and absf(p.y-60.1)<1.9 and a.is_on_floor():
            status = "reached"
            break
        if p.distance_to(reference)>0.08:
            last_progress = ticks
            reference = p
        if ticks-last_progress >= 180:
            status = "blocked"
            break
    if status not in ["blocked","reached"]:
        bad += 1
    var row = {"east_deg":degrees,"start":xyz(start),"start_on_floor":start_ok,"drift_m":drift,"status":status,"ticks":ticks,"sample_60t":samples,"final":xyz(p),"north_z":furthest,"yaw_error_deg":max_err}
    rows.append(row)
    out.store_line(JSON.stringify(row))
    out.flush()
    if status != "blocked" or degrees in [0.0,6.5,8.5,20.0]:
        print(degrees," ",status," ",p," ",max_err)
