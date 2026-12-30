extends Node3D
## 굴과 기도 자리는 별개 조각이다. 기도 판정은 맵이 처음 정한 자리를 따른다.

const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const Vale = preload("res://art/shared/season/vale.gd")
const FLOOR = preload("res://grotto/floor.gdshader")
const MAT = preload("res://grotto/straw.gdshader")


var floor_lip := 2.66
var _bank: MeshInstance3D
var _triangles: TriangleMesh


func _ready() -> void:
	var piece := get_parent()
	var stage := piece.get_parent().get_parent() if piece and piece.is_in_group(&"piece") else null
	if has_node(^"Granite"):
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
		# 돌을 이어 돗자리 주위에도 한 뼘 이상 남긴다.
		if stage:
			for prop: Dictionary in stage.data.props:
				if prop.kind == "prayer":
					floor_lip = maxf(floor_lip, -to_local(stage.where(prop)).z + 1.05)
					break
		_ground_cover(stage, "StoneFloor", Vector2(3.84, 1.64 + floor_lip), 0.015, FLOOR)
	else:
		_ground_cover(stage, "Straw", Vector2(1.02, 1.24), 0.035, MAT)
	if not stage:
		return
	if not stage.snapshot().playable:
		await stage.playable
	var valley := stage.get_node_or_null(^"Pieces/ground/Skin/SeasonStudy")
	if valley:
		Vale.dress_tree(self, valley.vale)
		return
	# D는 뒤이어 한 물리 틱 뒤에 계절 지도를 넘긴다.
	var spring := stage.get_node_or_null(^"Pieces/ground/Skin/Dressing")
	if spring:
		await get_tree().physics_frame
		var land: ShaderMaterial = spring.shader_land
		Vale.dress_tree(self, {"map": land.get_shader_parameter("vale"),
				"bounds": land.get_shader_parameter("vale_bounds")})


# 돌바닥과 돗자리는 원래 지면을 따른다. 기도 자리와 통행 판정은 그대로 둔다.
func _ground_cover(stage: Node, title: String, size: Vector2, height: float, shader: Shader) -> void:
	var plain := PlaneMesh.new()
	plain.size = size
	plain.subdivide_width = ceili(size.x * 8.0)
	plain.subdivide_depth = ceili(size.y * 8.0)
	var arrays := plain.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		if shader == FLOOR:
			var x := points[i].x
			var z := points[i].z + 1.64 - size.y * .5
			# 굴 바깥으로 갈수록 좁아지는 자연석 앞마당. 모서리에 물린 결을 준다.
			var lip := 1.0 - smoothstep(-floor_lip, -floor_lip + 1.16, z)
			var yard := smoothstep(2.42, 4.8, -z)
			points[i].x *= 1.0 + yard * (-.19 + .041 * sin(z * 3.04 + x) + .022 * sin(z * 7.6 - x))
			points[i].z = z + lip * (.09 * x * x + .036 * sin(x * 5.2) + .018 * sin(x * 11.6))
		var p := to_global(points[i])
		var floor_y: float = stage.ground.height(p.x, p.z) if stage else p.y
		points[i].y = floor_y - p.y + height
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.set_shader_parameter("paper", Pigments.INK_PAPER)
	var patch := MeshInstance3D.new()
	patch.name = title
	patch.mesh = mesh
	patch.material_override = paint
	if shader == FLOOR:
		paint.set_shader_parameter("bed_size", size)
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(patch)

# 바깥은 산비탈과 같은 채색을 쓰고, 입구와 안쪽은 원본의 파인 결을 살린다.
func dress_bank(rock: Material) -> void:
	if _bank:
		_bank.material_override = rock
		Ink.new().trace(_bank, "boulder")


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


# 활착 위치를 모두 정한 뒤 돗자리와 돌바닥 쪽으로 기운 풀까지 덜어낸다.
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
