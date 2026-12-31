extends Node3D
## 가랑잎골 동쪽. 로컬 +X가 건너는 방향이고 마루 윗면의 가운데가 원점이다.
const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const Built = preload("res://art/shared/season/built.gd")
const LENGTH := 67.26812
const WIDTH := 3.2


func _ready() -> void:
	var piece := get_parent()
	var stage: Node
	if piece and piece.is_in_group(&"piece"):
		stage = piece.get_parent().get_parent()
		for link: Dictionary in stage.data.links:
			if link.id == piece.get_meta(&"id"):
				var run: Vector3 = link.to - link.from
				var across := run.cross(Vector3.UP).normalized()
				# 걸음은 경사를 따르고 기둥은 중력 방향을 지킨다.
				transform = Transform3D(Basis(run / LENGTH, Vector3.UP, across * link.w / WIDTH),
						(link.from + link.to) * 0.5)
				_landings(piece.get_node(^"solid"))
				break
	var ink := Ink.new()
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		# 발판의 이음마다 검은 가로줄을 만들지 않는다.
		if part.name in [&"Posts", &"Ropes", &"Beams", &"Piers"]:
			ink.trace(part, "boulder")
	Pigments.paint(self)
	if stage:
		Built.settle(stage, self)


# 양끝의 경사와 폭이 다르므로 원래 발판의 비탈을 그대로 옮긴다.
# 중앙을 가로지르는 긴 판석은 그리지 않는다. 충돌과 통행은 지도에서 맡는다.
func _landings(body: StaticBody3D) -> void:
	var shape := (body.get_child(0) as CollisionShape3D).shape as ConcavePolygonShape3D
	var faces := global_transform.affine_inverse() * shape.get_faces()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		if signf(a.x) != signf(b.x) or signf(a.x) != signf(c.x):
			continue
		var n := Plane(a, b, c).normal
		if n.y < -0.01 or (absf(a.x - b.x) < 0.001 and absf(a.x - c.x) < 0.001):
			continue
		var u := Vector3.UP.cross(n).normalized() if absf(n.y) < 0.999 else Vector3.RIGHT
		for p: Vector3 in [a, b, c]:
			var shade := clampf(0.91 + 0.23 * p.y, 0.48, 0.94)
			tool.set_color(Color(shade, shade, shade))
			tool.set_uv(Vector2(p.dot(u), p.dot(n.cross(u))) / 1.65)
			tool.add_vertex(p)
	tool.generate_normals()
	var stones := MeshInstance3D.new()
	stones.name = "Stones"
	stones.mesh = tool.commit()
	stones.mesh.surface_set_material(0, $Span/Piers.mesh.surface_get_material(0))
	add_child(stones)
