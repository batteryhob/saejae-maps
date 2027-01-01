extends RefCounted
## 지형을 따르는 모닥불 재와 더미 밑 바림. 부모는 수직축 회전과 배율만 적용한다.
const LIFT := .012


static func mesh(root: Node3D, ground: RefCounted, width: float, subdivisions: int) -> ArrayMesh:
	var pad := PlaneMesh.new()
	pad.size = Vector2.ONE * width
	pad.subdivide_width = subdivisions
	pad.subdivide_depth = subdivisions
	var arrays := pad.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var vertical_scale := root.global_basis.y.y
	for i in points.size():
		var p := root.to_global(points[i])
		# 지물의 배율과 무관하게 바닥에서 항상 같은 거리만큼 띄운다.
		points[i].y = (ground.height(p.x, p.z) - p.y + LIFT) / vertical_scale
	arrays[Mesh.ARRAY_VERTEX] = points
	var wash := ArrayMesh.new()
	wash.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return wash
