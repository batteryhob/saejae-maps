extends Node
## 2스테이지(D–F)의 볕. 맵이 다 선 뒤 해를 옆으로 돌려 세우고, 땅과 나무의 재질을 봄볕의 사본으로 바꾸고(bloom.gd),
## 구름 그늘을 바람 쪽으로 천천히 흘린다. 심은 자리, 지형, 충돌, 물, 저장은 건드리지 않는다.
## art/{d,e,f}/ground.tscn에서 나무를 심는 마디 다음에 놓는다. 그래야 새로 흘러든 재질을 그 프레임에 물들인다.

const Bloom := preload("res://art/shared/season/bloom/bloom.gd")
const Soak := preload("res://art/shared/season/soak.gd")
const Dawn := preload("res://art/shared/season/firstlight/dawn.gd")
const Wind := preload("res://art/shared/season/wind.gd")

# 해의 방위(북에서 시계 방향)와 고도. 골이 남북으로 길어, 걷는 이의 옆에서 비스듬히 들어야 벼랑과 나무가 볕과 그늘로 갈린다.
# 더 눕히면 본길의 절반이 산 그늘에 잠긴다. 길이 볕에 드는 몫은 D 84%, E 70%, F 65%다.
const SUNS := {"d": Vector2(240.0, 52.0), "e": Vector2(240.0, 52.0), "f": Vector2(240.0, 52.0)}
const PACE := 2.6  # 구름 그늘이 골을 건너는 빠르기(m/s)
const DIM := 0.87  # 구름 그늘에 든 사람과 지물에 남는 볕

@export var grove: NodePath  # 땅과 나무를 세우는 마디. grove.gd나 field.gd다

var _soak: Soak
var _key: Vector3
var _vale: Dictionary
var _beam: DirectionalLight3D
var _power: float  # blossom.gd가 정한 세기
var _drift := Vector2.ZERO

@onready var _grove := get_node(grove)


func _ready() -> void:
	process_priority = 1


func _process(delta: float) -> void:
	if not _grove.built:
		return
	if _soak == null:
		_wake()
	_drift += Wind.WAY * PACE * delta
	if _soak.gather():
		_dress()
	for paint: ShaderMaterial in _soak.paints:
		paint.set_shader_parameter("bl_drift", _drift)
	_beam.light_energy = _power * lerpf(DIM, 1.0, veiled(_grove.stage.player.global_position))


func _wake() -> void:
	var stage: Node3D = _grove.stage
	_soak = Soak.new(stage, Bloom.new(), _grove.ink)
	for node: Node in stage.get_node(^"Sky").get_children():
		if node is DirectionalLight3D and node.shadow_enabled:
			_beam = node
	var sun: Vector2 = SUNS[stage.data.map]
	var az := deg_to_rad(sun.x)
	var el := deg_to_rad(sun.y)
	_key = Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
	_beam.look_at_from_position(_key, Vector3.ZERO)
	_power = _beam.light_energy
	_vale = Dawn.lee(_grove.vale, _grove.ground, _key)
	for node: Node in stage.get_node(^"Sky").get_children():
		if node is WorldEnvironment:
			node.environment.sky.sky_material.set_shader_parameter("sunward", _key)


func _dress() -> void:
	var reach := _beam.directional_shadow_max_distance * Vector2(0.60, 0.95)
	for paint: ShaderMaterial in _soak.paints:
		paint.set_shader_parameter("bl_key", _key)
		paint.set_shader_parameter("bl_reach", reach)
		paint.set_shader_parameter("vale", _vale.map)
		paint.set_shader_parameter("vale_bounds", _vale.bounds)
		paint.set_shader_parameter("chae_exposure_enabled", false)  # 풀의 볕 지도는 옛 해의 자리로 잰 것이다


## 그 자리에 구름 사이로 드는 볕 0~1. light.gdshaderinc의 bl_clouds()와 같은 식이다.
func veiled(at: Vector3) -> float:
	var q := Vector2(at.x, at.z) - Vector2(_key.x, _key.z) * (at.y / _key.y) - _drift
	var u := q.dot(Vector2(0.80, 0.60))
	var v := q.dot(Vector2(-0.60, 0.80))
	return smoothstep(-1.42, -0.80, sin(0.0247 * u + 1.3 * sin(0.0171 * v + 0.9))
			+ 0.72 * sin(0.0313 * v - 1.1 * sin(0.0203 * u) + 2.1) + 0.38 * sin(0.067 * u + 0.049 * v))
