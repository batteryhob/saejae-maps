extends SceneTree
const Land=preload("res://src/geo/land.gd")
func _initialize():
    boot.call_deferred()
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
    var soil=stage.ground
    var box:Rect2=stage.data.bounds
    var width=int(box.size.x)
    var depth=int(box.size.y)
    var n=width*depth
    var loose=PackedByteArray()
    loose.resize(n)
    var mask=PackedByteArray()
    var slope=PackedFloat32Array()
    var edge=PackedFloat32Array()
    var y=PackedFloat32Array()
    mask.resize(n)
    slope.resize(n)
    edge.resize(n)
    edge.fill(INF)
    y.resize(n)
    var out=FileAccess.open(args[1]+".info",FileAccess.WRITE)
    out.store_string(JSON.stringify([width,depth,box.position.x,box.position.y]))
    out.close()
    print("READY ",m," ",Time.get_ticks_msec()-start)
    var count=0
    var size=Vector2(3.,10.)
    var small=Vector2(1.5,6.)
    for iz in depth:
        var z=box.position.y+iz
        for ix in width:
            var x=box.position.x+ix
            var i=iz*width+ix
            var p=Vector2(x,z)
            var here=land.at(x,z)
            y[i]=here.pos.y
            slope[i]=here.slope
            edge[i]=here.edge
            if land._bars(p,here,"tree",size,true).is_empty():
                mask[i]=1
                count+=1
            if land._bars(p,here,"tree",small,true).is_empty():loose[i]=1
        if iz%50==1:print("ROW ",m," ",iz," ",count," ",Time.get_ticks_msec()-start)
    out=FileAccess.open(args[1]+".land",FileAccess.WRITE)
    out.store_buffer(mask)
    out.store_buffer(y.to_byte_array())
    out.store_buffer(slope.to_byte_array())
    out.store_buffer(edge.to_byte_array())
    out.store_buffer(loose)
    out.close()
    print("END ",m," ",n," ",count," ",Time.get_ticks_msec()-start)
    quit()
