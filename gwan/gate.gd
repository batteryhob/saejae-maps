extends Node3D
## 정자와 같은 재질·필압·외곽선을 쓴다. 위치와 균등 배율만 맵별로 다르다.
const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const Finish = preload("res://gwan/finish.gd")
const Candles = preload("res://grotto/candles.gd")
const Sign = preload("res://gwan/signboard.gd")
const Footprint = preload("res://art/shared/footprint.gd")
const Built = preload("res://art/shared/season/built.gd")
const Wall = preload("res://gwan/wall.gd")
# 회전축은 홍예 안쪽 문설주에 있다. 문짝의 +X가 왼짝 안쪽 끝이다.
const DOORS = preload("res://gwan/doors.glb")
const HINGE_X := 5.76
const HINGE_Z := 6.85
const OPEN_ANGLE := 88.0
const STAGGER := 0.13
const SWING := 2.25
const DURATION := SWING + STAGGER
const APPROACH := 27.0

@export var key := ""
# 골짜기가 넓은 평지로 열리면 그 위에 남은 흙길만 월드 XZ로 그린다.
@export var tracks := PackedVector2Array()
@export var model: PackedScene
var _left: MeshInstance3D
var _right: MeshInstance3D
var _waiting_for: Node3D
var _threshold: float
var _time := 0.0
var _target := 0.0


func _ready() -> void:
	if not model:
		push_error("%s 관문에 문루 GLB가 지정되지 않음" % key)
		return
	var tower := model.instantiate() as Node3D
	tower.name = "Tower"
	tower.transform = Wall.tower_transform(key)
	add_child(tower)
	# 정자의 비탈용 주춧돌 보정은 생략한다. 관문 마루는 수평 석축 위에 있다.
	var board := Sign.mount(tower, key)
	var ink := Finish.paint(tower, self)  # 석축, 문루, 현판, 문짝이 한 몸이라 저희끼리 겹친 자리에는 먹선이 서지 않는다
	var mat := board.get_surface_override_material(0) as ShaderMaterial
	mat.set_shader_parameter("inscriptions", Sign.LETTERS)
	mat.set_shader_parameter("inscription_row", Sign.NAMES.keys().find(key))
	Candles.maru(tower, board)
	_mount_doors(tower, ink)
	var prop := get_parent()
	if "map" in prop and prop.map:  # 문루, 문짝, 석등을 그 맵의 철에 함께 들인다
		Finish.weather(tower, prop.map.ground)
		Built.settle(prop.map, self)


func passage_width() -> float:
	return 2.0 * Wall.RADIUS * $Tower.scale.x


# 회전·배율을 적용한 석축 안과 홍예 통로에는 나무가 자라지 않게 한다.
func reserves_tree_root(world: Vector3) -> bool:
	var wall := $Tower/Wall as MeshInstance3D
	return wall.get_aabb().grow(0.35).has_point(wall.to_local(world))


# 같은 자리의 풀과 꽃도 걷는다. 문짝이 도는 통로에서 포기가 문을 뚫고 나오지 않는다.
func clear_floor_plants(tables: Dictionary, starts: Dictionary, removed: Dictionary, tile := Rect2()) -> void:
	if Footprint.near(tile, global_position, 18.0):
		Footprint.thin(tables, starts, removed, reserves_tree_root)


func _mount_doors(tower: Node3D, ink: Ink) -> void:
	var pair := DOORS.instantiate() as Node3D
	pair.name = "Doors"
	pair.transform = tower.transform
	for part: MeshInstance3D in pair.get_children():
		ink.trace(part, "boulder", false, self)
	_left = pair.get_node("Left")
	_right = pair.get_node("Right")
	_left.position = Vector3(-HINGE_X, 0, HINGE_Z)
	_right.position = Vector3(HINGE_X, 0, HINGE_Z)
	_threshold = (pair.transform * _left.position).z
	Pigments.paint(pair)
	add_child(pair)
	set_process(false)


# blockout._wear가 초기 상태를 전달한 뒤 state_changed를 연결한다.
# 먼 곳에서 조건을 달성하면 관문에 접근했을 때 열어 연출을 볼 수 있게 한다.
func on_state(state: String) -> void:
	_waiting_for = null
	if state != "open":
		swing(false)
		return
	var player: Node3D = get_parent().map.player
	if player.global_position.distance_to(global_position) > APPROACH + _threshold:
		_waiting_for = player
		set_process(true)
	elif to_local(player.global_position).z < _threshold + 2.0:
		# 보스 입구로 복귀하면 문 사이에서 시작할 수 있다.
		_target = DURATION
		_pose(DURATION)
		set_process(false)
	else:
		swing(true)


func toggle_preview() -> void:
	swing(_target == 0.0)


func swing(open: bool) -> void:
	_waiting_for = null
	_target = DURATION if open else 0.0
	set_process(_time != _target)


func _process(delta: float) -> void:
	if _waiting_for != null:
		if _waiting_for.global_position.distance_to(global_position) > APPROACH + _threshold:
			return
		swing(true)
	_pose(move_toward(_time, _target, delta))
	if _time == _target:
		set_process(false)


func _pose(seconds: float) -> void:
	_time = seconds
	_left.rotation.y = deg_to_rad(OPEN_ANGLE * smoothstep(0.0, SWING, _time))
	_right.rotation.y = -deg_to_rad(OPEN_ANGLE * smoothstep(STAGGER, DURATION, _time))
