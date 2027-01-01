extends RefCounted
## Reuse the sculpted D ranges in world metres. The three meshes retain
## their fluted slopes, ink materials and normals. No camera-follow geometry.
const Ranges = preload("res://art/d/view/ridges.gd")
const Petal = preload("res://art/shared/season/petals.gdshader")
const Air = preload("res://art/shared/season/air.gd")

static func install(host, stage, trees: Array, thaw: float):
    if Air.new(stage).ours:  # 바꾼 하늘은 먼 산까지 맡는다
        _ranges(host, stage, thaw)
    if stage.data.map in ["e", "f"]:
        _scatter(host, trees)

static func _ranges(host, stage, thaw: float):
    var name: String = stage.data.map
    var bounds: Rect2 = stage.data.bounds
    var center := bounds.get_center()
    var anchor := Vector3(center.x, stage.data.base_y - 2., center.y)
    var profile := Callable()
    var gate: Node3D = stage.piece("BOSS")
    if gate and name != "l":  # 조령관 서쪽 안부는 지는 해를 보이는 기존 높이를 유지한다.
        profile = _skyline.bind(name, gate.global_position-anchor, -gate.global_basis.z)
    Ranges.new().build(host, thaw > .35, profile)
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
        var seed_angle := _angle(name, ridge.get_index())
        var stretch := Vector3(scale_xz, sqrt(scale_xz), scale_xz)
        var basis := Basis(Vector3.UP, seed_angle).scaled(stretch)
        ridge.transform = Transform3D(basis, anchor - basis * Ranges.AXIS)

static func _angle(key: String, layer: int) -> float:
    return float(posmod(hash(key + "Crags" + str(layer + 1)), 360)) * PI / 180.

# 높은 재에서 보면 맵 바닥 기준으로 놓은 먼 산이 발밑으로 사라진다.
# 문 밖으로 보이는 방향에서만 네 산줄기의 마루를 차례로 높인다. 각 골의 바닥과
# 카메라는 고정하고, 메시를 짓기 전에 적용해 붓결과 광원이 새 비탈을 따르게 한다.
static func _skyline(layer: int, point: Vector3, key: String, at: Vector3, out: Vector3) -> float:
    var axis := point.rotated(Vector3.UP, _angle(key, layer)) - at
    axis.y = 0.0
    var blend := smoothstep(0.59, 0.88, axis.normalized().dot(out))
    var slope: float = [0.07, 0.13, 0.18, 0.235][layer]
    var target := at.y + axis.length() * slope
    return lerpf(1.0, maxf(1.0, target / Ranges.BELTS[layer].top), blend)

# One folded, notched blossom petal. Instances share this small mesh, and so
# does the blossom in the air (firstlight/blossom.gd).
static func petal() -> ArrayMesh:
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
    st.index()
    return st.commit()

static func _scatter(host, trees: Array):
    # Fallen petals only. Derive every placement from a planted cherry. Never
    # reshuffle another stand when a tree is removed, or seed from a camera.
    var groups := {}
    for row in trees:
        if not row[0].begins_with("cherry_"):
            continue
        var root: Vector2 = host.layout.foot(Vector2(row[1], row[2]))
        var rng := RandomNumberGenerator.new()
        rng.seed = hash(root)
        var cell := Vector2i((root / 32.).floor())
        for i in 18:
            var point := root + Vector2.from_angle(rng.randf()*TAU) * rng.randf_range(.8, 3.8)
            if not host.bounds.has_point(point) or host._reserve_cell(point).b > .5:
                continue
            var ground = host.ground
            var pos := Vector3(point.x, ground.height(point.x,point.y)+.018, point.y)
            var slope: Vector2 = host._slope(point)
            if slope.length() > .67:
                continue
            var normal := Vector3(-slope.x, 1., -slope.y).normalized()
            var basis := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, rng.randf()*TAU)
            var pose := Transform3D(basis.scaled(Vector3.ONE * rng.randf_range(.028,.057)), pos)
            var data := Color(rng.randf(), 0., 0.)
            if not groups.has(cell):
                groups[cell] = []
            groups[cell].append([pose, data])
    var mesh := petal()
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
        draw.visibility_range_end = 62.
        petals.add_child(draw)
