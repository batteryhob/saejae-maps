extends Node3D
## 홍예교의 +X는 길, Y=0은 보행면, Z는 폭 방향이다. 통행 판정은 맵에서 관리한다.

const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const Built = preload("res://art/shared/season/built.gd")
const Course = preload("res://hongye/paving.gd")
const PAVING = preload("res://art/shared/season/stone_link.gdshader")

const STONE := 0.65  # 자락에 앉히는 돌의 길이(m). 교대의 마름돌에 맞췄다
const LIP := 0.02  # 판정의 가장자리보다 내미는 폭. 끝을 디뎌도 발밑에 돌이 있다
const TUCK := 0.08  # 갓돌 밑으로 물리는 폭
const BEVEL := 0.02  # 돌의 선 모서리를 접는 폭. 맞닿은 두 돌 사이에 줄눈이 선다
const LEAN := 0.7  # 땅에 닿지 않는 밑동을 비탈의 법선보다 아래로 숙이는 몫
const SEAM := 0.35  # 줄눈 속이 먹을 더 머금는 몫
# 돌을 깎는 자리를 위에서부터 적는다. [테두리에서 들인 폭, 판정에서 내려간 깊이]
const CUTS: Array[Vector2] = [Vector2(0.02, 0.0), Vector2(0.0, 0.02), Vector2(0.0, 0.30)]

@export var length_m: float
@export var width_m := 3.4


func _ready() -> void:
	Course.bed($Masonry/Deck, length_m, width_m)
	Course.bed($Masonry/Arch, length_m, width_m)
	var ink := Ink.new()
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		ink.trace(part, "boulder", false, self)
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
	# 박석 밑과 양쪽 들목에서는 기존 길의 가로 줄눈을 끈다.
	var paving := ShaderMaterial.new()
	paving.shader = PAVING
	paving.set_shader_parameter("paper", Pigments.INK_PAPER)
	paving.set_shader_parameter("span", Vector4(link.from.x, link.from.z, link.to.x, link.to.z))
	paving.set_shader_parameter("width", link.w)
	paving.set_shader_parameter("slab_joints", false)
	$Masonry/Deck.set_surface_override_material(0, paving)
	Course.new().lay(self, length_m, width_m, span.y)


# 지도의 판정은 상판 끝의 앞과 곁을 자락으로 감싼다. 모형이 상판의 폭에서 멈춘 B와 F는 곁의 자락이 비어 허공을 딛게 된다.
# 땅 위로 드러난 자락에만 판정의 면을 그대로 윗면으로 삼은 화강암을 앉힌다. A의 모형은 자락까지 깔려 있어 건너뛴다.
func _seat_toes(body: StaticBody3D, ground: RefCounted) -> void:
	if $Masonry/Deck.mesh.get_aabb().size.z > width_m + 1.0:
		return
	var faces: PackedVector3Array = global_transform.affine_inverse() * (body.get_child(0) as CollisionShape3D).shape.get_faces()
	var ears := {}  # 상판의 네 귀 → 그 귀의 곁을 덮는 삼각면
	for i in range(0, faces.size(), 3):
		var middle := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
		if Plane(faces[i], faces[i + 1], faces[i + 2]).normal.y > 0.5 and absf(middle.z) > width_m * 0.5:
			var ear := Vector2(signf(middle.x), signf(middle.z))
			ears[ear] = ears.get(ear, PackedVector3Array()) + faces.slice(i, i + 3)

	var chisel := SurfaceTool.new()
	chisel.begin(Mesh.PRIMITIVE_TRIANGLES)
	chisel.set_smooth_group(-1)
	var dice := RandomNumberGenerator.new()
	dice.seed = 15
	for ear: Vector2 in ears:
		_line_up(chisel, ears[ear], ear * Vector2(length_m, width_m) * 0.5, ground, dice)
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
	Ink.new().trace(stones, "boulder", false, self)
	Pigments.paint(toes)


# 한 귀에서 땅 위로 드러난 자리를 찾고, 그 긴 쪽을 따라 돌을 한 줄로 늘어놓는다. crest는 위에서 본 상판의 귀퉁이다.
func _line_up(chisel: SurfaceTool, faces: PackedVector3Array, crest: Vector2, ground: RefCounted, dice: RandomNumberGenerator) -> void:
	var slopes: Array[Plane] = []
	var corners := PackedVector2Array()
	for i in range(0, faces.size(), 3):
		slopes.append(Plane(faces[i], faces[i + 1], faces[i + 2]))
		for k in 3:
			corners.append(Vector2(faces[i + k].x, faces[i + k].z))
	var plan := Geometry2D.offset_polygon(Geometry2D.convex_hull(corners).slice(1), LIP, Geometry2D.JOIN_MITER)[0]
	var reach := Vector2.ZERO
	for p in plan:
		reach = reach.max((p - crest).abs() * 10.0)
	var bare := Rect2()
	var gap := 0.0
	var fall := Vector3.UP  # 가장 높이 뜬 자리의 땅이 보는 쪽
	for x in range(-int(reach.x), int(reach.x) + 1):
		for z in range(1, int(reach.y) + 1):
			var p := crest + crest.sign() * Vector2(x, z) * 0.1
			if not Geometry2D.is_point_in_polygon(p, plan):
				continue
			var spot := global_transform * _on(slopes, p)
			var open: float = spot.y - ground.height(spot.x, spot.z)
			if open <= 0.0:
				continue
			bare = bare.expand(p) if gap > 0.0 else Rect2(p, Vector2.ZERO)
			if open > gap:
				gap = open
				fall = ground.normal(spot.x, spot.z)
	if gap == 0.0:
		return

	bare = bare.grow(0.15)  # 테두리는 땅에 묻는다
	var along := bare.size.max_axis_index()
	var count := maxi(1, roundi(bare.size[along] / STONE))
	var root := (Vector3.DOWN * LEAN - fall).normalized() * 0.1
	var low := bare.position
	for n in range(1, count + 1):
		var high := bare.end
		if n < count:
			high[along] = bare.position[along] + bare.size[along] * (n + dice.randf_range(-0.12, 0.12)) / count
		for outline in Geometry2D.intersect_polygons(plan, [low, Vector2(high.x, low.y), high, Vector2(low.x, high.y)]):
			_hew(chisel, outline, plan, slopes, root, ground, dice)
		low[along] = high[along]


# 위에서 본 점의 판정 높이. 앞 비탈과 곁 비탈이 겹치면 낮은 쪽이다.
static func _on(slopes: Array[Plane], p: Vector2) -> Vector3:
	var y := INF
	for s in slopes:
		y = minf(y, (s.d - s.normal.x * p.x - s.normal.z * p.y) / s.normal.y)
	return Vector3(p.x, y, p.y)


# 돌 하나. outline은 위에서 본 테두리다. 그 변의 바깥이 아직 plan이면 옆 돌과 맞닿은 자리라 접힌 모서리를 줄눈으로 칠한다.
# 땅에 닿지 않는 밑동은 한 귀의 돌이 모두 root를 따라 물러나며 비탈에 박힌다. 돌 사이가 벌어지지 않는다.
func _hew(chisel: SurfaceTool, outline: PackedVector2Array, plan: PackedVector2Array, slopes: Array[Plane], root: Vector3, ground: RefCounted, dice: RandomNumberGenerator) -> void:
	if Geometry2D.is_polygon_clockwise(outline):
		outline.reverse()
	var hip := signf(outline[0].x) * length_m * 0.5 if slopes.size() > 1 else INF  # 앞과 곁의 비탈이 만나는 줄
	var middle := Vector2.ZERO
	var rim := PackedVector2Array()
	var seams := PackedFloat32Array()
	var crease := PackedVector2Array()
	for i in outline.size():
		var p := outline[i]
		var q := outline[(i + 1) % outline.size()]
		var bevel := minf(BEVEL, p.distance_to(q) * 0.4)
		middle += p / outline.size()
		rim.append(p.move_toward(q, bevel))
		if (p.x - hip) * (q.x - hip) < 0.0:
			var fold := p.lerp(q, inverse_lerp(p.x, q.x, hip))
			crease.append(fold)
			if minf(fold.distance_to(p), fold.distance_to(q)) > BEVEL * 2.0:
				rim.append(fold)
		rim.append(q.move_toward(p, bevel))
		var beyond := (p + q) * 0.5 + (q - p).orthogonal().normalized() * 0.01
		var seam := SEAM if Geometry2D.is_point_in_polygon(beyond, plan) else 0.0
		while seams.size() < rim.size():
			seams.append(seam)
	if crease.size() == 2:
		middle = (crease[0] + crease[1]) * 0.5  # 윗면을 두 비탈이 만나는 줄에서 접는다

	var half := width_m * 0.5
	var lift := dice.randf_range(-0.006, 0.004)
	var rings: Array[PackedVector3Array] = []
	for cut in CUTS:
		var down := Vector3.DOWN * cut.y
		var ring := PackedVector3Array()
		for p in rim:
			var side := signf(p.y)
			var q := p.move_toward(middle, cut.x)
			if absf(p.y) > half + LIP:
				ring.append(_on(slopes, q) + down + Vector3.UP * (lift if cut.y < 0.1 else 0.0))
			elif cut.y == 0.0:
				ring.append(_on(slopes, Vector2(q.x, side * (half + 0.03))))
			else:  # 갓돌 밑으로 물린다
				ring.append(_on(slopes, Vector2(q.x, side * half)) + down + Vector3(0.0, -0.02, -side * TUCK))
		rings.append(ring)
	var feet := PackedVector3Array()
	for p in rings[-1]:
		var foot := global_transform * p
		for _i in 40:
			foot += root
			if ground.height(foot.x, foot.z) > foot.y + 0.1:
				break
		feet.append(global_transform.affine_inverse() * foot)
	rings.append(feet)

	var wash := dice.randf_range(0.92, 1.0)
	var grain := Vector2(dice.randf(), dice.randf())
	var put := func(p: Vector3, shade: float) -> void:
		var c := pow((0.96 - shade - 0.14 * smoothstep(0.4, 4.0, -p.y)) * wash, 1.85)  # 농도와 UV의 식은 tools/hongye/fit.py와 같다
		chisel.set_color(Color(c, c, c))
		chisel.set_uv(Vector2(p.x + 0.5 * p.z, p.y + 0.91 * p.z) / Vector2(3.4, 4.5) + grain)
		chisel.add_vertex(p)
	for i in rim.size():
		var j := (i + 1) % rim.size()
		put.call(_on(slopes, middle) + Vector3.UP * lift, 0.0)
		put.call(rings[0][i], 0.0)
		put.call(rings[0][j], 0.0)
		for k in CUTS.size():
			var out := (rings[k + 1][j] - rings[k][i]).cross(rings[k + 1][i] - rings[k][j]).normalized()
			var under := 0.15 * smoothstep(0.1, 0.8, -out.y)
			for at: Vector2i in [Vector2i(k, i), Vector2i(k + 1, i), Vector2i(k + 1, j), Vector2i(k, i), Vector2i(k + 1, j), Vector2i(k, j)]:
				put.call(rings[at.x][at.y], under + (seams[at.y] if at.x > 0 else 0.0))
