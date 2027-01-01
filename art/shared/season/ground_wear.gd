extends RefCounted
## 지형에 남은 발자국과 밑동의 흙빛. 건물 좌표로 모양을 잡고 현장의 지면에만 붙인다.
enum Site { PAVILION, SHRINE, LAMP, POST, GUARDIAN }
const PAINT := preload("ground_wear.gdshader")
const PAPER := preload("res://art/shared/hanji.png")
# 가로, 깊이, 앞쪽(+Z)으로 옮길 거리. 계단과 사당 문 앞은 사람이 서는 자리까지.
const PATCH := {
	Site.PAVILION: Vector3(6.3, 7.0, .72),
	Site.SHRINE: Vector3(3.1, 3.6, .76),
	Site.LAMP: Vector3(2., 2., 0.),
	Site.POST: Vector3(1.16, 1.16, 0.),
	Site.GUARDIAN: Vector3(1.4, 1.4, 0.),
}


static func lay(host: Node3D, ground_y: Callable, site: Site) -> void:
	var size: Vector3 = PATCH[site]
	var plane := PlaneMesh.new()
	plane.size = Vector2(size.x, size.y)
	plane.subdivide_width = ceili(size.x / .16) - 1
	plane.subdivide_depth = ceili(size.y / .16) - 1
	var arrays := plane.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var valid := PackedByteArray()
	var scale_y := host.global_basis.y.length()
	for i in points.size():
		points[i].z += size.z
		var at := host.to_global(points[i])
		var rise: float = ground_y.call(at.x, at.z) - at.y
		var supported := is_finite(rise) and absf(rise) < 1.35
		valid.append(int(supported))
		if supported:
			points[i].y = (rise + .016) / scale_y

	# 낭떠러지 너머와 단차를 잇지 않는다. 처마 밖에 흙이 늘어지지 않게 한다.
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		if not (valid[a] and valid[b] and valid[c]):
			continue
		var normal := (points[b] - points[a]).cross(points[c] - points[a]).normalized()
		if absf(normal.y) < .64:
			continue
		kept.append(a)
		kept.append(b)
		kept.append(c)
	if kept.is_empty():
		return
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = kept
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var paint := ShaderMaterial.new()
	paint.shader = PAINT
	paint.render_priority = -7  # 촛불이 땅에 번지는 빛 아래
	paint.set_shader_parameter("paper", PAPER)
	paint.set_shader_parameter("site", site)
	var soil := MeshInstance3D.new()
	soil.name = "GroundWear"
	soil.mesh = mesh
	soil.material_override = paint
	soil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	soil.visibility_range_end = 43.
	host.add_child(soil)
