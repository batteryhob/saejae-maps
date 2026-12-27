extends SceneTree
# Move by gamepad-equivalent inputs. One placement for the entire return trip.
var out = OS.get_environment("TRACE_DIR")
func _initialize():
    run.call_deferred()

func fail(reason):
    push_error(reason)
    quit(3)

func run():
    var route = JSON.parse_string(FileAccess.get_file_as_string(out.path_join("route.json")))
    var targets = []
    for q in route:
        targets.append(Vector2(q[0], q[1]))
    if change_scene_to_file("res://maps/d.tscn") != OK: return fail("D unavailable")
    await scene_changed
    var stage = current_scene
    if not stage.snapshot().playable: await stage.playable
    var p = stage.player
    for i in 235: await process_frame
    if stage.snapshot().entry != "start" or Engine.physics_ticks_per_second != 60: return fail("Entry or tick rate changed")
    var skin = stage.piece("d_pine1").get_node_or_null("Skin")
    if not skin or not skin.has_method("apply_style") or skin.active_style != "light": return fail("D skin unavailable")
    var start = targets[0]
    if OS.get_environment("EXTEND") == "1":
        targets.insert(0,Vector2(-45,97))
        targets.append(Vector2(8,142))
        start = targets[0]
    var dir = targets[3] - start
    var at = Vector3(start.x, stage.ground.height(start.x, start.y), start.y)
    p.place(Transform3D(Basis(Vector3.UP,atan2(-dir.x,-dir.y)),at))
    for k in 85: await process_frame
    var f = FileAccess.open(out.path_join("extended.csv" if OS.get_environment("EXTEND")=="1" else "walk.csv"),FileAccess.WRITE)
    f.store_line("trip,tick,x,y,z,floor,wall,ground_y,target")
    var tick0 = Engine.get_physics_frames()
    var i = 0
    var leg = 0
    for step in 3100:
            await physics_frame
            var pos = Vector2(p.global_position.x,p.global_position.z)
            if targets[-1].distance_to(pos) < 0.1:
                print("Finished leg ",leg," ",p.global_position)
                if leg == 1:break
                targets.reverse()
                leg = 1
                i = 0
            while i < targets.size()-1 and targets[i].distance_to(pos)<0.85: i+=1
            var d = (targets[i] - pos).normalized()
            var stick = Basis(Vector3.UP,-p.camera.yaw)*Vector3(d.x,0,d.y)
            var key = ["move_right","move_left","move_back","move_forward"]
            var value = [stick.x,-stick.x,stick.z,-stick.z]
            for k in 4:
                Input.action_release(key[k])
                if value[k] > 0: Input.action_press(key[k],value[k])
            await process_frame
            var xyz = p.global_position
            if Engine.get_physics_frames() != tick0+step+1:return fail("Physics tick gap")
            var tick = Engine.get_physics_frames()
            f.store_line("%d,%d,%.7f,%.7f,%.7f,%d,%d,%.7f,%d" % [leg,tick-tick0,xyz.x,xyz.y,xyz.z,int(p.is_on_floor()),int(p.is_on_wall()),stage.ground.height(xyz.x,xyz.z),i])
            if step == 3099: return fail("Stalled %d %d %s" % [leg,i,xyz])
    f.close()
    quit()
