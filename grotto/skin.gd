extends Node3D
## 굴과 기도 자리는 별개 조각이다. 기도 판정은 맵이 처음 정한 자리를 따른다.

const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const Built = preload("res://art/shared/season/built.gd")
const Candles = preload("res://grotto/candles.gd")
const Fringe = preload("res://art/shared/season/fringe.gd")
const FLOOR = preload("res://grotto/floor.gdshader")


var floor_lip := 2.66
var _bank: MeshInstance3D
var _triangles: TriangleMesh


func _ready() -> void:
	var piece := get_parent()
	var stage := piece.get_parent().get_parent() if piece and piece.is_in_group(&"piece") else null
	var ink := Ink.new()
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		ink.trace(part, "boulder")
	Pigments.paint(self)
	if "bank_mesh" in piece and piece.bank_mesh:
		transform = piece.place
		_bank = MeshInstance3D.new()
		_bank.name = "Mountainside"
		_bank.mesh = piece.bank_mesh
		add_child(_bank)
		_triangles = TriangleMesh.new()
		_triangles.create_from_faces(_bank.mesh.get_faces())
	elif stage:
		for row: Dictionary in stage.data.solids:
			if row.id == piece.get_meta(&"id"):
				var at: Array = row.at[0]
				position = Vector3(at[0], at[1], at[2])
				rotation_degrees.y = at[3]
				break
	# A·D·G·H는 기도 자리가 문턱보다 앞쪽에 있다. 기존 상호작용 지점까지
	# 돌을 이어 기도할 때 발밑에 풀이 비치지 않게 한다.
	if stage:
		for prop: Dictionary in stage.data.props:
			if prop.kind == "prayer":
				floor_lip = maxf(floor_lip, -to_local(stage.where(prop)).z + 1.05)
				break
	_floor(stage)
	if not stage:
		return
	var at := global_position
	var back := to_global(Vector3(0.0, 0.0, Candles.DEEP))
	add_child(Candles.light(Vector4(at.x, at.y, at.z, global_rotation.y),
			stage.ground.height(back.x, back.z) - at.y, stage.has_node(^"Pieces/ground/Skin/FirstLight")))
	await Built.settle(stage, self)
	if _bank:
		Fringe.sow(stage, self, _tufts(stage))


# 암반이 땅에 묻히는 선을 따라 붙는 풀과 입구 위 턱에 뿌리내린 몇 포기. 입구와 돌바닥은 비운다.
func _tufts(stage: Node) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:grotto" % stage.data.map)
	var rows := []
	for side: float in [-1.0, 1.0]:
		for i in 28:
			var turn := side * lerpf(0.66, 2.0, (i + rng.randf()) / 28.0)  # 입구 앞이 0, 옆이 1.57
			var way := Vector3(sin(turn), 0.0, -cos(turn))
			var out := _foot(stage, way)
			if out < 0.0:
				continue
			var spot := way * (out + rng.randf_range(0.02, 0.5))
			if absf(spot.x) < 2.3 and spot.z < 0.0:
				continue
			var at := to_global(spot)
			var foot = Fringe.root(stage, at.x, at.z)
			var tall := absf(turn) > 0.95 and rng.randf() < 0.34
			if foot != null and stage.has_floor(Vector3(at.x, foot.y + 0.05, at.z)):
				rows.append([Fringe.pick(stage, rng, tall), foot, rng.randf_range(0.58, 0.96), rng.randf() * TAU])
	for i in 22:
		var top := _triangles.intersect_ray(Vector3(rng.randf_range(-2.7, 2.7), 14.0, rng.randf_range(-1.6, 2.6)), Vector3.DOWN)
		if top.is_empty() or absf(top.normal.y) < 0.74:
			continue
		rows.append([Fringe.pick(stage, rng, i % 4 == 0), to_global(top.position) + Vector3.DOWN * 0.06,
				rng.randf_range(0.55, 0.9), rng.randf() * TAU])
	return rows


# 그 방향에서 바위가 땅 밑으로 들어가는 거리(m). 바깥에서 굴 쪽으로 다가가며 찾는다.
func _foot(stage: Node, way: Vector3) -> float:
	var r := 9.0
	while r > 2.0:
		var p := way * r
		var hit := _triangles.intersect_ray(Vector3(p.x, 14.0, p.z), Vector3.DOWN)
		if not hit.is_empty():
			var at := to_global(p)
			if to_global(hit.position).y > stage.ground.height(at.x, at.z) + 0.06:
				return r + 0.1
		r -= 0.1
	return -1.0


# 입구 폭 바깥쪽에도 여유를 둔다. 지면과 겹친 가장자리는 기존 흙과 눈이 드러난다.
func _floor(stage: Node) -> void:
	var size := Vector2(8.8, 2.0 + floor_lip + 1.65)
	var plain := PlaneMesh.new()
	plain.size = size
	plain.subdivide_width = ceili(size.x * 8.0)
	plain.subdivide_depth = ceili(size.y * 8.0)
	var arrays := plain.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i].z += 2.0 - size.y * .5
		var p := to_global(points[i])
		var floor_y: float = stage.ground.height(p.x, p.z) if stage else p.y
		points[i].y = floor_y - p.y + .015
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var paint := ShaderMaterial.new()
	paint.shader = FLOOR
	paint.render_priority = -8
	paint.set_shader_parameter("paper", Pigments.INK_PAPER)
	paint.set_shader_parameter("lip", floor_lip)
	var patch := MeshInstance3D.new()
	patch.name = "StoneFloor"
	patch.mesh = mesh
	patch.material_override = paint
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(patch)


# 바깥은 산비탈과 같은 채색을 쓰고, 입구와 안쪽은 원본의 파인 결을 살린다.
func dress_bank(rock: Material) -> void:
	if _bank:
		_bank.material_override = rock
		Ink.new().trace(_bank, "ground")


func reserves_tree_root(world: Vector3) -> bool:
	if not _bank:
		return false
	var p := to_local(world)
	if absf(p.x) < 2.64 and absf(p.z) < 2.6:
		return true
	if not _bank.get_aabb().grow(.36).has_point(p):
		return false
	for d: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		var start := p + d * .34
		if _triangles.intersect_ray(start - Vector3.UP * .12, Vector3.UP):
			return true
	return false


# 활착 위치를 모두 정한 뒤 돌바닥 쪽으로 기운 풀까지 덜어낸다.
# 경사면 위의 풀은 남긴다. 근경과 중경이 공유하는 앞부분의 개수도 함께 줄인다.
func clear_floor_plants(tables: Dictionary, starts: Dictionary, removed: Dictionary,
		tile := Rect2()) -> void:
	if tile.has_area() and not tile.grow(floor_lip + 2.0).has_point(Vector2(global_position.x, global_position.z)):
		return
	var local := global_transform.affine_inverse()
	for key: String in tables.keys():
		var kind := key.get_slice("_", 0)
		if kind not in ["grass", "silver", "reed", "fern", "clubmat", "rockfern", "azalea",
				"rhodo", "hosta", "daylily", "flower", "yellow", "berry"]:
			continue
		var poses: Array = tables[key]
		for i in range(poses.size() - 1, -1, -1):
			var pose: Transform3D = poses[i]
			var p := local * pose.origin
			if absf(p.y) > 0.9 or absf(p.x) > 2.36 or p.z < -floor_lip - 0.45 or p.z > 2.08:
				continue
			poses.remove_at(i)
			if i < starts.get(key, 0):
				starts[key] -= 1
			removed[kind] = removed.get(kind, 0) + 1
		if poses.is_empty():
			tables.erase(key)
			starts.erase(key)
