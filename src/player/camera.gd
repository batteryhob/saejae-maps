extends Camera3D
## 플레이어를 따르는 카메라. player가 물리 틱마다 look()과 follow()를 차례로 부른다.
##
## 보는 방향은 yaw와 pitch뿐이고 이동 입력도 이 yaw를 기준으로 삼는다.
## 거리는 구를 쓸어 정한다. 구는 늘 플레이어의 캡슐 안에서 출발하므로 고르지 않은 암벽 곁에서도
## 바위 속에서 시작하지 않는다.
## 벽에서 위를 보게 하는 것은 사용자의 입력뿐이다. 입력 없이 다시 움직이면 시야는 몸 높이로 돌아온다.
##
## 거리와 각도는 모두 [가설]이다. 화각 65°, 땅 5.5 m, 벽 3.2 m, 위로 75°는 docs/contracts.md 7절의 값이다.

const LAYER_WORLD := 1 << 0
const PITCH_UP := deg_to_rad(75.0)
const PITCH_DOWN := deg_to_rad(-65.0)
const GROUND_PITCH := deg_to_rad(-8.0)
const WALL_PITCH := 0.0
const YAW_SPEED := deg_to_rad(170.0)
const PITCH_SPEED := deg_to_rad(110.0)
const MOUSE := deg_to_rad(0.12)  # 마우스가 1 픽셀 움직일 때

const GROUND_ARM := 5.5
const WALL_ARM := 3.2
const GROUND_LIFT := 0.25  # 가슴에서 회전축까지. 땅에서는 눈높이 가까이 둔다
const WALL_LIFT := -0.1  # 벽에서는 몸 가운데라 위아래가 똑같이 보인다
const WALL_GAP := 0.55  # 벽에서 회전축을 바깥으로 빼는 거리. 옆을 볼 때 팔이 암벽을 긁지 않는다. WALL_ARM에 든다
const PEEK := deg_to_rad(30.0)  # 끝까지 올려다볼 때 몸을 화면 가운데에서 아래로 내리는 각도. 등이 벽을 가리지 않는다
const PEEK_FROM := deg_to_rad(10.0)
const PEEK_ARM := 1.0  # 벽에서 끝까지 올려다볼 때 더 물러나는 거리. 가까운 요철이 먼 돌출부를 덜 가린다

const PROBE := 0.2  # 카메라 구의 반지름. 캡슐의 0.35 m보다 작아야 한다
const BLEND_TIME := 0.4
const MAX_LAG := 1.2
const RETURN_AFTER := 1.0  # 시점 입력이 끊긴 뒤 이만큼 지나야 되돌리기 시작한다
const RETURN_RATE := 1.8
const SWING_SPEED := 5.0  # 절벽 위에서 내려설 때 몸 뒤로 도는 속도, rad/s

var yaw := 0.0  # 0은 북쪽(-z), 양수는 서쪽
var pitch := GROUND_PITCH  # 양수는 위
var swinging := false  # 몸 뒤로 도는 중

var _spin := Vector2.ZERO
var _mouse := Vector2.ZERO
var _idle := 0.0  # 마지막 시점 입력 뒤로 흐른 시간
var _on_wall := false
var _behind := 0.0  # 벽을 마주 보는 yaw
var _cling := 0.0  # 0은 땅, 1은 벽의 거리와 회전축
var _outward := Vector3.BACK
var _pivot := Vector3.ZERO
var _reach := GROUND_ARM
var _ball := PhysicsShapeQueryParameters3D.new()
var _line := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	top_level = true
	fov = 65.0
	near = 0.08
	far = 2000.0
	var sphere := SphereShape3D.new()
	sphere.radius = PROBE
	_ball.shape = sphere
	_ball.collision_mask = LAYER_WORLD
	_line.collision_mask = LAYER_WORLD


## 마우스만 이벤트로 받아 모아 두고 다음 look()이 쓴다. 마우스 모드는 VIEW가 바꾼다.
func _input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse += motion.screen_relative


## 도착과 낙하 복귀에서 시점을 몸 뒤로 바로 옮긴다. inside는 캡슐 안의 점이다.
func snap(facing: float, inside: Vector3) -> void:
	yaw = wrapf(facing, -PI, PI)
	pitch = GROUND_PITCH
	_spin = Vector2.ZERO
	swinging = false
	_cling = 0.0
	_reach = GROUND_ARM
	_pivot = inside + Vector3.UP * GROUND_LIFT
	follow(0.0, inside, Vector3.ZERO, false)


## 바깥을 보던 채로 벽에 붙을 때 부른다. 시점 입력이 들어오면 바로 멈춘다.
func swing_behind() -> void:
	swinging = true


## 스틱, 방향키, 마우스로 보는 방향을 바꾼다. 입력이 막힌 동안에는 부르지 않는다.
func look(delta: float) -> void:
	var stick := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	# 스틱을 조금 기울이면 천천히 돈다. 방향키는 한 번에 끝까지 눌리므로 속도를 잠깐에 걸쳐 올린다
	_spin = _spin.lerp(stick * stick.length(), 1.0 - exp(-delta * (18.0 if stick != Vector2.ZERO else 40.0)))
	if stick == Vector2.ZERO and _spin.length() < 0.02:
		_spin = Vector2.ZERO
	var turn := Vector2(_spin.x * YAW_SPEED, _spin.y * PITCH_SPEED) * delta + _mouse * MOUSE
	if turn == Vector2.ZERO:
		_idle += delta
		return
	_idle = 0.0
	swinging = false
	yaw = wrapf(yaw - turn.x, -PI, PI)
	pitch = clampf(pitch - turn.y, PITCH_DOWN, PITCH_UP)


## 몸을 따라간다. inside는 캡슐 안의 점이고 wall은 붙어 있는 벽의 법선이다. 땅에서는 ZERO를 받는다.
func follow(delta: float, inside: Vector3, wall: Vector3, moving: bool) -> void:
	_mouse = Vector2.ZERO  # 입력이 막힌 동안 모인 움직임이 나중에 한꺼번에 돌지 않게 한다
	var now_on_wall := wall != Vector3.ZERO
	if now_on_wall:
		_turn_with_wall(delta, wall, moving)
	_on_wall = now_on_wall
	_cling = move_toward(_cling, 1.0 if now_on_wall else 0.0, delta / BLEND_TIME)
	var blend := smoothstep(0.0, 1.0, _cling)

	var goal := inside + Vector3.UP * lerpf(GROUND_LIFT, WALL_LIFT, blend) + _outward * WALL_GAP * blend
	var lag := _pivot - goal
	lag *= Vector3(exp(-30.0 * delta), exp(-14.0 * delta), exp(-30.0 * delta))
	_pivot = goal + lag.limit_length(MAX_LAG)

	var peek := smoothstep(PEEK_FROM, PITCH_UP, pitch)
	var back := Basis.from_euler(Vector3(pitch - PEEK * peek, yaw, 0.0)) * Vector3.BACK
	var length := lerpf(GROUND_ARM, WALL_ARM - WALL_GAP + PEEK_ARM * peek, blend)
	var base := _clear(inside, _pivot)
	var room := base.distance_to(_clear(base, base + back * length))
	# 막히면 바로 당기고 트이면 천천히 물린다. 요철을 지날 때마다 화면이 튀지 않는다
	_reach = room if room < _reach else lerpf(_reach, room, 1.0 - exp(-5.0 * delta))
	global_transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), base + back * _reach)


## 모퉁이를 돌면 벽을 보는 각도를 지킨 채 함께 돈다. 되돌리는 것은 몸이 움직일 때만이다.
## 멈춰서 살피는 동안에는 시야를 건드리지 않는다.
func _turn_with_wall(delta: float, wall: Vector3, moving: bool) -> void:
	var outward := Vector3(wall.x, 0.0, wall.z).normalized()
	var behind := atan2(outward.x, outward.z)
	if _on_wall:
		yaw = wrapf(yaw + angle_difference(_behind, behind), -PI, PI)
	_behind = behind
	_outward = outward
	if swinging:
		yaw = wrapf(rotate_toward(yaw, behind, SWING_SPEED * delta), -PI, PI)
		pitch = lerpf(pitch, WALL_PITCH, 1.0 - exp(-6.0 * delta))
		swinging = absf(angle_difference(yaw, behind)) > 0.02
	elif moving and _idle > RETURN_AFTER:
		var weight := 1.0 - exp(-RETURN_RATE * delta)
		yaw = wrapf(yaw + angle_difference(yaw, behind) * weight, -PI, PI)
		pitch = lerpf(pitch, WALL_PITCH, weight)


## from에서 to로 구가 지나갈 수 있는 끝.
func _clear(from: Vector3, to: Vector3) -> Vector3:
	var span := from.distance_to(to)
	if span < 0.001:
		return from
	var space := get_world_3d().direct_space_state
	_ball.transform = Transform3D(Basis.IDENTITY, from)
	_ball.motion = to - from
	var safe: float = space.cast_motion(_ball)[0]
	# 구가 이미 닿은 물체는 cast_motion이 무시한다. 그런 때에도 바위를 뚫지 않게 레이로 한 번 더 막는다
	_line.from = from
	_line.to = to
	var hit := space.intersect_ray(_line)
	if not hit.is_empty():
		var near_hit: Vector3 = hit["position"]
		safe = minf(safe, maxf(from.distance_to(near_hit) - PROBE, 0.0) / span)
	return from.lerp(to, safe)
