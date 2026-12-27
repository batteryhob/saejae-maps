extends SceneTree
func _initialize():run.call_deferred()
func run():
    change_scene_to_file("res://maps/d.tscn")
    await scene_changed
    var m=current_scene
    if not m.snapshot().playable:await m.playable
    var g=m.ground
    var out=OS.get_environment("FIELD")
    var data={"origin":[g.origin.x,g.origin.y],"size":[g.size.x,g.size.y],"cell":g.cell,"floors":{},"free":[],"walls":[]}
    FileAccess.open(out+"/terrain.bin",FileAccess.WRITE).store_buffer(g.heights.to_byte_array())
    for item in m.data.floors:
        if not item.has("pts"):continue
        var rows=[]
        for pt in g.trace(item.pts,.25):rows.append(Array(pt))
        data.floors[item.id]={"kind":item.kind,"rows":rows}
    for item in m.data.arenas:data.free.append([item.center.x,item.center.z,item.clear,item.id])
    for item in m.data.props:
        if item.has("pos") and item.pos is Vector3:data.free.append([item.pos.x,item.pos.z,2.1 if item.kind!="portal" else 6.0,item.id])
    for item in m.data.solids:
        for pt in item.at:data.free.append([pt[0],pt[2],4.6,item.id])
    for item in m.data.walls:data.walls.append(item.line)
    FileAccess.open(out+"/routes.json",FileAccess.WRITE).store_string(JSON.stringify(data))
    print("sampled ",g.size," ",g.origin)
    quit()
