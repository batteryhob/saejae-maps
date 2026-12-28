extends Area3D
## 맵에 놓인 물건 하나. kind마다 이 파일을 잇는 파일이 하나씩 있다.
##
## 입력은 플레이어만 읽어 아래 함수로 보낸다. 본편 플레이어로 바꿔도 이 순서를 지킨다.
##   interact  발에서 0.5 m 안에 들 수 있는 돌이 있으면, 더 가까운 prop이 있어도 그 돌에 interact().
##             없으면 앞쪽에서 가까운 순서로 prompt()가 비지 않은 첫 prop에 interact(). 하나도 없으면 map.drop_carried()
##   attack    먼저 map.drop_carried(), 그다음 가까운 순서로 hit()이 true를 줄 때까지
##   kick      가까운 순서로 kick()이 true를 줄 때까지
## 들 수 있는 돌은 meta "kind"가 "stone"이고 prompt()가 비지 않은 prop이다. 기도 자리는 늘 쓸 수 있어서,
## 가까운 순서만 따르면 그 위에 놓인 돌을 들 수 없다. 닿는 거리와 각도는 docs/contracts.md 7절에 있다.
## portal, gate, hint는 판정이 넓지만 prompt()가 비고 kick()과 hit()이 false라 앞의 물건을 가로채지 않는다.
##
## 플레이어는 CharacterBody3D, prop은 Area3D다. 둘 다 원점이 바닥이고 -Z가 앞이다. kick()과 hit()에는 플레이어 발의
## 월드 좌표를 준다. map.player.carry_point()의 -Z도 몸의 앞이어야 한다. 돌을 들고 내려놓는 쪽과 찬 돌(kickrock)이
## 굴러가는 쪽이 거기서 나온다.
##
## 오래가는 상태는 Journey에만 있고 state()가 그때그때 읽는다. 곧 되돌아오는 상태(불, 차는 돌, 표적)만 prop이 갖는다.
## 처음 상태는 state()로 읽고, 그 뒤의 변화는 state_changed로 듣는다.

signal state_changed(state: String)

const LAYER_TRIGGER := 1 << 3
## 들어섬을 보는 판정(portal, gate, hint)은 바닥 아래 2 m부터 위 6 m까지 세운다.
## 30° 비탈에서는 몇 걸음 앞의 바닥이 2 m쯤 낮아도 몸을 놓치지 않아야 한다.
const ZONE_HEIGHT := 8.0
const ZONE_CENTER := 2.0

var map: Node3D
var row: Dictionary
var id: String
var journey: Node

var _told := ""  # 마지막으로 알린 상태
var _left := 0.0  # 곧 되돌아오는 상태의 남은 시간. fire, kickrock, dummy만 쓴다


## map_root가 트리에 붙인 직후 한 번 부른다.
func setup(on_map: Node3D, data_row: Dictionary) -> void:
	map = on_map
	row = data_row
	id = row["id"]
	journey = get_node(^"/root/Journey")
	set_process(false)
	set_physics_process(false)
	collision_layer = LAYER_TRIGGER
	collision_mask = 0
	monitoring = false  # 들어섬은 map_root가 한 번의 점 질의로 판정해 presence()로 알린다
	rotation.y = deg_to_rad(row.get("yaw", 0.0))
	if get_shape_owners().is_empty():  # 교체 장면(pieces/)이 가져온 판정이 있으면 그대로 쓴다
		_build()


## 충돌이 준비된 뒤 map_root가 한 번 부른다.
func settle() -> void:
	_place()
	refresh()
	journey.changed.connect(refresh.unbind(2))


## 데이터의 고도를 실제 바닥에 맞춘다.
func _place() -> void:
	global_position = map.on_floor(id, map.where(row))


func state() -> String:
	return "on"


func prompt() -> String:
	return ""


func interact() -> void:
	pass


func kick(_from: Vector3) -> bool:
	return false


func hit(_from: Vector3) -> bool:
	return false


## 플레이어의 몸 가운데가 판정 안에 있는지 map_root가 물리 틱마다 알려 준다.
func presence(_inside: bool) -> void:
	pass


## 상태가 달라졌을 때만 적용하고 알린다. 여러 번 불러도 결과가 같다.
func refresh() -> void:
	var now := state()
	if now == _told:
		return
	_told = now
	_apply(now)
	state_changed.emit(now)


func _apply(_now: String) -> void:
	pass


## 잠시 다른 상태로 둔다. 남은 시간이 있을 때 다시 부르면 처음부터 센다. 일시정지하면 함께 멈춘다.
func _hold(seconds: float) -> void:
	_left = seconds
	set_physics_process(true)
	refresh()


func _physics_process(delta: float) -> void:
	_left = maxf(_left - delta, 0.0)
	if _left == 0.0:
		set_physics_process(false)
		refresh()


## 차인 물건이 way로 튄다. 그쪽을 -Z로 남기고(표현이 읽는다) seconds 동안 다른 상태로 둔다. 같은 전투터의 표적 가운데
## hits(물건에서 표적까지, way)가 고른 것을 모두 멈추고, 하나라도 있으면 true다. fire와 kickrock이 쓴다.
func _burst(way: Vector3, seconds: float, hits: Callable) -> bool:
	look_at(global_position + way)
	_hold(seconds)
	var stunned := false
	for target: Area3D in map.props_of("dummy"):
		if target.row["arena"] == row["arena"] and hits.call(target.global_position - global_position, way):
			target.stun()
			stunned = true
	return stunned


## 월드에 있는지를 정한다. Skin은 자식이라 함께 숨는다. 표현은 이 값을 읽기만 한다.
func _exist(on: bool) -> void:
	visible = on
	collision_layer = LAYER_TRIGGER if on else 0


## 판정의 반지름과 높이 [가설]. 상호작용 거리는 플레이어가 원점까지 재므로 이 값과 무관하다.
func _size() -> Vector2:
	return Vector2(0.3, 0.6)


func _build() -> void:
	var size := _size()
	var shape := CylinderShape3D.new()
	shape.radius = size.x
	shape.height = size.y
	_add_shape(shape, size.y * 0.5)


func _add_shape(shape: Shape3D, up: float) -> void:
	var node := CollisionShape3D.new()
	node.name = "Shape"
	node.shape = shape
	node.position.y = up
	add_child(node)
