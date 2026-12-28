extends SceneTree
# Same game actions and 83-tick placement as the D camera survey. 120 further
# physics ticks per site, with no script-side transforms once gameplay begins.
signal end_of_process
const ACTIONS := ["move_forward","move_right","move_left","move_back","run","look_up","look_down","look_left","look_right"]
var out := OS.get_environment("TRACE_DIR")
func _initialize():
    root.set_deferred("size",Vector2i(1280,720))
    run.call_deferred()

func _after_idle():
    end_of_process.emit()

func actions(row,t):
    var held={}
    if t<1:
        var k=t+83
        if k>=6 and k<6+abs(row[4]):
            held["look_up" if row[4]>0 else "look_down"]=.55
        return held
    var reverse=row[0] in ["crest","lip"]
    if t>=9 and t<39:held["move_back" if reverse else "move_forward"]=1.
    if t>=31 and t<43:held.look_right=.42
    if t>=51 and t<63:held.look_left=.42
    if t>=65 and t<91:held["move_forward" if reverse else "move_back"]=1.
    return held

func portable(v):
    if v is Vector3:return [v.x,v.y,v.z]
    if v is Vector2:return [v.x,v.y]
    if v is Array:
        var arr := []
        for x in v:arr.append(portable(x))
        return arr
    if v is Dictionary:
        var obj := {}
        for key in v:obj[key]=portable(v[key])
        return obj
    return v

func fail(reason):
    push_error(reason)
    quit(3)

func run():
    var rows=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("VIEWS")))
    if rows.size()!=12:return fail("12 locations required")
    if change_scene_to_file("res://maps/d.tscn")!=OK:return fail("D unavailable")
    await scene_changed
    var stage=current_scene
    if not stage.snapshot().playable:await stage.playable
    var p=stage.player
    var camera=p.camera
    var hud=stage.get_node("Hud")
    for i in 235:await process_frame
    if stage.snapshot().entry!="start" or Engine.physics_ticks_per_second!=60 or root.size!=Vector2i(1280,720):
        return fail("Entry, physics rate or viewport")
    var is_art=OS.get_environment("CHECK_ART")=="1"
    if is_art:
        var skin=stage.piece("d_pine1").get_node_or_null("Skin")
        if not skin or not skin.has_method("apply_style") or skin.active_style!="light":
            return fail("Integrated D skin failed to start")
    var f=FileAccess.open(out.path_join("trace.jsonl"),FileAccess.WRITE)
    var digest=HashingContext.new()
    digest.start(HashingContext.HASH_SHA256)
    var last=Engine.get_physics_frames()
    for row in rows:
        var section=row[0]
        var x=float(row[1])
        var z=float(row[2])
        var y=stage.ground.height(x,z) if row.size()<6 else float(row[5])
        var at=Vector3(x,y,z)
        var hash=HashingContext.new()
        hash.start(HashingContext.HASH_SHA256)
        var grounded=0
        for t in range(-82,121):
            await physics_frame
            if t==-82:p.place(Transform3D(Basis(Vector3.UP,deg_to_rad(row[3])),at))
            var held=actions(row,t)
            var seen={}
            for key in ACTIONS:
                if held.has(key):
                    if not Input.is_action_pressed(key):Input.action_press(key,held[key])
                elif Input.is_action_pressed(key):Input.action_release(key)
                if Input.is_action_pressed(key):seen[key]=Input.get_action_strength(key)
            await process_frame
            _after_idle.call_deferred()
            await end_of_process
            var tick=Engine.get_physics_frames()
            if tick!=last+1:return fail("Tick gap %s -> %s"%[last,tick])
            last=tick
            if current_scene!=stage or root.get_camera_3d()!=camera or p.camera!=camera or not hud.visible:
                return fail("Active camera, scene or HUD changed")
            var snapshot=p.snapshot()
            var contact=[]
            for i in p.get_slide_collision_count():
                var c=p.get_slide_collision(i)
                var collider=c.get_collider()
                contact.append({"path":str(stage.get_path_to(collider)),"point":c.get_position(),"normal":c.get_normal()})
            if t>0 and p.is_on_floor():grounded+=1
            var cam={"pos":camera.global_position,"degrees":camera.global_rotation_degrees,"fov":camera.fov}
            var hud_data={"visible":hud.visible,"height":hud._height.text,"prompt":hud._prompt.visible,"prompt_text":hud._prompt_text.text,"gauge":hud._gauge.visible,"page":hud._page}
            var log_row={"site":section,"tick":t,"inputs":seen,"player":snapshot,"camera":cam,"on_floor":p.is_on_floor(),"on_wall":p.is_on_wall(),"ground_height":stage.ground.height(p.global_position.x,p.global_position.z),"slides":contact,"hud":hud_data}
            var bytes=var_to_bytes([log_row,camera.global_transform,stage.snapshot()])
            hash.update(bytes)
            digest.update(bytes)
            f.store_line(JSON.stringify(portable(log_row),"",true,true))
        print("SECTION ",section," ",grounded," ",hash.finish().hex_encode())
    f.close()
    print("BINARY ",digest.finish().hex_encode())
    quit()
