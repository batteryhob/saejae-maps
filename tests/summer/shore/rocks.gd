extends SceneTree
const Solids = preload("res://src/geo/solids.gd")
var space
func _initialize():
    call_deferred("survey")
func at_point(x,z):
    var row=[]
    for a in [true,false]:
        var top=Vector3(x,25,z)
        var low=Vector3(x,-15,z)
        var ray=PhysicsRayQueryParameters3D.create(top if a else low,low if a else top,1)
        ray.hit_back_faces=false
        var hit=space.intersect_ray(ray)
        row.append([] if hit.is_empty() else [hit.collider.get_meta("id"),hit.position.y])
    return row
func survey():
    var data=load("res://maps/i_data.gd").DATA
    for row in data.solids:
        if row.kind!="boulder":continue
        var piece=Node3D.new()
        root.add_child(piece)
        Solids.build(row,piece)
    await physics_frame
    await physics_frame
    space=root.get_world_3d().direct_space_state
    var candidates=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0].path_join("outlet.json")))
    var report=[]
    for sample in candidates:
        var profile=[]
        for d in [0.0,0.25,0.3,0.75,1.5]:
            var x=sample.x+d*sample.nx
            var z=sample.z+d*sample.nz
            profile.append([x,z,d,at_point(x,z)])
        report.append({"run":sample.run,"up":sample.up,"profile":profile})
    var axis=[]
    for k in range(0,141):
        var z=235.0+k*0.05
        axis.append([z,at_point(57.0,z)])
    FileAccess.open(OS.get_cmdline_user_args()[0].path_join("outlet-rocks.json"),FileAccess.WRITE).store_string(JSON.stringify({"bank":report,"axis":axis}))
    quit()
