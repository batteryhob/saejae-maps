extends Node3D
## A short-lived gust passing through a strip of woodland, in metres and seconds.
## Planted canopies still shed their own petals. No camera-relative emitters.
var _player: Node3D
var _material: ShaderMaterial

# A shallow cup, a fine ridge at the base and the cleft in the broad outer end.
static func _petal() -> ArrayMesh:
    var rim := PackedVector3Array([
        Vector3(-1.,0.,.04),Vector3(-.72,-.16,.00),Vector3(-.29,-.39,.06),
        Vector3(.20,-.56,.19),Vector3(.59,-.57,.23),Vector3(.87,-.44,.22),
        Vector3(1.,-.24,.16),Vector3(.80,.00,.04),Vector3(.99,.23,.09),
        Vector3(.88,.41,.13),Vector3(.58,.55,.19),Vector3(.18,.56,.14),
        Vector3(-.32,.37,.09),Vector3(-.74,.14,.05)])
    var shape := SurfaceTool.new()
    shape.begin(Mesh.PRIMITIVE_TRIANGLES)
    for k in rim.size():
        for point: Vector3 in [Vector3(-.1,.02,-.11),rim[k],rim[(k+1)%rim.size()]]:
            shape.set_uv(Vector2(.5+point.x*.5, point.y))
            shape.add_vertex(point)
    return shape.commit()

func setup(stage, start: Vector3, end: Vector3, id: String):
    var m := id.left(1).to_lower()
    if not m in ["d","e","f"]:
        return
    _player = stage.player
    name = "WindborneBlossoms_" + id
    var axis := end-start
    axis.y = 0.
    var run := maxf(axis.length(),1.)
    axis /= run
    var across := axis.cross(Vector3.UP)
    var rng := RandomNumberGenerator.new()
    rng.seed = hash([m,start,end,"spring"])
    var mesh := MultiMesh.new()
    mesh.transform_format = MultiMesh.TRANSFORM_3D
    mesh.use_custom_data = true
    mesh.mesh = _petal()
    # Thin, low and high currents cross the trail at different angles.
    var span := run + 21.
    var count := roundi(span * 3.75)
    mesh.instance_count = count
    var falls := m=="d" and absf(start.x)<9. and start.z<= -88. and start.z> -140.
    for i in count:
        var lane := i%3
        var distance := rng.randf_range(-8.,run+13.)
        var station := clampf(distance/run,0.,1.)
        var lateral := float(lane-1)*2.5 + 1.15*sin(.34*distance+lane*2.7)
        var height := [1.50,3.55,2.25][lane] as float
        if falls:
            height += 1.20 + .065 * clampf(distance,0.,run)
        var p := start + distance*axis + across*(lateral+rng.randf_range(-1.7,1.7))
        p.y = lerpf(start.y,end.y,station) + height + rng.randf_range(-.94,1.06)
        var salt := rng.randf()
        # Stagger the centres of the eddies along the actual walk. The shader
        # fades each petal completely before it starts a new journey.
        var encounter := clampf((distance-1.6)/2.9,0.,6.)
        var radius := lerpf(.047,.089,sqrt(rng.randf())) * (1.32 if i%10==0 else 1.)
        mesh.set_instance_transform(i, Transform3D(Basis.IDENTITY*radius,p))
        mesh.set_instance_custom_data(i,Color(rng.randf(),salt,encounter/6.,float(lane)*.5))
    _material = ShaderMaterial.new()
    _material.shader = preload("res://review/petals.gdshader")
    _material.set_shader_parameter("tint",{"d":Vector3(1.,.96,.90),"e":Vector3(.98,.985,1.),"f":Vector3(1.,1.,.96)}[m])
    var petals := MultiMeshInstance3D.new()
    petals.multimesh = mesh
    petals.material_override = _material
    petals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    petals.extra_cull_margin = 20.
    petals.visibility_range_end = 48.
    add_child(petals)
    update_time(0.)

func update_time(seconds: float):
    if _material:
        _material.set_shader_parameter("clock_s",seconds)
        _material.set_shader_parameter("face",_player.global_position+Vector3.UP*1.41)
