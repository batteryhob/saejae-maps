extends Node3D
## 맵에 선 관목. 자리는 plant/<맵>.json, 몸은 mesh/, 색과 철은 looks.json에서 읽는다. 나무와 풀의 장부는 보지 않는다.
##
## 거리마다 다른 그물 세 벌을 맵이 열릴 때 한 번만 세운다. 가까이와 중경은 군락마다, 원경은 넓은 칸마다 묶는다.
## 어느 그물이 설지는 셰이더가 그루마다 눈에서 잰 거리로 고르고 엔진은 묶음째 거른다. 걷는 동안 GDScript가 하는 일이 없다.
## 그림이다. 충돌도 판정도 만들지 않는다.
##
## 장부에는 산 종만 적는다. 불이 지난 맵(K, L)에서는 땅과 풀과 나무가 읽는 지도(season/dusk/burn.gd)를 함께 읽어
## 탄 자리의 그루를 탄 떨기로 바꿔 세운다. 지도가 바뀌어도 장부를 고칠 일이 없다.

const HOME := "res://art/shared/shrubs/"
const SHADER := preload("res://art/shared/shrubs/shrub.gdshader")
const PAPER := preload("res://art/shared/hanji.png")
const Wind := preload("res://art/shared/season/wind.gd")
const PARTS: Array[String] = ["wood", "leaf", "bloom", "fruit", "snow", "withered"]
const SHARED: Array[String] = ["snow", "withered"]  # 모든 종이 같은 물감을 쓰는 부위. 나머지는 옷마다 looks.json에 이름을 적는다
const REACH := Vector3(16.0, 38.0, 132.0)  # 가까이, 중경, 원경이 끝나는 거리(m)
const BLOCK := 40.0  # 원경을 묶는 칸(m)
const SINK := 0.03

static var _book := {}  # looks.json
static var _sizes := {}  # measure.json

var id := ""
var counts := {}  # 종마다 선 그루 수
var paints := {}  # 종 → [가까이와 중경의 재질, 원경의 재질]. 원경은 먹을 두르지 않아 한 번에 그린다. dusk.gd의 _scorch()도 읽는다
var _meshes := {}
var _ground


## host는 재질을 돌보는 쪽(grove.gd, D의 field.gd), parent는 그림이 매달리는 곳이다.
func grow(host: Node, parent: Node3D, map: String, ground) -> void:
	id = map
	name = "Thicket"
	_ground = ground
	parent.add_child(self)
	var file := HOME + "plant/%s.json" % id
	if not FileAccess.file_exists(file):
		push_error("Missing shrub planting table for map " + id)
		return
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	var began := Time.get_ticks_msec()
	var seasons := _helpers(host)
	var fire = null
	for helper in seasons:
		if helper.get("burn"):
			fire = helper.burn
	var stands := {}
	var blocks := {}
	for row: Array in plan.rows:
		var kind: String = row[0]
		var variant := int(row[1])
		var at := Vector2(row[2], row[3])
		var size: float = row[4]
		var tone := fposmod(float(hash(at)) * 0.618, 1.0)
		if fire and fire.at(at) > 0.42 + 0.30 * tone:  # 나무가 타는 문턱과 같다
			size = clampf(size * measure(id, kind, variant).tall / measure(id, "tan", variant).tall, 0.6, 1.25)
			kind = "tan"
		var key := "%s_%d" % [kind, variant]
		var plant := {"pose": _pose(at, size, row[5]), "slope": _slope(at), "tone": tone, "snow": 1.0}
		for helper in seasons:
			if helper.has_method(&"level"):  # 한겨울의 적설은 높이를 따라 깊어진다(frost.gd)
				plant.snow = lerpf(0.35, 1.0, helper.level(id, plant.pose.origin.y))
		stands.get_or_add(int(row[6]), {}).get_or_add(key, []).append(plant)
		blocks.get_or_add(Vector2i((at / BLOCK).floor()), {}).get_or_add(key, []).append(plant)
		counts[kind] = counts.get(kind, 0) + 1
	for kind: String in counts:
		_enlist(host, kind, seasons)
	for stand: Dictionary in stands.values():
		_batch(stand, 0)
		_batch(stand, 1)
	for block: Dictionary in blocks.values():
		_batch(block, 2)
	_meshes.clear()
	print("THICKET %s %d shrubs %s startup_ms=%d" % [id, plan.rows.size(), JSON.stringify(counts), Time.get_ticks_msec() - began])


func _slope(p: Vector2) -> Vector2:
	return Vector2(_ground.height(p.x + 0.5, p.y) - _ground.height(p.x - 0.5, p.y),
		_ground.height(p.x, p.y + 0.5) - _ground.height(p.x, p.y - 0.5)).limit_length(0.9)


func _pose(p: Vector2, size: float, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), Vector3(p.x, _ground.height(p.x, p.y) - SINK * size, p.y))


## 돌보는 쪽이 지닌 철의 붓. 셰이더를 그 철의 빛으로 돌리는 relight()로 알아본다(turn.gd).
func _helpers(host: Node) -> Array:
	var out := []
	for row: Dictionary in host.get_property_list():
		if row.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var helper = host.get(row.name)
			if helper is RefCounted and helper.has_method(&"relight"):
				out.append(helper)
	return out


## 종마다 재질 하나. 그 맵의 철이 셰이더를 돌리고 나무와 같은 먹을 두른 뒤,
## 걷는 이의 자리와 안개를 나무와 함께 받도록 돌보는 쪽의 장부에 올린다.
func _enlist(host: Node, kind: String, seasons: Array) -> void:
	var mat := paint(look(id, kind))
	Wind.dress(mat, id)
	for helper in seasons:
		mat.shader = helper.relight(mat.shader)
	var far: ShaderMaterial = mat.duplicate()
	paints[kind] = [mat, far]
	if "local_mats" in host:
		host.local_mats.append(mat)  # field.gd가 먹과 걷는 이의 자리를 챙긴다
		return
	host.paints["shrub_" + kind] = mat
	host.paints["shrub_%s_far" % kind] = far  # 먹만 두르지 않을 뿐 돌풍(frost/flurry.gd)은 가까이와 함께 받는다
	var line = host.ink.back(mat)
	if line:
		host.paints[line] = line


func _mesh(kind: String, tier: int, variant: String) -> ArrayMesh:
	var key := "%s_%s_%d_%s" % [kind, look(id, kind).get("dress", "leaf"), tier, variant]
	if not _meshes.has(key):
		# 불러온 그물은 맵끼리 나눠 쓰므로 재질은 사본에 건다.
		var mesh: ArrayMesh = load(HOME + "mesh/" + key + ".res").duplicate()
		mesh.surface_set_material(0, paints[kind][1 if tier == 2 else 0])
		_meshes[key] = mesh
	return _meshes[key]


func _batch(plants: Dictionary, tier: int) -> void:
	for key: String in plants:
		var kind := key.get_slice("_", 0)
		var list: Array = plants[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _mesh(kind, tier, key.get_slice("_", 1))
		mm.use_colors = true  # GL Compatibility에서는 흰 물감을 적어야 정점의 COLOR가 그대로 온다
		mm.use_custom_data = true
		mm.instance_count = list.size()
		var body := mm.mesh.get_aabb()
		var box := AABB()
		for i in list.size():
			var plant: Dictionary = list[i]
			mm.set_instance_transform(i, plant.pose)
			mm.set_instance_color(i, Color.WHITE)
			mm.set_instance_custom_data(i, Color(plant.slope.x, plant.slope.y, tier + 0.9 * plant.snow, plant.tone))
			box = plant.pose * body if i == 0 else box.merge(plant.pose * body)
		var view := MultiMeshInstance3D.new()
		view.multimesh = mm
		view.set_meta(&"catalog", "shrub_%s_%d_%s" % [kind, tier, key.get_slice("_", 1)])
		view.extra_cull_margin = 0.4
		if tier == 2:
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# 셰이더는 그루의 뿌리까지, 엔진은 묶음의 한가운데까지 잰다. 그 차이만큼 넉넉히 둔다.
		var spare := 0.5
		for plant: Dictionary in list:
			spare = maxf(spare, box.get_center().distance_to(plant.pose.origin) + 0.5)
		view.visibility_range_begin = maxf(0.0, REACH[tier - 1] - spare) if tier else 0.0
		view.visibility_range_end = REACH[tier] + spare
		add_child(view)


static func looks() -> Dictionary:
	if _book.is_empty():
		_book = JSON.parse_string(FileAccess.get_file_as_string(HOME + "looks.json"))
	return _book


## 그 맵의 옷을 입은 이 종의 크기. 배율 1일 때의 {tall 키, wide 뿌리에서 가지 끝까지} (m)
static func measure(map: String, kind: String, variant: int) -> Dictionary:
	if _sizes.is_empty():
		_sizes = JSON.parse_string(FileAccess.get_file_as_string(HOME + "measure.json"))
	return _sizes["%s_%s_%d" % [kind, look(map, kind).get("dress", "leaf"), variant]]


## 그 맵에서 이 종이 입는 옷. 철의 기본에 맵만의 것을 덮는다.
static func look(map: String, kind: String) -> Dictionary:
	var book := looks()
	var here: Dictionary = book.maps[map]
	var out: Dictionary = book.kinds[kind].duplicate()
	out.merge(book.seasons[here.season].get(kind, {}), true)
	out.merge(here.get("kinds", {}).get(kind, {}), true)
	if not out.has("snow_share"):
		out["snow_share"] = here.get("snow", 0.0)
	for part in PARTS:  # 빠지거나 잘못 적은 물감을 다른 색으로 메우지 않는다
		if part not in SHARED and not book.paints.has(out.get(part)):
			push_error("looks.json: %s맵 %s의 %s 물감이 없다(%s)" % [map, kind, part, out.get(part)])
	return out


static func dye(rows: Dictionary) -> PackedVector3Array:
	var book := looks()
	var out := PackedVector3Array()
	for part in PARTS:
		for hex: String in book.paints[part if part in SHARED else rows[part]]:
			var c := Color(hex)
			out.append(Vector3(c.r, c.g, c.b))
	return out


static func paint(rows: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("paper", PAPER)
	mat.set_shader_parameter("dye", dye(rows))
	mat.set_shader_parameter("share", Vector4(rows.get("leaf_share", 1.0), rows.get("bloom_share", 0.0), rows.get("fruit_share", 0.0), rows.get("snow_share", 0.0)))
	mat.set_shader_parameter("withered", rows.get("withered_share", 1.0))
	mat.set_shader_parameter("leaf_size", rows.get("leaf_size", 1.0))
	mat.set_shader_parameter("uneven", rows.get("uneven", 0.0))
	mat.set_shader_parameter("reach", REACH)
	return mat
