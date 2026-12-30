extends Node3D
## 정자와 같은 재질·필압·외곽선을 쓴다. 위치와 균등 배율만 맵별로 다르다.
const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const Mount = preload("res://jeongja/jeongja_fit.gd")
const MODEL = preload("res://gwan/gwan.glb")
const STONE := [&"Wall", &"Arch", &"Vault", &"Parapet"]
const FIT := {
	"f": Vector3(13.5, -0.26, 0.0),
	"i": Vector3(17.8, -0.26, 0.0),
	"l": Vector3(22.5, -7.25, 3.5),
}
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
var _left: MeshInstance3D
var _right: MeshInstance3D
var _waiting_for: Node3D
var _time := 0.0
var _target := 0.0


func _ready() -> void:
	var fit: Vector3 = FIT[key]
	var tower := MODEL.instantiate() as Node3D
	tower.name = "Tower"
	tower.scale = Vector3.ONE * (fit.x / 18.0)
	tower.position = Vector3(0, fit.y, fit.z)
	add_child(tower)
	# 정자의 비탈용 주춧돌 보정은 생략한다. 관문 마루는 수평 석축 위에 있다.
	var ink := Ink.new()
	for part: MeshInstance3D in tower.find_children("*", "MeshInstance3D", true, false):
		if part.name in Mount.OUTLINED or part.name in STONE:
			ink.trace(part, "boulder")
	Pigments.paint(tower)
	_mount_doors(tower, ink)


# 회전·배율을 적용한 석축 안과 홍예 통로에는 나무가 자라지 않게 한다.
func reserves_tree_root(world: Vector3) -> bool:
	var wall := $Tower/Wall as MeshInstance3D
	return wall.get_aabb().grow(0.35).has_point(wall.to_local(world))


# 같은 자리의 풀과 꽃도 걷는다. 문짝이 도는 통로에서 포기가 문을 뚫고 나오지 않는다.
func clear_floor_plants(tables: Dictionary, starts: Dictionary, removed: Dictionary, tile := Rect2()) -> void:
	if tile.has_area() and not tile.grow(18.0).has_point(Vector2(global_position.x, global_position.z)):
		return
	thin(tables, starts, removed, reserves_tree_root)


## takes(뿌리)가 참인 포기를 지운다. starts는 근경에만 서는 뒷부분의 첫 번호라 앞에서 지운 만큼 당긴다.
static func thin(tables: Dictionary, starts: Dictionary, removed: Dictionary, takes: Callable) -> void:
	for key: String in tables.keys():
		var poses: Array = tables[key]
		var kind := key.get_slice("_", 0)
		for i in range(poses.size() - 1, -1, -1):
			if not takes.call(poses[i].origin):
				continue
			poses.remove_at(i)
			if i < starts.get(key, 0):
				starts[key] -= 1
			removed[kind] = removed.get(kind, 0) + 1
		if poses.is_empty():
			tables.erase(key)
			starts.erase(key)


func _mount_doors(tower: Node3D, ink: Ink) -> void:
	var pair := DOORS.instantiate() as Node3D
	pair.name = "Doors"
	pair.transform = tower.transform
	# 3관은 홍예 아래쪽이 언덕에 묻혀 있다. 쇠띠와 문고리가 높은 쪽을 쓴다.
	for part: MeshInstance3D in pair.get_children():
		if part.name.begins_with("High") != (key == "l"):
			part.free()
			continue
		part.name = part.name.trim_prefix("High")
		ink.trace(part, "boulder")
	_left = pair.get_node("Left")
	_right = pair.get_node("Right")
	_left.position = Vector3(-HINGE_X, 0, HINGE_Z)
	_right.position = Vector3(HINGE_X, 0, HINGE_Z)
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
	if player.global_position.distance_to(global_position) > APPROACH + _threshold():
		_waiting_for = player
		set_process(true)
	elif to_local(player.global_position).z < _threshold() + 2.0:
		# 보스 입구로 복귀하면 문 사이에서 시작할 수 있다.
		_target = DURATION
		_pose(DURATION)
		set_process(false)
	else:
		swing(true)


func toggle_preview() -> void:
	swing(_target == 0.0)


func _threshold() -> float:
	var fit: Vector3 = FIT[key]
	return fit.z + HINGE_Z * fit.x / 18.0


func swing(open: bool) -> void:
	_waiting_for = null
	_target = DURATION if open else 0.0
	set_process(_time != _target)


func _process(delta: float) -> void:
	if _waiting_for != null:
		if _waiting_for.global_position.distance_to(global_position) > APPROACH + _threshold():
			return
		swing(true)
	_pose(move_toward(_time, _target, delta))
	if _time == _target:
		set_process(false)


func _pose(seconds: float) -> void:
	_time = seconds
	_left.rotation.y = deg_to_rad(OPEN_ANGLE * smoothstep(0.0, SWING, _time))
	_right.rotation.y = -deg_to_rad(OPEN_ANGLE * smoothstep(STAGGER, DURATION, _time))
