extends SceneTree
# Evaluate the shipped Godot rules at exact proposed root positions and individual sizes.
const Land=preload("res://src/geo/land.gd")
func _initialize():
    boot.call_deferred()

func fail(reason):
    push_error(reason)
    quit(7)

# Land.bars already reserves the channel, shore, and sight lines. A and F have
# a water plan now, so it sees their real banks too. Only D's drawn stream has
# its own toe-test to query.
func visual_wet(stream, p:Vector3, radius:float)->bool:
    if stream._at_bank(p):return true
    var foot:=clampf(radius*.16,.18,.54)
    for k in 8:
        var q:=Vector2.from_angle(k*TAU/8.)*foot
        if stream._at_bank(p+Vector3(q.x,0.,q.y)):return true
    return false

func boot():
    var args=OS.get_cmdline_user_args()
    var m=args[0]
    var start=Time.get_ticks_msec()
    change_scene_to_file("res://maps/"+m+".tscn")
    await scene_changed
    var stage=current_scene
    if not stage.snapshot().playable:await stage.playable
    # D installs its rendered water after the first physics tick. Map playable
    # and a process frame can both precede it in fixed-rate headless runs.
    if m=="d":
        for tick in 8:
            if stage.find_child("Yeoul",true,false)!=null: break
            await physics_frame
        if stage.find_child("Yeoul",true,false)==null:
            push_error("Yeoul failed to load before land survey")
            quit(7)
            return
    await process_frame
    var land=Land.of(stage)
    land._look()
    var stream
    if m=="d":
        stream=stage.find_child("Yeoul",true,false)
        if not stream or not stream.has_method("_at_bank"):return fail("Missing water "+m)
    elif m in ["a","f"] and land.water.rivers().is_empty():return fail("Missing water plan "+m)
    print("READY ",m," ",Time.get_ticks_msec()-start," water ",stream!=null)
    var inp=FileAccess.open(args[1],FileAccess.READ)
    var out=FileAccess.open(args[2],FileAccess.WRITE)
    var denied=FileAccess.open(args[3],FileAccess.WRITE)
    if not inp or not out or not denied:return fail("Could not open candidate files")
    var n=0
    var yes=0
    var counts:Dictionary={}
    while not inp.eof_reached():
        var line=inp.get_line().strip_edges()
        if line.is_empty():continue
        var vals=line.replace("\t"," ").split(" ",false)
        if vals.size()!=5 or not vals[0].is_valid_int():return fail("Invalid row "+line)
        for k in range(1,5):
            if not vals[k].is_valid_float():return fail("Invalid number "+line)
        var x=float(vals[1])
        var z=float(vals[2])
        var dim=Vector2(float(vals[3]),float(vals[4]))
        var reasons:PackedStringArray
        if not Land._valid_size(dim):reasons=PackedStringArray(["invalid"])
        else:reasons=land.bars(x,z,"tree",dim)
        if reasons.is_empty() and stream!=null and visual_wet(stream,Vector3(x,stage.ground.height(x,z),z),dim.x):
            reasons.append("visual_water")
        if reasons.is_empty():
            out.store_line(vals[0])
            yes+=1
        else:
            denied.store_line(vals[0]+" "+",".join(reasons))
            for reason in reasons:
                counts[reason]=counts.get(reason,0)+1
        n+=1
    inp.close()
    out.close()
    denied.close()
    print("VALIDATED ",m," ",yes,"/",n," ",counts," ",Time.get_ticks_msec()-start)
    quit()
