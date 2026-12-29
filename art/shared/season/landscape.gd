extends RefCounted
## Reuse the sculpted D ranges in world metres. The three meshes retain
## their fluted slopes, ink materials and normals. No camera-follow geometry.
const Ranges = preload("res://art/d/view/ridges.gd")
const Petal = preload("res://art/shared/season/petals.gdshader")

static func install(host, stage, trees: Array, thaw: float):
    var name: String = stage.data.map
    var bounds: Rect2 = stage.data.bounds
    var center := bounds.get_center()
    var anchor := Vector3(center.x, stage.data.base_y - 2., center.y)
    Ranges.new().build(host, "winter" if thaw > .35 else "spring")
    var ranges: Node3D = host.get_node("DistantSpurs")
    # Keep even the nearest foot outside the map's 300 m terrain apron.
    # Rotate layers independently to avoid the same saddle on every trail.
    var half_diagonal := bounds.size.length() * .5
    var minimum := INF
    var maximum := 0.
    for ridge in ranges.get_children():
        for point: Vector3 in ridge.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
            var q := point - Ranges.AXIS
            var r2 := q.x*q.x + q.z*q.z
            minimum = minf(minimum, r2)
            maximum = maxf(maximum, r2)
    # Reserve 65 m of the 2000 m player camera range for vertical relief
    # and camera offset, including a view from the opposite map corner.
    var inner := (half_diagonal + 303.) / sqrt(minimum)
    var outer := (2000. - half_diagonal - 65.) / sqrt(maximum)
    for ridge in ranges.get_children():
        var scale_xz := lerpf(inner, outer, float(ridge.get_index()) / (ranges.get_child_count()-1))
        var seed_angle := float(posmod(hash(name + str(ridge.name)), 360)) * PI / 180.
        var stretch := Vector3(scale_xz, sqrt(scale_xz), scale_xz)
        var basis := Basis(Vector3.UP, seed_angle).scaled(stretch)
        ridge.transform = Transform3D(basis, anchor - basis * Ranges.AXIS)
    if name in ["e", "f"]:
        _scatter(host, trees)

# One folded, notched blossom petal. Instances share this small mesh.
static func _petal() -> ArrayMesh:
    var rim := PackedVector3Array([
        Vector3(-1.,0.,0.), Vector3(-.2,.07,-.41), Vector3(.44,.16,-.52),
        Vector3(.94,.1,-.28), Vector3(.76,.11,0.), Vector3(.98,.21,.23),
        Vector3(.42,.24,.52), Vector3(-.34,.1,.38)])
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in rim.size():
        st.add_vertex(Vector3.ZERO)
        st.add_vertex(rim[i])
        st.add_vertex(rim[(i+1) % rim.size()])
    return st.commit()

static func _scatter(host, trees: Array):
    # Derive every placement from a planted cherry. Never reshuffle another
    # stand when a tree is removed, or seed from a camera / viewport.
    var groups := {}
    for row in trees:
        if not row[0].begins_with("cherry_"):
            continue
        var root: Vector2 = host.layout.foot(Vector2(row[1], row[2]))
        var rng := RandomNumberGenerator.new()
        rng.seed = hash(root)
        var cell := Vector2i((root / 32.).floor())
        for i in 28:
            var fly := i < 10
            var point := root + Vector2.from_angle(rng.randf()*TAU) * rng.randf_range(.8, 3.8)
            if not host.bounds.has_point(point) or host._reserve_cell(point).b > .5:
                continue
            var ground = host.ground
            var pos := Vector3(point.x, ground.height(point.x,point.y)+.018, point.y)
            var normal := Vector3.UP
            if not fly:
                var slope: Vector2 = host._slope(point)
                if slope.length() > .67:
                    continue
                normal = Vector3(-slope.x, 1., -slope.y).normalized()
            var basis := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, rng.randf()*TAU)
            var pose := Transform3D(basis.scaled(Vector3.ONE * rng.randf_range(.028,.057)), pos)
            var data := Color(rng.randf(), rng.randf(), float(fly), clampf(6.*row[3], 3.1, 6.1))
            if not groups.has(cell):
                groups[cell] = []
            groups[cell].append([pose, data])
    var mesh := _petal()
    var ink := ShaderMaterial.new()
    ink.shader = Petal
    var petals := Node3D.new()
    petals.name = "CherryDrift"
    host.add_child(petals)
    for group in groups.values():
        var mm := MultiMesh.new()
        mm.transform_format = MultiMesh.TRANSFORM_3D
        mm.mesh = mesh
        mm.use_custom_data = true
        mm.instance_count = group.size()
        for i in group.size():
            mm.set_instance_transform(i, group[i][0])
            mm.set_instance_custom_data(i, group[i][1])
        var draw := MultiMeshInstance3D.new()
        draw.multimesh = mm
        draw.material_override = ink
        draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        draw.extra_cull_margin = 6.4
        draw.visibility_range_end = 62.
        petals.add_child(draw)
