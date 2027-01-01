extends Node3D
## Small, removable patches of the existing D spring planting at the cap seam.
## Coordinates below are for this one placement, never for a generic pavilion.
func _ready() -> void:
    var house := get_parent() as Node3D
    var level := house.get_parent()
    if not level.has_signal("playable"): return
    var tree := get_tree()
    if not level.has_node("Pieces") or not level.call("snapshot").get("playable",false):
        await Signal(level, "playable")
    await tree.physics_frame
    await tree.physics_frame
    if not is_inside_tree(): return  # The map was left while waiting.
    if house.global_position.distance_to(Vector3(-17.64199,122.25,-157.059)) > .05: return
    var rng := RandomNumberGenerator.new()
    rng.seed = 30612
    var fields := {}
    # Leave the approach, the railing, the plinths, and a view across the grass open.
    for patch in [[-11.35,-156.36,3.98,.83,232],[-13.65,-155.64,1.53,1.17,64],
            [-21.61,-156.9,1.58,1.01,79],[-22.15,-158.3,1.29,.87,41],
            [-13.12,-153.64,1.15,.84,36],[-20.62,-153.13,1.5,.72,50]]:
        for i in patch[4]:
            var a := rng.randf_range(-1.,1.)
            var x: float = patch[0]+patch[2]*a
            var z: float = patch[1]+patch[3]*rng.randf_range(-1.,1.)*(1.-.39*a*a)+.17*sin(2.4*x)
            var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x,124,z),Vector3(x,120,z),1))
            if hit.is_empty() or hit.normal.y<.81: continue
            var p: Vector3 = hit.position
            var loc := house.to_local(p)
            if absf(loc.x)<2.78 and absf(loc.z)<2.5: continue
            if absf(loc.x)<1.9 and loc.z>1.3: continue
            if (z+158.-(x-2.)*7./24.) < 2.4: continue
            var k := "grass"
            var h := rng.randf_range(.60,1.1) * (1.-.23*a*a)
            if i%14==1 and sin(x*1.5-z)>.3:
                k="azalea"
                h*=.75
            elif i%9==2:
                k="fern"
                h*=.81
            elif i%8==4:
                k="flower"
                h*=.8
            var key := "%s_1_%d" % [k,i%3]
            if not fields.has(key): fields[key]=[]
            var pose := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*h)
            fields[key].append(global_transform.affine_inverse()*Transform3D(pose,p-Vector3.UP*.029))
    var grove := level.get_node("Pieces/ground/Skin/Dressing")  # field.gd paints its own copies
    for k in fields:
        var data := MultiMesh.new()
        data.transform_format=MultiMesh.TRANSFORM_3D
        data.mesh=grove.resource(k)
        data.instance_count=fields[k].size()
        for i in data.instance_count:
            data.set_instance_transform(i, fields[k][i])
        var plant := MultiMeshInstance3D.new()
        plant.multimesh=data
        plant.set_meta(&"catalog", k)
        plant.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        plant.extra_cull_margin=.46
        add_child(plant)
