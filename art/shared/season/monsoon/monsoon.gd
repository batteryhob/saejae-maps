extends Node3D
## 3스테이지의 장마. G는 흐린 날, H는 부슬비, I는 폭우다. 걷는 이가 오르는 높이를 따라 구름, 비, 젖은 정도가 이어지고
## 맵과 맵은 문에서 같은 날씨로 만난다. 내려오면 그만큼 되돌아간다.
## SeasonStudy가 다 선 뒤 그 재질의 셰이더를 비에 젖은 사본으로 돌리고(wet.gd), 하늘과 빛을 바꾸고, 비를 세운다.
## 그림에만 닿는다. 지형, 충돌, 심은 자리와 수, 물길, 저장은 읽지도 고치지도 않는다.

const Wet := preload("res://art/shared/season/monsoon/wet.gd")
const SKY := preload("res://art/shared/season/monsoon/sky.gdshader")
const RAIN := preload("res://art/shared/season/monsoon/rain.gdshader")
const SPLASH := preload("res://art/shared/season/monsoon/splash.gdshader")
const PAPER := preload("res://art/shared/hanji.png")

# 맵의 가장 낮은 문에서 가장 높은 문까지를 0..1로 보고, 그 자리의 구름, 비, 젖은 정도를 적는다.
# G의 끝은 H의 처음과, H의 끝은 I의 처음과 같은 값이어야 한다.
const DAYS := {
	"g": [Vector4(0.0, 0.90, 0.0, 0.0), Vector4(0.45, 0.95, 0.0, 0.0), Vector4(0.86, 1.0, 0.0, 0.05), Vector4(1.0, 1.0, 0.16, 0.25)],
	"h": [Vector4(0.0, 1.0, 0.16, 0.25), Vector4(0.07, 1.0, 0.30, 0.5), Vector4(1.0, 1.0, 0.48, 0.85)],
	"i": [Vector4(0.0, 1.0, 0.48, 0.85), Vector4(0.07, 1.0, 0.78, 1.0), Vector4(0.3, 1.0, 1.0, 1.0), Vector4(1.0, 1.0, 1.0, 1.0)],
}
const EASE := 3.0  # 날씨가 자리를 따라잡는 시간(s)
const NEAR := 5000  # 폭우에서 카메라 둘레에 서는 빗줄기의 수
const FAR := 12000  # 깊이를 알리는 먼 비
const DROPS := 1200  # 땅에 튀는 빗방울

var now := Vector3.ZERO  # 구름, 비, 젖은 정도
var wet: Wet
var study: Node
var stage: Node3D
var low := 0.0  # 가장 낮은 문과 가장 높은 문의 높이(m)
var high := 1.0

var _shown := Vector3.INF  # 재질에 마지막으로 넘긴 날씨
var _soaked := {}  # 날씨를 받는 재질
var _met: Array = []  # 아직 살피지 않은 그림. 걸으면서 새로 서는 구획이 여기 모인다
var _clock := 0.0
var _fallen := Vector3.ZERO  # 비가 지금까지 떨어진 거리(m)
var _suns := []  # [빛, 맑은 날의 세기]
var _air: Environment
var _clear := {}  # 맑은 날의 공기
var _river: Node  # 물에 잠겼는지는 물이 안다
var _rain: Node3D
var _near: MultiMeshInstance3D
var _far: MultiMeshInstance3D
var _drops: MultiMeshInstance3D


func _ready() -> void:
	study = get_node("../SeasonStudy")
	process_priority = 1  # 새로 선 구획의 재질을 그 프레임에 적신다


func _process(delta: float) -> void:
	if not study.built:
		return
	var first := wet == null
	if first:
		_begin()
	var want := at_height(stage.player.global_position.y)
	now = want if first or now.distance_to(want) < 0.001 else now.lerp(want, 1.0 - exp(-delta / EASE))
	if _soak_met() or now.distance_to(_shown) > 0.0015:
		_show()
	_fall(delta)


## 그 높이의 날씨
func at_height(y: float) -> Vector3:
	var t := clampf(inverse_lerp(low, high, y), 0.0, 1.0)
	var days: Array = DAYS[study.index]
	for i in range(1, days.size()):
		var a: Vector4 = days[i - 1]
		var b: Vector4 = days[i]
		if t <= b.x:
			var s := a.lerp(b, inverse_lerp(a.x, b.x, t))
			return Vector3(s.y, s.z, s.w)
	return Vector3.ZERO


## 하늘과 산이 가라앉은 정도. G 들머리가 0에 가깝고 폭우가 1이다. 구름이 다 덮이며 조금, 빗발이 굵어지며 마저 어두워진다.
static func gloom(day: Vector3) -> float:
	return 0.2 * smoothstep(0.85, 1.0, day.x) + 0.8 * (1.0 - pow(1.0 - clampf(day.y, 0.0, 1.0), 1.7))


func _begin() -> void:
	global_transform = Transform3D.IDENTITY
	stage = study.stage
	wet = Wet.new()
	low = INF
	high = -INF
	for row: Dictionary in stage.data.props:
		if row.kind in ["start", "portal", "gate"]:
			low = minf(low, row.pos.y)
			high = maxf(high, row.pos.y)
	_overcast()
	_pour()
	var sunk: ShaderMaterial = _river.deep  # 카메라가 물에 잠긴 동안만 수면 뒤에 서므로 아래에서 만나지 못한다
	while sunk:
		_soak(sunk)
		sunk = sunk.next_pass
	_met = stage.find_children("*", "GeometryInstance3D", true, false)
	get_tree().node_added.connect(_meet)


# 젖는 것 -------------------------------------------------------------------

func _meet(node: Node) -> void:
	if node is GeometryInstance3D:
		_met.append(node)


## 새로 선 그림의 재질을 적신다. 하나라도 새것이 있으면 참이다.
func _soak_met() -> bool:
	if _met.is_empty():
		return false
	var before := _soaked.size()
	for view in _met:
		if not is_instance_valid(view) or not stage.is_ancestor_of(view):
			continue
		_soak(view.material_override)
		var mesh: Mesh = null
		if view is MeshInstance3D:
			mesh = view.mesh
			for i: int in view.get_surface_override_material_count():
				_soak(view.get_surface_override_material(i))
		elif view is MultiMeshInstance3D and view.multimesh:
			mesh = view.multimesh.mesh
		if mesh:
			for i: int in mesh.get_surface_count():
				_soak(mesh.surface_get_material(i))
	_met.clear()
	return _soaked.size() > before


## 산수 붓을 쓰는 재질이면 젖은 사본으로 돌린다. 몸에 딸린 먹선은 몸을 적신 뒤 새로 뜬다.
## 그대로 두는 것은 셋이다. 파일에서 온 재질(다른 맵도 함께 쓴다), 글로 만든 셰이더(기물의 것이고 turn.gd가 경로로
## 가르지 못한다), 먹선만 긋는 셰이더.
func _soak(material: Material) -> void:
	var paint := material as ShaderMaterial
	if paint == null or paint.shader == null or _soaked.has(paint) or not paint.resource_path.is_empty():
		return
	if paint.shader.resource_path.is_empty() or paint.shader.code.contains("#define SS_BACK"):
		return
	var turned := wet.relight(paint.shader)
	if turned == paint.shader:
		return
	_soaked[paint] = true
	paint.shader = turned
	if paint.next_pass and turned.code.contains("SS_BACK"):
		study.ink.back(paint)
		_soaked[paint.next_pass] = true


func _show() -> void:
	_shown = now
	var value := Vector4(now.x, now.y, now.z, gloom(now))
	for paint: ShaderMaterial in _soaked:
		paint.set_shader_parameter(&"weather", value)
	_dim()
	_thicken()


# 하늘과 빛 -----------------------------------------------------------------

func _overcast() -> void:
	for node: Node in stage.get_node("Sky").get_children():
		if node is WorldEnvironment:
			_air = node.environment
			_clear = {"ambient": _air.ambient_light_energy, "tint": _air.ambient_light_color, "fog": _air.fog_light_color, "thick": _air.fog_density}
			var clouds := ShaderMaterial.new()
			clouds.shader = SKY
			clouds.set_shader_parameter(&"paper", PAPER)
			clouds.set_shader_parameter(&"elevation", _air.sky.sky_material.get_shader_parameter(&"elevation"))
			_air.sky.sky_material = clouds
			_soaked[clouds] = true
		elif node is DirectionalLight3D:
			_suns.append([node, node.light_energy])


## 사람과 지물에 닿는 빛. 그려진 산수는 제 셰이더가 볕과 그늘을 칠하므로 여기서는 그만큼 함께 가라앉힌다.
func _dim() -> void:
	var deep := gloom(now)
	for row: Array in _suns:
		row[0].light_energy = row[1] * lerpf(1.0, lerpf(0.50, 0.30, deep), now.x)
		row[0].light_color = Color.WHITE.lerp(Color(0.92, 0.965, 1.0), now.x)
	_air.ambient_light_energy = lerpf(_clear.ambient, lerpf(0.47, 0.34, deep), now.x)
	_air.ambient_light_color = _clear.tint.lerp(Color(0.90, 0.95, 1.0), now.x)
	_air.fog_light_color = _clear.fog.lerp(Color(0.65, 0.71, 0.74).lerp(Color(0.48, 0.54, 0.58), deep), now.x)
	_air.fog_density = lerpf(_clear.thick, 0.0042, now.y)


# 비 ------------------------------------------------------------------------

func _pour() -> void:
	_river = study.get_node("SummerWater")
	_rain = Node3D.new()
	_rain.name = "Rain"
	add_child(_rain)
	_near = _sow(_rain, "Near", RAIN, 4, _scatter(NEAR, 11))
	_far = _sow(_rain, "Far", RAIN, 3, _scatter(FAR, 29))
	_drops = _sow(_rain, "Drops", SPLASH, 2, _scatter(DROPS, 47))
	_tune(_near, {"box": Vector3(22, 18, 22), "lead": 7.5, "span": Vector2(0.9, 15.0)})
	_tune(_far, {"box": Vector3(64, 44, 64), "lead": 24.0, "span": Vector2(9.0, 46.0)})
	for view: MultiMeshInstance3D in [_near, _far]:
		_soaked[view.material_override] = true
	var ground = study.ground
	var size: Vector2i = ground.size
	_drops.material_override.set_shader_parameter(&"field", ImageTexture.create_from_image(
			Image.create_from_data(size.x, size.y, false, Image.FORMAT_RF, ground.heights.to_byte_array())))
	_drops.material_override.set_shader_parameter(&"field_map", Vector3(ground.origin.x, ground.origin.y, 1.0 / ground.cell))
	for row: Dictionary in stage.data.solids:
		if row.kind != "cave":
			continue
		var at: Array = row.at[0]
		var half: Vector3 = row.size * 0.5
		half = (Basis(Vector3.UP, deg_to_rad(at[3])) * half).abs()
		for view: MultiMeshInstance3D in [_near, _far, _drops]:
			view.material_override.set_shader_parameter(&"cave", Vector3(at[0], at[1] + half.y, at[2]))
			view.material_override.set_shader_parameter(&"cave_half", half)


## 비의 굵기. 줄기의 수, 길이, 짙기가 함께 는다.
func _thicken() -> void:
	var pour := now.y
	var some := smoothstep(0.02, 0.10, pour)
	_near.multimesh.visible_instance_count = int(NEAR * some * lerpf(0.28, 1.0, pour))
	_far.multimesh.visible_instance_count = int(FAR * some * lerpf(0.28, 1.0, pour))
	_drops.multimesh.visible_instance_count = int(DROPS * smoothstep(0.10, 1.0, pour))
	for view: MultiMeshInstance3D in [_near, _far, _drops]:
		view.visible = view.multimesh.visible_instance_count > 0
	_tune(_near, {"exposure": lerpf(0.052, 0.100, pour), "strength": lerpf(0.66, 0.90, pour), "pixels": lerpf(1.2, 1.9, pour)})
	_tune(_far, {"exposure": lerpf(0.080, 0.200, pour), "strength": lerpf(0.46, 0.70, pour), "pixels": lerpf(1.0, 1.4, pour)})
	_tune(_drops, {"strength": lerpf(0.65, 1.15, pour)})


func _tune(view: MultiMeshInstance3D, values: Dictionary) -> void:
	for key: String in values:
		view.material_override.set_shader_parameter(key, values[key])


func _fall(delta: float) -> void:
	_rain.visible = _river.water.next_pass == null  # 카메라가 물에 잠긴 동안(hydro/summer.gd)에는 비가 없다
	if not _near.visible:
		return
	_clock += delta
	var gust := sin(0.31 * _clock) + 0.5 * sin(0.83 * _clock + 1.3)
	var pace := Vector3(lerpf(0.55, 2.3, now.y) + 0.35 * now.y * gust, -lerpf(5.0, 10.2, now.y), lerpf(-0.15, -0.65, now.y))
	_fallen += pace * delta
	for view: MultiMeshInstance3D in [_near, _far]:
		view.material_override.set_shader_parameter(&"pace", pace)
		view.material_override.set_shader_parameter(&"fallen", _fallen)
		view.material_override.set_shader_parameter(&"traveller", stage.player.global_position)


## 자리는 상자 안의 0~1이다. 셰이더가 카메라 둘레에 편다.
static func _scatter(count: int, key: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = key
	var out := []
	for i in count:
		out.append([Vector3(rng.randf(), rng.randf(), rng.randf()), Color(rng.randf(), rng.randf(), rng.randf(), 1.0)])
	return out


static func _sow(parent: Node3D, title: String, shader: Shader, order: int, rows: Array) -> MultiMeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 2, 1, 3])
	var card := ArrayMesh.new()
	card.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = card
	many.instance_count = rows.size()
	for i in rows.size():
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, rows[i][0]))
		many.set_instance_custom_data(i, rows[i][1])
	var ink := ShaderMaterial.new()
	ink.shader = shader
	ink.render_priority = order
	var view := MultiMeshInstance3D.new()
	view.name = title
	view.multimesh = many
	view.material_override = ink
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)  # 꼭짓점은 셰이더가 놓는다
	parent.add_child(view)
	return view
