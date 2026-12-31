extends Node3D
## 가랑잎골 구름다리 두 곳. 로컬 +X가 건너는 방향이고 마루 윗면의 가운데가 원점이다.
const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const Built = preload("res://art/shared/season/built.gd")
const Span := preload("res://hongye/span.gd")
const WIDTH := 3.2


func _ready() -> void:
	var piece := get_parent()
	var stage: Node
	if piece and piece.is_in_group(&"piece"):
		stage = piece.get_parent().get_parent()
		for link: Dictionary in stage.data.links:
			if link.id == piece.get_meta(&"id"):
				var run: Vector3 = link.to - link.from
				var length := run.slide(Vector3.UP).length()
				var across := run.cross(Vector3.UP).normalized()
				# 걸음은 경사를 따르고 기둥은 중력 방향을 지킨다.
				transform = Transform3D(Basis(run / length, Vector3.UP, across * link.w / WIDTH),
						(link.from + link.to) * 0.5)
				_landings(link)
				break
	var ink := Ink.new()
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		# 기둥과 초석, 발판 양옆을 따라가는 보가 한 채의 바깥 윤곽이다. 밧줄과 매듭은 낱개로 두르지 않고,
		# 발판의 이음마다 검은 가로줄을 만들지 않는다.
		if part.name in [&"Posts", &"Beams", &"Piers"]:
			ink.trace(part, "boulder", false, self)
	Pigments.paint(self)
	if stage:
		Built.settle(stage, self)


# 진입 비탈 가운데는 모형의 통나무 문지방이 덮는다. 양옆의 돌만 그린다.
func _landings(link: Dictionary) -> void:
	var faces := global_transform.affine_inverse() * Span.landings(link)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		if maxf(absf(a.z), maxf(absf(b.z), absf(c.z))) <= WIDTH * 0.5 + 0.001:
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
