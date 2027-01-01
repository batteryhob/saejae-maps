extends RefCounted
## 계절이 하늘(Sky)을 만지는 창구. 공기, 해, 보조광, 맵 밖의 산을 여기서만 찾는다.
##
## 하늘의 주인은 하나다. 게임이 세운 하늘(src/view/blockout.gd)은 계절이 물들인다. art/<맵>/Sky.tscn으로 바꾼 하늘은
## 그 장면이 빛과 공기와 먼 산을 모두 맡는다(docs/replacement.md). 그때는 ours가 거짓이고 아래 넷이 비어 있어 고쳐 쓸 것이 없다.
## 계절은 그 장면에서 땅을 칠할 해의 방향(key)과 그림자가 닿는 거리(reach)만 읽는다.
##
## 찾기만 하고 상태를 갖지 않으므로 쓰는 쪽마다 Air.new(stage)로 연다.

const PAPER := preload("res://art/shared/hanji.png")
const CLOUDS := preload("res://art/d/looks/light/summer.gdshader")

var ours: bool  # 게임이 세운 하늘인가
var world: Environment
var sun: DirectionalLight3D  # 그림자를 드리우는 주광
var fills: Array[DirectionalLight3D] = []  # 그림자 없는 보조광
var hills: Array[MeshInstance3D] = []  # 맵 밖으로 이어지는 산(Sky/Distance)

var _root: Node
var _lamp: DirectionalLight3D  # 어느 하늘이든 그 해. 그림자를 드리우는 첫 빛이고, 없으면 첫 빛이다. 읽기만 한다


func _init(stage: Node) -> void:
	_root = stage.get_node(^"Sky")
	ours = _root.scene_file_path.is_empty()
	for light: Node in [_root] + _root.find_children("*", "DirectionalLight3D", true, false):  # 바꾼 하늘은 뿌리가 곧 해일 수 있다
		if light is DirectionalLight3D and light.visible and (_lamp == null or light.shadow_enabled and not _lamp.shadow_enabled):
			_lamp = light
	if not ours:
		return
	sun = _lamp
	for node: Node in _root.get_children():
		if node is WorldEnvironment:
			world = node.environment
		elif node is DirectionalLight3D and node != sun:
			fills.append(node)
		elif node is MeshInstance3D:
			hills.append(node)


## 한낮의 산수 하늘을 연다. 철의 빛깔은 이 위에 덧입힌다. fog는 안개의 짙기, far는 그림자가 닿는 거리(m)다.
func open(fog: float, far: float, frost: float) -> void:
	if not ours:
		return
	# 안개는 사람과 지물에만 닿는다. 멀면 종이빛으로 사라진다.
	world.fog_density = fog
	world.fog_light_color = Color("e9e4d6").lerp(Color("dcdfdd"), frost)
	world.fog_sky_affect = 0.0
	world.background_mode = Environment.BG_SKY
	world.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var clouds := ShaderMaterial.new()
	clouds.shader = CLOUDS
	clouds.set_shader_parameter("paper", PAPER)
	clouds.set_shader_parameter("elevation", -0.052)
	clouds.set_shader_parameter("frost", frost)
	world.sky = Sky.new()
	world.sky.sky_material = clouds
	sun.directional_shadow_max_distance = far
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_blend_splits = true  # 두 단의 그림자가 땅에서 곧은 금으로 만나지 않게 한다


## 땅을 칠할 해의 방향. 게임의 하늘이면 철이 정한 way 그대로다. 바꾼 하늘이면 그 장면의 해를 따르고, 해가 없거나
## 지평선이나 머리 위에 있어 산 그늘을 잴 수 없으면 way를 쓴다.
func key(way: Vector3) -> Vector3:
	if ours or _lamp == null:
		return way
	var from := _lamp.global_basis.z.normalized()
	return from if from.y > 0.05 and from.y < 0.99 else way


## 해의 그림자가 닿는 거리(m). 그 밖의 산 그늘은 vale이 잇는다. 드리울 그림자가 없으면 코앞(1 m)부터 vale에 맡긴다.
func reach() -> float:
	return _lamp.directional_shadow_max_distance if _lamp and _lamp.shadow_enabled else 1.0


## 바꾼 하늘이거나 그에 딸린 그림과 빛인가. 철의 물감도 표시도 얹지 않는다.
func keeps(view: Node) -> bool:
	return not ours and (view == _root or _root.is_ancestor_of(view))
