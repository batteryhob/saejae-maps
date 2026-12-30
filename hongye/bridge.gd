extends Node3D
## 홍예교의 +X는 길, Y=0은 보행면, Z는 폭 방향이다. 통행 판정는 맵에서 관리한다.

const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const Built = preload("res://art/shared/season/built.gd")
const PAVING = preload("res://art/shared/season/stone_link.gdshader")

const STONE := 0.62  # 자락에 앉히는 돌의 길이(m). 교대의 마름돌에 맞췄다
const LIP := 0.02  # 판정의 가장자리보다 내미는 폭. 끝을 디뎌도 발밑에 돌이 있다
const TUCK := 0.08  # 갓돌 밑으로 물리는 폭
# 돌을 깎는 자리를 위에서부터 적는다. [테두리에서 들인 폭, 판정에서 내려간 깊이, 붓의 농도]. 줄눈은 3 cm라 발 높이가 판정을 따른다.
const CUTS: Array[Vector3] = [Vector3(0.045, 0.0, 1.0), Vector3(0.0, 0.03, 0.82), Vector3(0.02, 0.07, 0.74), Vector3(0.03, 0.42, 0.60)]

@export var length_m: float
@export var width_m := 3.4


func _ready() -> void:
	var ink := Ink.new()
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		ink.trace(part, "boulder")
	Pigments.paint(self)
	var piece := get_parent()
	if not piece.is_in_group(&"piece"):
		return  # 단독 검수 시에는 원점에 놓는다.
	var stage := piece.get_parent().get_parent()
	for link: Dictionary in stage.data.links:
		if link.id == piece.get_meta(&"id"):
			_fit(link)
			_seat_toes(piece.get_node(^"solid"), stage.ground)
			break
	Built.settle(stage, self)


func _fit(link: Dictionary) -> void:
	var span: Vector3 = link.to - link.from
	var across := span.cross(Vector3.UP).normalized()
	# 길의 경사를 따르면서 교대의 수직축은 세운다.
	transform = Transform3D(Basis(span / length_m, Vector3.UP, across * link.w / width_m),
			(link.from + link.to) * 0.5)
	# 홍예교는 판석 줄눈을 생략하고 기존 길의 붓결, 이끼와 잔설을 잇는다.
	var paving := ShaderMaterial.new()
	paving.shader = PAVING
	paving.set_shader_parameter("paper", Pigments.INK_PAPER)
	paving.set_shader_parameter("span", Vector4(link.from.x, link.from.z, link.to.x, link.to.z))
	paving.set_shader_parameter("width", link.w)
	paving.set_shader_parameter("slab_joints", false)
	$Masonry/Deck.set_surface_override_material(0, paving)


# 지도의 판정은 상판 끝의 앞과 곁을 자락으로 감싼다. 모형이 상판의 폭에서 멈춘 B와 F는 곁의 자락이 비어 허공을 딛게 된다.
# 땅 위로 드러난 자락에만 판정의 면을 그대로 윗면으로 삼은 화강암을 앉힌다. A의 모형은 자락까지 깔려 있어 건너뛴다.
func _seat_toes(body: StaticBody3D, ground: RefCounted) -> void:
	if $Masonry/Deck.mesh.get_aabb().size.z > width_m + 1.0:
		return
	var faces: PackedVector3Array = global_transform.affine_inverse() * (body.get_child(0) as CollisionShape3D).shape.get_faces()
	var planes: Array[Plane] = []
	var plans: Array[PackedVector2Array] = []  # 한 평면에 놓인 삼각면은 위에서 본 한 장으로 묶는다
	for i in range(0, faces.size(), 3):
		var plane := Plane(faces[i], faces[i + 1], faces[i + 2])
		var middle := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
		if plane.normal.y < 0.5 or absf(middle.z) <= width_m * 0.5:
			continue  # 곁의 비탈만 남긴다. 상판과 앞자락은 모형이 덮는다
		var at := planes.find_custom(func(p: Plane) -> bool:
				return p.normal.distance_to(plane.normal) < 0.01 and absf(p.distance_to(middle)) < 0.01)
		if at < 0:
			at = planes.size()
			planes.append(plane)
			plans.append(PackedVector2Array())
		for k in 3:
			plans[at].append(Vector2(faces[i + k].x, faces[i + k].z))

	var chisel := SurfaceTool.new()
	chisel.begin(Mesh.PRIMITIVE_TRIANGLES)
	chisel.set_smooth_group(-1)
	var dice := RandomNumberGenerator.new()
	dice.seed = 15
	for n in planes.size():
		var plan := Geometry2D.offset_polygon(Geometry2D.convex_hull(plans[n]).slice(1), LIP, Geometry2D.JOIN_MITER)[0]
		var box := Rect2(plan[0], Vector2.ZERO)
		for p in plan:
			box = box.expand(p)
		var count := (box.size / STONE).round().max(Vector2.ONE)
		for row in int(count.x):
			var joint := 0.0
			for column in range(1, int(count.y) + 1):
				var next := 1.0 if column == int(count.y) else (column + dice.randf_range(-0.14, 0.14)) / count.y
				var low := box.position + box.size * Vector2(row / count.x, joint)
				var high := box.position + box.size * Vector2((row + 1) / count.x, next)
				joint = next
				for outline in Geometry2D.intersect_polygons(plan, [low, Vector2(high.x, low.y), high, Vector2(low.x, high.y)]):
					_hew(chisel, outline, planes[n], ground, dice)
	chisel.generate_normals()
	var mesh := chisel.commit()
	if mesh.get_surface_count() == 0:
		return  # 자락이 모두 땅에 묻혔다

	mesh.surface_set_material(0, $Masonry/Arch.mesh.surface_get_material(0))
	var stones := MeshInstance3D.new()
	stones.name = "Stones"
	stones.mesh = mesh
	var toes := Node3D.new()
	toes.name = "Toes"
	toes.add_child(stones)
	add_child(toes)
	Ink.new().trace(stones, "boulder")
	Pigments.paint(toes)


# 돌 하나. outline은 위에서 본 테두리다. 갓돌 밖에서 땅 위로 드러나는 데가 없으면 놓지 않는다.
# 땅에 닿지 않는 옆면은 CUTS의 끝에서 비탈 쪽으로 물러나며 박힌다.
func _hew(chisel: SurfaceTool, outline: PackedVector2Array, plane: Plane, ground: RefCounted, dice: RandomNumberGenerator) -> void:
	var half := width_m * 0.5
	var on := func(p: Vector2, down: float) -> Vector3:
		return Vector3(p.x, (plane.d - plane.normal.x * p.x - plane.normal.z * p.y) / plane.normal.y - down, p.y)
	var middle := Vector2.ZERO
	for p in outline:
		middle += p / outline.size()
	var bared := false
	for i in outline.size():
		for p: Vector2 in [outline[i], outline[i].lerp(outline[i - 1], 0.5), outline[i].lerp(middle, 0.5)]:
			var spot: Vector3 = global_transform * on.call(p, 0.0)
			bared = bared or absf(p.y) > half + 0.1 and spot.y > ground.height(spot.x, spot.z)
	if not bared:
		return
	if Plane(on.call(outline[0], 0.0), on.call(outline[1], 0.0), on.call(outline[2], 0.0)).normal.y < 0.0:
		outline.reverse()

	var lift := dice.randf_range(-0.010, 0.006)
	var rings: Array[PackedVector3Array] = []
	for cut in CUTS:
		var ring := PackedVector3Array()
		for p in outline:
			if absf(p.y) < half + LIP and cut.y > 0.0:
				ring.append(on.call(Vector2(p.x, signf(p.y) * half), cut.y + 0.02) + Vector3.BACK * signf(p.y) * -TUCK)
			else:
				ring.append(on.call(p.move_toward(middle, cut.x), cut.y + lift))
		rings.append(ring)
	var here: Vector3 = global_transform * on.call(middle, 0.0)
	var fall: Vector3 = ground.normal(here.x, here.z)
	var root := (Vector3(-fall.x, 0.0, -fall.z).normalized() + Vector3.DOWN) * 0.1
	var feet := PackedVector3Array()
	for p in rings[-1]:
		var foot := global_transform * p
		for _i in 40:
			if ground.height(foot.x, foot.z) > foot.y + 0.1:
				break
			foot += root
		feet.append(global_transform.affine_inverse() * foot)
	rings.append(feet)

	var wash := dice.randf_range(0.90, 1.0)
	var grain := Vector2(dice.randf(), dice.randf())
	var put := func(p: Vector3, tone: float) -> void:
		var c := pow(tone * wash, 1.85)  # 농도와 UV의 식은 tools/hongye/fit.py가 모형에 쓴 것과 같다
		chisel.set_color(Color(c, c, c))
		chisel.set_uv(Vector2(p.x + 0.5 * p.z, p.y + 0.91 * p.z) / Vector2(3.4, 4.5) + grain)
		chisel.add_vertex(p)
	for i in outline.size():
		var j := (i + 1) % outline.size()
		put.call(on.call(middle, lift), 1.0)
		put.call(rings[0][i], 1.0)
		put.call(rings[0][j], 1.0)
		for k in CUTS.size():
			var above := CUTS[k].z
			var below := CUTS[k + 1].z if k + 1 < CUTS.size() else 0.44
			for row: Array in [[k, i, above], [k + 1, i, below], [k + 1, j, below], [k, i, above], [k + 1, j, below], [k, j, above]]:
				put.call(rings[row[0]][row[1]], row[2])
