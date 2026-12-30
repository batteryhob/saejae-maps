extends Node
## 1스테이지의 시각. A는 달밤, B는 미명, C는 따뜻하게 밝아 오는 새벽이다. 고개를 오를수록 조금씩 밝아져 세 맵이 이어진다.
## grove.gd가 땅과 나무를 다 세운 다음 그 재질의 셰이더만 밤빛 사본으로 바꾼다. 심은 자리, 지형, 충돌, 저장은 건드리지 않는다.
## art/{a,b,c}/ground.tscn에서 SeasonStudy 다음에 놓는다. 그래야 새로 흘러든 재질을 그 프레임에 물들인다.

const Dawn := preload("res://art/shared/season/firstlight/dawn.gd")
const SKY := preload("res://art/shared/season/firstlight/sky.gdshader")
const PAPER := preload("res://art/shared/hanji.png")
const BERRY := preload("res://art/d/looks/berry.res")
const MEOK := preload("res://art/shared/season/ink_land.gdshader")

# hour: 들머리와 나가는 고개의 시각(hour.gdshaderinc의 fl_hour). climb: 그 두 곳의 높이(m).
# key: 빛이 오는 방위(북에서 시계 방향)와 고도. moon: 달이 선 방위와 고도. 달은 A의 빛이 오는 방위에서 B의 서산으로 진다.
# A에는 key가 없다. 바위의 금을 읽는 퀘스트(docs/map-a.md의 Q5)가 게임의 남서 고정광을 전제로 하므로 그 빛을 달빛으로 쓴다.
const PLACE := {
	"a": {"hour": Vector2(0.00, 0.16), "climb": Vector2(0.0, 135.0), "moon": Vector2(231.0, 21.0)},
	"b": {"hour": Vector2(0.40, 0.66), "climb": Vector2(8.0, 96.0), "moon": Vector2(258.0, 14.0), "key": Vector2(112.0, 52.0)},
	"c": {"hour": Vector2(0.80, 1.00), "climb": Vector2(2.0, 130.0), "moon": Vector2(270.0, 5.0), "key": Vector2(115.0, 41.0)},
}
const RISING := Vector2(106.0, 10.5)  # 새벽 해가 산마루에 걸린 자리
const FINE := 0.004  # 시각이 이만큼 바뀔 때마다 재질에 적는다. 화면 값으로 1/255 남짓이다

# 사람과 지물에 닿는 빛. 그려진 산수는 제 셰이더가 칠하므로 여기에 반응하지 않는다. 밤, 미명, 새벽의 순서다.
const AMBIENT := [Color(0.42, 0.54, 0.86), Color(0.72, 0.76, 0.92), Color(0.86, 0.82, 0.88)]
const BEAM := [Color(0.60, 0.74, 1.00), Color(0.95, 0.90, 0.92), Color(1.00, 0.80, 0.55)]
const POWER := [0.55, 0.22, 0.80]
const HAZE := [Color(0.17, 0.26, 0.49), Color(0.55, 0.60, 0.78), Color(0.88, 0.83, 0.84)]
const FAINT := [0.90, 0.40, 0.0]  # 땅과 벼랑의 먼 먹을 덜어 내는 몫. 옅은 푸른 먹은 밤 산보다 밝다
const FLAME := Color(1.0, 0.66, 0.34)
const FIRES := 4  # light.gdshaderinc의 fl_fires

var hour := -1.0
var _dawn := Dawn.new()
var _grove: Node
var _place := {}
var _key: Vector3
var _vale: Dictionary
var _mats: Array[ShaderMaterial] = []
var _lines := {}  # 땅과 벼랑의 먹선 → ink.gd가 정한 몫
var _seen := {}
var _held := -1
var _air: Environment
var _beam: DirectionalLight3D
var _lamps: Array[OmniLight3D] = []
var _den := Vector4(0.0, -9999.0, 0.0, 0.0)  # 촛불이 든 굴의 자리(m)와 방위(라디안)
var _fires := PackedVector4Array()


func _ready() -> void:
	_grove = get_parent().get_node(^"SeasonStudy")


func _process(_delta: float) -> void:
	if not _grove.built:
		return
	if _place.is_empty():
		_wake()
	_catch()
	var fires := _burning()
	if fires != _fires:
		_fires = fires
		_tell("fl_fires", _fires)
	var climb: Vector2 = _place.climb
	var up := smoothstep(climb.x, climb.y, _grove.stage.player.global_position.y)
	var now := lerpf(_place.hour.x, _place.hour.y, up)
	if absf(now - hour) >= FINE:
		turn_to(now)


func _wake() -> void:
	_place = PLACE[_grove.index]
	hour = _place.hour.x
	for node: Node in _grove.stage.get_node(^"Sky").get_children():
		if node is WorldEnvironment:
			_air = node.environment
		elif node is DirectionalLight3D and node.shadow_enabled:
			_beam = node
		elif node is DirectionalLight3D:
			node.hide()  # 그림자 없는 보조광. 칠한 그늘 전체에 볕을 더해 밤을 걷어 낸다
	if _place.has("key"):
		_beam.look_at_from_position(_toward(_place.key), Vector3.ZERO)
	_key = _beam.global_basis.z
	_vale = Dawn.lee(_grove.vale, _grove.ground, _key)
	_sky()
	_kindle()
	for skin: ShaderMaterial in [_grove.land, _grove.cliff] + _grove.faces:
		_take(skin)
	for view: GeometryInstance3D in _grove.stage.find_children("*", "GeometryInstance3D", true, false):
		_look(view)
	_berries()
	_catch()
	turn_to(hour)


## 모닥불과 기도굴의 등. 한낮의 붓은 등불을 볕으로 받아들이므로, 등은 사람과 지물에만 비추고 땅에는 자리만 알려 셰이더가 칠한다.
func _kindle() -> void:
	const WARMED := 2  # 렌더 레이어
	for host: Node in [_grove.stage.get_node(^"Props"), _grove.stage.player]:
		for view: GeometryInstance3D in host.find_children("*", "GeometryInstance3D", true, false):
			view.layers |= WARMED
	for lamp: OmniLight3D in _grove.stage.find_children("*", "OmniLight3D", true, false):
		lamp.light_color = FLAME
		lamp.light_cull_mask = WARMED
		_den = lamp.get_meta(&"den", _den)
		_lamps.append(lamp)
	if _lamps.size() > FIRES:
		push_error("firstlight: 등이 %d개라 앞의 %d개만 땅에 비춘다" % [_lamps.size(), FIRES])
	_fires = _burning()


## 불의 자리와 켜진 상태. 모닥불은 차면 꺼졌다가 되살아난다. 굴 속의 촛불은 2로 적어 셰이더가 입구만큼만 새게 한다.
func _burning() -> PackedVector4Array:
	var fires := PackedVector4Array()
	fires.resize(FIRES)
	for i: int in mini(_lamps.size(), FIRES):
		var at := _lamps[i].global_position
		var lit := 2.0 if _lamps[i].has_meta(&"den") else 1.0
		fires[i] = Vector4(at.x, at.y, at.z, lit if _lamps[i].is_visible_in_tree() else 0.0)
	return fires


func _sky() -> void:
	var paint := ShaderMaterial.new()
	paint.shader = SKY
	paint.set_shader_parameter("paper", PAPER)
	paint.set_shader_parameter("fl_key", _key)
	paint.set_shader_parameter("moon", _toward(_place.moon))
	paint.set_shader_parameter("rising", _toward(RISING))
	_mats.append(paint)
	# grove.gd가 이 프레임에 세운 Sky를 새것으로 갈지 않고 고쳐 쓴다. 한 번도 그리지 않은 Sky를 버리면
	# Godot 4.7.2의 GL 호환 렌더러가 버린 자리에 반사 텍스처 두 장을 만들고 놓지 않는다.
	_air.sky.radiance_size = Sky.RADIANCE_SIZE_32  # 반사에 쓰지 않는다. 시각이 바뀔 때 다시 굽는 값만 던다
	_air.sky.sky_material = paint


## 흘러드는 풀밭과 숲이 새 재질을 세우면 물들인다. grove.gd의 paints에 모두 모인다.
func _catch() -> void:
	if _grove.paints.size() == _held:
		return
	for mat: Variant in _grove.paints.values():
		_take(mat)
	_held = _grove.paints.size()


## 숲의 장부 밖에서 세운 재질. 먼 산, 물, 너럭다리, 관목이다. 땅과 벼랑의 먹선은 게임의 셰이더 그대로 두고 몫만 시각에
## 맞춘다. 그물에 박힌 재질은 이 맵이 세운 것만 물들인다. 파일에서 온 것은 다른 맵과 함께 쓴다.
func _look(view: GeometryInstance3D) -> void:
	var coat := view.material_override as ShaderMaterial
	if coat and coat.shader == MEOK:
		_lines[coat] = coat.get_shader_parameter("more")
		return
	_take(coat)
	if view is MeshInstance3D:
		for i: int in view.get_surface_override_material_count():
			_take(view.get_surface_override_material(i))
		var deep: Variant = view.get("deep")  # 카메라가 물에 잠길 때 이어 붙는 물속(hydro/summer.gd)
		while deep is ShaderMaterial:
			_take(deep)
			deep = deep.next_pass
	elif view is MultiMeshInstance3D and view.multimesh and view.multimesh.mesh:
		for i: int in view.multimesh.mesh.get_surface_count():
			var own: Material = view.multimesh.mesh.surface_get_material(i)
			if own and own.resource_path.is_empty():
				_take(own)


## 열매 메시는 다른 맵과 함께 쓴다. 이 맵이 쓸 사본을 만들어 그것만 물들인다.
func _berries() -> void:
	var mesh: Mesh = BERRY.duplicate()
	for i: int in mesh.get_surface_count():
		var mat: ShaderMaterial = BERRY.surface_get_material(i).duplicate()
		mat.set_shader_parameter("paper", PAPER)
		_take(mat)
		mesh.surface_set_material(i, mat)
	_grove.meshes["berry"] = mesh
	for view: MultiMeshInstance3D in _grove.find_children("*", "MultiMeshInstance3D", true, false):
		if view.multimesh.mesh == BERRY:
			view.multimesh.mesh = mesh


func _take(mat: Variant) -> void:
	if not mat is ShaderMaterial or mat.shader == null or _seen.has(mat):
		return
	_seen[mat] = true
	var day: Shader = mat.shader
	if day.resource_path.is_empty():
		return  # 먹선 사본(제 주인이 다시 건다)과 그레이박스의 표식
	mat.shader = _dawn.relight(day)
	if mat.shader == day:
		push_warning("firstlight: 밤빛으로 돌릴 줄 모르는 셰이더 " + day.resource_path)
		return
	_mats.append(mat)
	mat.set_shader_parameter("fl_hour", hour)
	mat.set_shader_parameter("fl_key", _key)
	mat.set_shader_parameter("fl_fires", _fires)
	mat.set_shader_parameter("fl_den", _den)
	mat.set_shader_parameter("vale", _vale.map)
	mat.set_shader_parameter("vale_bounds", _vale.bounds)
	if _place.has("key"):
		# 풀의 볕 지도는 한낮의 해로 잰 것이다. 빛이 다른 데서 오면 그림자와 vale의 A에 맡긴다.
		mat.set_shader_parameter("chae_exposure_enabled", false)
	if mat.next_pass is ShaderMaterial and mat.next_pass.shader.resource_path.is_empty():
		_mats.append(_grove.ink.back(mat))


func turn_to(now: float) -> void:
	hour = now
	_tell("fl_hour", hour)
	_air.ambient_light_color = _mix(AMBIENT)
	_air.fog_light_color = _mix(HAZE)
	_beam.light_color = _mix(BEAM)
	_beam.light_energy = _mix(POWER)
	for line: ShaderMaterial in _lines:
		line.set_shader_parameter("more", _lines[line] - Vector2(0.0, _mix(FAINT)))


func _tell(uniform: StringName, value: Variant) -> void:
	for mat: ShaderMaterial in _mats:
		mat.set_shader_parameter(uniform, value)


func _mix(three: Array) -> Variant:
	return lerp(lerp(three[0], three[1], clampf(2.0 * hour, 0.0, 1.0)), three[2], clampf(2.0 * hour - 1.0, 0.0, 1.0))


static func _toward(way: Vector2) -> Vector3:
	var az := deg_to_rad(way.x)
	var el := deg_to_rad(way.y)
	return Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
