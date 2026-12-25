extends CharacterBody3D
## 플레이어의 이동, 등반, 상호작용. 원점은 발바닥이고 캡슐은 벽에서도 곧게 선다.
##
## 자리는 캡슐을 실제로 쓸어 본 결과로만 정하므로 바위에 묻히지 않는다. 벽에서는 캡슐이 닿은 면을 따라
## 연속으로 움직이고, 손발 넷이 모두 잡을 곳을 찾는 자리로만 간다. 손발은 매 틱 레이로 얻은 충돌면 위의 점이다.
## 돌출부와 꼭대기를 구분하지 않는다. 설 수 있는 윗면이 가슴 아래로 내려오면 어디서나 같은 규칙으로 올라선다.
##
## 부르는 순서는 new(), add_child(), setup(map), place(transform)이다.
## 표현은 snapshot()과 carry_point()를 읽기만 한다. Skin이 없어도 모든 판정이 같다.
## 수치는 모두 [가설]이며 docs/contracts.md 7절에서 왔다. 거기 없는 값은 옆에 이유를 적었다.

signal climb_started(wall_id: String)
signal topped(wall_id: String, gain: float)  ## 벽의 꼭대기에 섰다. gain은 이 벽에서 가장 낮았던 발 높이부터 잰다
signal slipped(reason: String)  ## "released"는 회피로 놓은 것, "stamina"는 기력이 다한 것
signal landed(drop: float)

const CameraRig := preload("res://src/player/camera.gd")
const POSE_PATH := "res://src/player/pose.gd"  # 표현은 없거나 깨져도 플레이가 같아야 하므로 preload하지 않는다

enum State { GROUND, AIR, CLIMB, MANTLE, DODGE, KICK, SWING }

const LAYER_WORLD := 1 << 0
const LAYER_CLIMB := 1 << 1
const LAYER_PLAYER := 1 << 2
const TAPS: Array[StringName] = [&"attack", &"jump", &"dodge", &"kick", &"interact"]

const RADIUS := 0.35
const HEIGHT := 1.8
const CHEST := 1.25  # 손발과 카메라의 레이가 나가는 높이. 캡슐 안이라 바위 속에서 출발하지 않는다
const FLOOR_LIMIT := deg_to_rad(40.0)

const WALK := 4.0
const RUN := 6.0
const RUN_TAP := 0.25  # 이보다 짧게 누르면 스틱을 놓을 때까지 달린다
const GROUND_ACCEL := 45.0  # 0.1 s 남짓에 걷기 속도가 된다
const AIR_ACCEL := 10.0
const TURN := 12.0  # rad/s
const AIRTIME := 4.2 / RUN  # 달려 뛰는 4.2 m에서 나온 체공 시간
const GRAVITY := 8.0 * 1.2 / (AIRTIME * AIRTIME)  # 점프 높이 1.2 m
const JUMP := GRAVITY * AIRTIME * 0.5
const GRACE := 0.1  # 바닥을 막 벗어났거나 곧 닿을 때도 점프를 받아 준다

const DODGE_TIME := 0.35
const DODGE_LENGTH := 4.0
const ACT_TIME := 0.36
const STRIKE_AT := 0.12  # 발과 칼이 닿는 순간. 이때 prop에 보낸다
const HAND_REACH := 2.2
const KICK_REACH := 2.0
const FRONT := 0.3  # 앞쪽으로 치는 범위. 정면에서 좌우 73°까지다

const STAMINA := 100.0
const STAMINA_GAIN := 40.0
const STAMINA_COST := 4.0

const WALL_FROM := deg_to_rad(50.0)  # 붙을 수 있는 면의 기울기
const WALL_TO := deg_to_rad(120.0)
const CLIMB_UP := 1.6
const CLIMB_SIDE := 1.4
const CLIMB_DOWN := 2.2
const PUSH_TIME := 0.15
const ATTACH_REACH := 0.8  # 캡슐이 배의 요철에 먼저 닿아도 가슴 앞의 벽이 보이는 거리
const REGRIP := 0.5  # 손을 놓은 뒤 다시 붙지 않는 시간
const LIFT := 0.05  # 움직이기 전에 면에서 띄우는 거리. 잔 모서리에 걸리지 않는다
const PULL := 0.08  # 멀어지는 면을 한 틱에 따라가는 거리. LIFT와 이동을 더해도 한 틱에 0.15 m를 넘지 않는다

const EYE := 1.45  # 윗면을 찾는 높이. 캡슐의 곧은 부분 맨 위라 안쪽이 비어 있다
const LIP_LIMIT := 1.2  # 턱이 발에서 이 높이 안으로 내려오면 올라선다. 그 위에서는 손이 윗면을 짚은 채 계속 오른다
const HANG := 1.35  # 가장자리를 넘어 내려갈 때 턱에서 발까지. LIP_LIMIT보다 길어 곧바로 되올라가지 않는다
const PATH_SPEED := 2.2
const SUMMIT_LOOK := 8.0  # 꼭대기 덮개의 깊이. 이 안에 같은 벽이 없으면 꼭대기다. 돌출부는 뒤로 3.5 m 안에 벽이 있다

# 손발이 더듬는 자리. 가슴에서 잰 (바깥 옆, 벽을 따라 위)이고 첫째가 제자리다.
const HAND_SPOTS: Array[Vector2] = [
	Vector2(0.26, 0.38), Vector2(0.26, 0.08), Vector2(0.1, 0.38), Vector2(0.1, 0.08), Vector2(0.26, 0.62), Vector2(0.1, -0.2)]
const FOOT_SPOTS: Array[Vector2] = [
	Vector2(0.17, -0.83), Vector2(0.17, -0.55), Vector2(0.06, -0.83), Vector2(0.06, -0.55), Vector2(0.17, -1.05), Vector2(0.06, -0.3)]
const SHOULDER := Vector2(0.19, 0.17)
const HIP := Vector2(0.1, -0.32)
const ARM := 1.0  # 어깨에서 짚는 곳까지. 팔 0.65 m에 몸을 벽으로 기울이는 거리를 더했다
const LEG := 1.05
const FEEL := 1.0  # 벽을 향해 더듬는 깊이
const OVER := 0.6  # 턱을 넘은 손이 윗면을 찾아 들어가는 깊이와 내려가는 높이
const OVER_DROP := 0.7
const CURLS: Array[float] = [0.0, 0.9, 2.5]  # 손발을 몸 안쪽으로 감는 정도(0°, 42°, 68°). 날 선 능각의 등을 돌아 넘을 때 쓴다
const LEAD := 0.24  # 움직이는 쪽으로 앞서 짚는 거리
const STRAIN := 0.3  # 짚은 곳이 제자리에서 이만큼 멀어지면 옮긴다
const STRIDE := 0.27  # 한 조가 옮기는 동안 몸이 가는 거리
const SKIM := 0.04  # 옮기는 손발이 면에서 뜨는 높이. 벽에서 5 cm를 넘지 않는다
const LOOSE := 1000.0  # 아무것도 짚지 못한 손발의 STRAIN

# 벽을 따라 한 틱 움직여 본 결과. 손발 넷이 모두 짚을 곳을 찾았을 때만 만든다.
class Step:
	var at: Transform3D
	var touch: Vector3
	var touching: bool
	var holds: Array[Dictionary]

# 손이나 발 하나. 벽틀의 자리는 가슴에서 잰 (옆, 벽을 따라 위)이고 side가 옆의 부호다.
class Limb:
	var title: String
	var side: float
	var team: int  # 대각선의 손과 발이 한 조다. 한 조가 붙어 있는 동안에만 다른 조가 움직인다
	var joint: Vector2  # 어깨나 엉덩관절
	var reach: float
	var spots: Array[Vector2]  # 첫째가 제자리다. 잡히지 않으면 다음 자리를 차례로 더듬는다
	var held := false
	var pos := Vector3.ZERO
	var normal := Vector3.UP
	var way := Vector3.UP  # 짚은 자리에서 트인 쪽. 매 틱 이쪽에서 레이를 다시 쏜다
	var from := Vector3.ZERO
	var goal: Dictionary = {}  # 옮겨 짚을 자리의 레이 결과
	var swing := 1.0  # 옮기는 중이면 1보다 작다
	var time := 0.2

	func _init(label: String, on_side: float, on_team: int, at_joint: Vector2, length: float, tries: Array[Vector2]) -> void:
		title = label
		side = on_side
		team = on_team
		joint = at_joint
		reach = length
		spots = tries

	func at(spot: Vector2) -> Vector3:
		return Vector3(spot.x * side, spot.y, 0.0)

	func plant(hit: Dictionary) -> void:
		pos = hit["position"]
		normal = hit["normal"]
		way = hit["way"]
		held = true
		swing = 1.0

var camera: CameraRig

var _map: Node3D
var _journey: Node
var _kill_y := -INF

var _state := State.GROUND
var _clock := 0.0  # 지금 state가 된 뒤로 흐른 시간
var _pace := Vector3.ZERO  # 지난 틱에 실제로 옮긴 거리에서 나온 속도
var _tapped: Dictionary = {}  # 이번 틱에 새로 눌린 동작
var _down: Dictionary = {}  # 지난 틱에 눌려 있던 동작
var _run_press := 0.0
var _run_on := false
var _running := false
var _jump_wish := 0.0

var _off_floor := 0.0
var _peak := 0.0  # 떨어지기 전 가장 높았던 발 높이
var _wedged := 0.0
var _dodge_way := Vector3.ZERO
var _struck := false
var _armed := false
var _focus := ""
var _stamina := STAMINA
var _safe := Transform3D.IDENTITY
var _safe_in := 0.0

var _wall := ""  # 붙어 있는 벽의 id
var _normal := Vector3.BACK  # 손발이 짚은 면을 고르게 편 법선. 몸과 카메라의 방향, 손발의 자리를 정한다
var _touch := Vector3.BACK  # 캡슐이 실제로 닿은 면의 법선. 몸이 움직이는 방향을 정한다
var _touching := false
var _push := 0.0  # 벽을 밀고 있던 시간
var _regrip := 0.0
var _ascent := ""  # 지금 오르는 벽. 돌출부에서 쉬어도 이어지고 다른 땅을 밟으면 끝난다
var _low := 0.0
var _path: Array[Vector3] = []  # 턱을 넘는 동안 발이 지날 자리. 떠나기 전에 캡슐로 모두 쓸어 봤다
var _path_up := false
var _latch := Vector2.ZERO  # 붙는 순간 누르고 있던 스틱. 놓을 때까지 오르거나 내리는 뜻으로 읽는다
var _latch_rise := 0.0
var _mirrored := false  # 벽에서 바깥을 돌아보고 있어 화면의 좌우가 몸과 반대다
var _last_team := 1

var _limbs: Array[Limb] = []
var _line := PhysicsRayQueryParameters3D.new()
var _bump := KinematicCollision3D.new()
var _blocked := false  # 마지막 _sweep()이 무언가에 닿아 멈췄는지


func _init() -> void:
	add_to_group("player")
	collision_layer = LAYER_PLAYER
	collision_mask = LAYER_WORLD
	floor_max_angle = FLOOR_LIMIT
	floor_snap_length = 0.35
	floor_constant_speed = true
	var capsule := CapsuleShape3D.new()
	capsule.radius = RADIUS
	capsule.height = HEIGHT
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = capsule
	shape.position.y = HEIGHT * 0.5
	add_child(shape)
	camera = CameraRig.new()
	camera.name = "Camera"
	add_child(camera)
	_line.collision_mask = LAYER_WORLD
	for side: float in [-1.0, 1.0]:
		_limbs.append(Limb.new("hand_l" if side < 0.0 else "hand_r", side, 0 if side < 0.0 else 1, SHOULDER, ARM, HAND_SPOTS))
	for side: float in [-1.0, 1.0]:
		_limbs.append(Limb.new("foot_l" if side < 0.0 else "foot_r", side, 1 if side < 0.0 else 0, HIP, LEG, FOOT_SPOTS))


func _ready() -> void:
	set_physics_process(false)  # setup() 전에는 맵도 진행 상태도 모른다


# 공개 함수 -----------------------------------------------------------------

func setup(map: Node3D) -> void:
	_map = map
	_journey = get_node(^"/root/Journey")
	_kill_y = map.data["kill_y"]
	camera.make_current()
	_wear_pose()
	set_physics_process(true)


## 도착과 낙하 복귀에만 쓴다. at은 설 자리의 발바닥과 바라볼 방향이다.
func place(at: Transform3D) -> void:
	var facing := at.basis.get_euler().y
	# 비탈에서는 둥근 발바닥이 원점보다 먼저 닿는다. 조금 위에서 내려 보내 닿는 자리에 세운다
	var above := Transform3D(Basis(Vector3.UP, facing), at.origin + Vector3.UP * 0.5)
	var down := _sweep(above, Vector3.DOWN)
	global_transform = down if _blocked else above.translated(Vector3.DOWN * 0.5)
	velocity = Vector3.ZERO
	_pace = Vector3.ZERO
	_off_floor = 0.0
	_jump_wish = 0.0
	_latch = Vector2.ZERO
	_ascent = ""
	_leave_wall()
	_peak = global_position.y
	_safe = global_transform
	_go(State.GROUND)
	camera.snap(facing, _chest())


## 든 돌이 놓일 자리. -Z가 몸의 앞이다.
func carry_point() -> Transform3D:
	var facing := Basis(Vector3.UP, rotation.y)
	return Transform3D(facing, global_position + facing * Vector3(0.0, 1.0, -0.42))


## 읽기 전용. 각도는 도, yaw 0은 북쪽(-z)이고 양수는 서쪽이다. contacts는 늘 넷이고 벽 밖에서는 held가 모두 false다.
func snapshot() -> Dictionary:
	var on_wall := _on_wall()
	var normal := Vector3.ZERO  # 몸을 받치는 면. 공중에서는 ZERO다
	if on_wall:
		normal = _normal
	elif _state != State.AIR and is_on_floor():
		normal = get_floor_normal()
	var facing := Basis(Vector3.UP, rotation.y)
	var contacts: Array[Dictionary] = []
	for limb in _limbs:
		contacts.append({
			"limb": limb.title,
			"pos": limb.pos if on_wall else _chest() + facing * limb.at(limb.spots[0]),
			"normal": limb.normal,
			"held": limb.held,
		})
	return {
		"state": "locked" if _journey.traveling else str(State.keys()[_state]).to_lower(),
		"pos": global_position,
		"vel": _pace,
		"yaw": rad_to_deg(rotation.y),
		"cam_yaw": rad_to_deg(camera.yaw),
		"cam_pitch": rad_to_deg(camera.pitch),
		"stamina": _stamina,
		"slope": rad_to_deg(normal.angle_to(Vector3.UP)) if normal != Vector3.ZERO else 0.0,
		"wall": _wall,
		"normal": normal,
		"contacts": contacts,
		"carrying": _carrying(),
		"armed": _armed,
		"focus": _focus,
		"safe": _safe.origin,
	}


## 관절 대역을 Skin 자리에 붙인다. 이 파일이 표현을 아는 곳은 여기뿐이고 붙인 뒤로는 부르지 않는다.
## blockout.dress()는 이미 Skin이 있는 조각을 건너뛰므로, 아트 장면이 있으면 자리를 비워 그 장면을 붙이게 한다.
func _wear_pose() -> void:
	var art: String = "res://art/%s/player.tscn" % _map.data["map"]
	if ResourceLoader.exists(art) or not ResourceLoader.exists(POSE_PATH):
		return
	var pose := load(POSE_PATH) as GDScript
	if pose != null and pose.can_instantiate():
		var skin: Node3D = pose.new()
		skin.name = "Skin"
		add_child(skin)


# 틱 -----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_read_taps()
	var before := global_position
	if not _journey.traveling:
		camera.look(delta)
		_tick(delta)
		if _carrying():
			_armed = false
		if global_position.y < _kill_y:
			place(_safe)
			before = global_position
	_pace = (global_position - before) / delta
	var prop := _find_focus()
	_focus = str(prop.get_meta("id")) if prop != null else ""
	camera.follow(delta, _chest(), _normal if _on_wall() else Vector3.ZERO, _pace.length() > 0.2)


func _tick(delta: float) -> void:
	_clock += delta
	_regrip -= delta
	_jump_wish = GRACE if _tapped[&"jump"] else _jump_wish - delta
	_read_run(delta)
	if _stick().normalized().dot(_latch) < 0.7:  # 놓거나 다른 쪽으로 밀었다
		_latch = Vector2.ZERO
	match _state:
		State.GROUND:
			_tick_ground(delta)
		State.AIR:
			_tick_air(delta)
		State.CLIMB:
			_tick_climb(delta)
		State.MANTLE:
			_tick_path(delta)
		State.DODGE:
			_tick_dodge(delta)
		State.KICK, State.SWING:
			_tick_act(delta)


func _go(state: State) -> void:
	_state = state
	_clock = 0.0
	_push = 0.0
	_struck = false
	_wedged = 0.0


## 새로 눌린 동작을 모은다. is_action_just_pressed만 보면 이 틱이 지난 뒤 같은 프레임에 들어온 입력을 놓친다.
func _read_taps() -> void:
	for action in TAPS:
		var down := Input.is_action_pressed(action)
		_tapped[action] = Input.is_action_just_pressed(action) or (down and not _down.get(action, false))
		_down[action] = down


func _read_run(delta: float) -> void:
	if Input.is_action_pressed(&"run"):
		_run_press += delta
	else:
		if _run_press > 0.0 and _run_press < RUN_TAP:
			_run_on = true
		_run_press = 0.0
	if _stick() == Vector2.ZERO:
		_run_on = false
	_running = (_run_on or _run_press > 0.0) and not _carrying()


## x는 오른쪽, y는 뒤쪽이다. 길이는 1을 넘지 않는다.
func _stick() -> Vector2:
	return Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")


## 카메라를 기준으로 가려는 쪽. 벽에서 다른 뜻으로 읽던 스틱은 놓았다 다시 밀 때까지 쓰지 않는다.
## 그러지 않으면 앞으로 민 채 절벽을 내려온 몸이 발을 딛자마자 다시 벽을 오른다.
func _wish() -> Vector3:
	if _latch != Vector2.ZERO:
		return Vector3.ZERO
	var stick := _stick()
	return Basis(Vector3.UP, camera.yaw) * Vector3(stick.x, 0.0, stick.y)


# 땅과 공중 ------------------------------------------------------------------

func _tick_ground(delta: float) -> void:
	_rest(delta)
	var wish := _wish()
	if _tapped[&"dodge"]:
		_dodge_way = wish.normalized() if wish != Vector3.ZERO else global_transform.basis.z
		_go(State.DODGE)
		_clock = delta
		_tick_dodge(delta)
	elif _tapped[&"attack"]:
		_map.drop_carried()
		_armed = true
		_go(State.SWING)
	elif _tapped[&"kick"]:
		_go(State.KICK)
	elif _jump_wish > 0.0:
		_jump(delta)
	else:
		if _tapped[&"interact"]:
			_interact()
		_walk(wish, delta)


func _walk(wish: Vector3, delta: float) -> void:
	_drive(wish * (RUN if _running else WALK), GROUND_ACCEL, delta)
	_turn(wish, delta)
	move_and_slide()
	if is_on_floor():
		_off_floor = 0.0
		_peak = global_position.y
		_note_ground(delta)
	else:
		_off_floor += delta
		if _off_floor > GRACE:
			_go(State.AIR)
			return
	if wish.length() < 0.3 or _stamina <= 0.0 or _carrying():
		_push = 0.0
	elif not _press_wall(wish.normalized(), delta) and is_on_floor() and not _running:
		_step_over_edge(wish.normalized())


func _jump(delta: float) -> void:
	_jump_wish = 0.0
	velocity.y = JUMP + GRAVITY * delta * 0.5  # 틱으로 잘라 더해도 꼭대기가 1.2 m가 된다
	_peak = global_position.y
	_go(State.AIR)
	_tick_air(delta)


func _tick_air(delta: float) -> void:
	var wish := _wish()
	var flat := _flat(velocity)
	if wish != Vector3.ZERO:
		flat = flat.move_toward(wish * (RUN if _running else WALK), AIR_ACCEL * delta)
	velocity = Vector3(flat.x, velocity.y - GRAVITY * delta, flat.z)
	_turn(wish, delta)
	var before := global_position
	move_and_slide()
	_peak = maxf(_peak, global_position.y)
	if is_on_floor():
		var drop := _peak - global_position.y
		_off_floor = 0.0
		_go(State.GROUND)
		if drop > 0.05:
			landed.emit(drop)
		return
	if _catch_wall():
		return
	# 급사면 둘 사이에 끼면 어느 쪽도 바닥이 아니라 뛸 수 없다. 멈춘 채 잠시 지나면 디딘 것으로 본다
	_wedged = _wedged + delta if global_position.distance_to(before) < 0.002 else 0.0
	if _wedged > 0.25:
		_off_floor = 0.0
		_go(State.GROUND)


## 앞에서 빠르고 뒤에서 느리다. 평균은 4 m를 0.35 s에 가는 속도다.
func _tick_dodge(delta: float) -> void:
	_rest(delta)
	var share := clampf((_clock - delta * 0.5) / DODGE_TIME, 0.0, 1.0)
	var run := _dodge_way * DODGE_LENGTH / DODGE_TIME * lerpf(1.6, 0.4, share)
	velocity = Vector3(run.x, _fall(delta), run.z)
	move_and_slide()
	if _clock > DODGE_TIME - 0.001:
		_go(State.GROUND)


## 발차기와 칼질. 발을 멈추고 STRIKE_AT에 한 번 닿는다.
func _tick_act(delta: float) -> void:
	_rest(delta)
	_drive(Vector3.ZERO, GROUND_ACCEL, delta)
	move_and_slide()
	if not _struck and _clock >= STRIKE_AT:
		_struck = true
		_strike()
	if _clock >= ACT_TIME:
		_go(State.GROUND)


func _drive(target: Vector3, accel: float, delta: float) -> void:
	var flat := _flat(velocity).move_toward(target, accel * delta)
	velocity = Vector3(flat.x, _fall(delta), flat.z)


func _fall(delta: float) -> float:
	return 0.0 if is_on_floor() else velocity.y - GRAVITY * delta


func _turn(way: Vector3, delta: float) -> void:
	if way != Vector3.ZERO:
		rotation.y = rotate_toward(rotation.y, atan2(-way.x, -way.z), TURN * delta)


## 설 수 있는 면에서만 기력이 찬다.
func _rest(delta: float) -> void:
	if is_on_floor():
		_stamina = minf(_stamina + STAMINA_GAIN * delta, STAMINA)


## 사방 0.7 m에 바닥이 있는 완만한 자리만 낙하 복귀 지점으로 삼는다.
func _note_ground(delta: float) -> void:
	if _ascent != "":
		var under := _ray(_chest(), global_position + Vector3.DOWN * 0.4)
		if not under.is_empty() and _owner_id(under["collider"]) != _ascent:
			_ascent = ""
	_safe_in -= delta
	if _safe_in > 0.0 or get_floor_angle() > deg_to_rad(32.0):
		return
	_safe_in = 0.25
	for side: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		if not _has_floor(global_position + side * 0.7):
			return
	_safe = global_transform


# 벽에 붙고 떨어지기 -----------------------------------------------------------

func _on_wall() -> bool:
	return _state == State.CLIMB or _state == State.MANTLE


## 벽을 PUSH_TIME 동안 밀면 붙는다. 붙었으면 true다.
func _press_wall(way: Vector3, delta: float) -> bool:
	var face := _face_ahead(way)
	_push = 0.0 if face.is_empty() else _push + delta
	return _push >= PUSH_TIME and _attach(face)


## 공중에서는 닿기만 하면 붙는다.
func _catch_wall() -> bool:
	if _regrip > 0.0 or _stamina <= 0.0 or _carrying():
		return false
	for i in get_slide_collision_count():
		var bump := get_slide_collision(i)
		for j in bump.get_collision_count():
			var face := _face_ahead(-_flat(bump.get_normal(j)).normalized())
			if not face.is_empty() and _attach(face):
				return true
	return false


## way 쪽 바로 앞에 붙을 수 있는 벽. 처음 맞은 면이 잡히지 않는 면이면 없는 것으로 본다.
func _face_ahead(way: Vector3) -> Dictionary:
	for height: float in [CHEST, 0.7]:
		var from := global_position + Vector3.UP * height
		var hit := _ray(from, from + way * ATTACH_REACH)
		if _is_face(hit) and _flat(hit["normal"]).normalized().dot(way) < -0.7:
			return hit
	return {}


## 손발 넷이 모두 짚을 곳이 있을 때만 붙는다. 몸은 그 자리에 있고 방향만 벽으로 돈다.
func _attach(face: Dictionary) -> bool:
	var normal := _limit_tilt(face["normal"])
	var holds := _all_holds(global_position, _wall_basis(normal))
	if holds.is_empty():
		return false
	for i in _limbs.size():
		_limbs[i].plant(holds[i])
	_latch_stick(1.0)
	_go(State.CLIMB)
	_begin_wall(face, normal)
	if _faces_outward():
		camera.swing_behind()
	return true


func _begin_wall(face: Dictionary, normal: Vector3) -> void:
	_wall = _owner_id(face["collider"])
	_normal = normal
	_touch = face["normal"]
	_touching = false
	_armed = false  # 두 손이 모두 벽을 짚는다
	velocity = Vector3.ZERO
	if _ascent != _wall:
		_ascent = _wall
		_low = global_position.y
	climb_started.emit(_wall)


func _leave_wall() -> void:
	_wall = ""
	_path.clear()
	for limb in _limbs:
		limb.held = false
		limb.swing = 1.0


func _let_go(reason: String) -> void:
	velocity = _flat(_normal).normalized() * 2.0  # 떨어지며 벽을 다시 스치지 않게 살짝 밀어낸다
	_regrip = REGRIP
	_peak = global_position.y
	_leave_wall()
	_go(State.AIR)
	slipped.emit(reason)


func _stand() -> void:
	velocity = Vector3.ZERO
	_off_floor = 0.0
	_leave_wall()
	apply_floor_snap()
	_go(State.GROUND)


## 벽에서의 스틱. x는 몸의 오른쪽, y는 위다.
func _wall_stick() -> Vector2:
	var stick := _stick()
	if _latch != Vector2.ZERO:
		return Vector2(0.0, _latch_rise * stick.length())
	if stick == Vector2.ZERO:
		_mirrored = _faces_outward() and not camera.swinging
	return Vector2(-stick.x if _mirrored else stick.x, -stick.y)


## 붙는 순간의 스틱이 벽에서의 뜻(rise 1은 위, -1은 아래)과 다른 쪽이면, 놓을 때까지 그 뜻으로 읽는다.
## 카메라가 몸 뒤로 도는 동안 오르내림이 뒤집히지 않는다.
func _latch_stick(rise: float) -> void:
	var stick := _stick().normalized()
	_latch_rise = rise
	_latch = Vector2.ZERO if stick.dot(Vector2(0.0, -rise)) > 0.7 else stick
	_mirrored = false


func _faces_outward() -> bool:
	return (Basis(Vector3.UP, camera.yaw) * Vector3.FORWARD).dot(_normal) > 0.2


# 벽에서 움직이기 --------------------------------------------------------------

func _tick_climb(delta: float) -> void:
	_jump_wish = 0.0  # 벽에서는 뛰지 않는다
	if _tapped[&"dodge"]:
		_let_go("released")
		return
	var stick := _wall_stick()
	if stick.y > 0.3 and _climb_onto():
		return
	if stick.y < -0.3 and _floor_underfoot():
		_stand()
		return
	var before := global_position
	_crawl(stick, delta)
	var drift := (global_position - before) / delta if stick != Vector2.ZERO else Vector3.ZERO
	if drift.length() > 0.2:
		_stamina = maxf(_stamina - STAMINA_COST * delta, 0.0)
		if _stamina == 0.0:
			_let_go("stamina")
			return
	_low = minf(_low, global_position.y)
	_turn(-_flat(_normal), delta)
	_tend_limbs(delta, drift)


## 스틱이 가리키는 쪽으로 간다. 짚을 곳이 없으면 옆과 위아래 가운데 갈 수 있는 쪽만 남긴다.
func _crawl(stick: Vector2, delta: float) -> void:
	if stick == Vector2.ZERO and _touching:
		return
	for part: Vector2 in [stick, Vector2(stick.x, 0.0), Vector2(0.0, stick.y)]:
		var step := _try_step(part, delta)
		if step != null:
			_take(step, delta)
			return


## 닿은 면에서 살짝 뜨고, 면을 따라 옮기고, 다시 면까지 붙는다. 모두 캡슐로 쓸어 본 자리라 바위를 지나지 않는다.
func _try_step(part: Vector2, delta: float) -> Step:
	var axes := _surface_axes()
	var rise := CLIMB_UP if part.y > 0.0 else CLIMB_DOWN
	var at := _sweep(global_transform, _touch * LIFT)
	var lifted := at.origin.distance_to(global_position)
	at = _sweep(at, (axes.x * part.x * CLIMB_SIDE + axes.y * part.y * rise) * delta)
	var corner := _corner_normal()
	if _blocked:  # 막아선 면을 따라 남은 만큼 간다
		at = _sweep(at, _bump.get_remainder().slide(_bump.get_normal()))
	at = _sweep(at, -_touch * (lifted + PULL))
	var step := Step.new()
	step.at = at
	step.touching = _blocked
	step.touch = _contact_normal(corner)
	step.holds = _all_holds(at.origin, _wall_basis(_normal))
	if step.holds.is_empty():
		return null
	return step


func _take(step: Step, delta: float) -> void:
	global_transform = step.at
	_touch = step.touch
	_touching = step.touching
	# 설 수 있는 윗면은 벽의 방향이 아니므로 뺀다
	var sum := _touch if _touch.y < 0.7 else Vector3.ZERO
	for hold in step.holds:
		var normal: Vector3 = hold["normal"]
		if normal.y < 0.7:
			sum += normal
	if sum.length() > 0.5:
		_normal = _limit_tilt(_normal.slerp(sum.normalized(), 1.0 - exp(-10.0 * delta)).normalized())


## 몸이 닿은 면을 따라가는 축. x는 오른쪽, y는 위쪽이다.
## 고르게 편 _normal이 아니라 실제로 닿은 면을 쓰므로 모퉁이와 처마에서도 면을 떠나지 않고 돈다.
func _surface_axes() -> Basis:
	if _touch.y < 0.7:
		return _wall_basis(_touch)
	# 설 수 없을 만큼 얕은 턱을 딛고 있다. 옆으로는 턱 위를 지나고, 오르면 벽 쪽으로, 내려가면 바깥으로 돌아 나간다
	var side := _wall_basis(_normal).x.slide(_touch).normalized()
	var rise := Vector3.UP.slide(_touch)
	if rise.length() < 0.05:
		rise = -_flat(_normal)
	return Basis(side, rise.normalized(), _touch)


## 가는 쪽을 막아선 벽의 법선. 닿은 면과 함께 셈해야 직각보다 좁은 안쪽 모퉁이에서도 옆 벽으로 옮겨 간다.
## 이것을 빼면 다시 붙을 때 지금 면만 느껴져 모퉁이에 갇힌다.
func _corner_normal() -> Vector3:
	if _blocked and _bump.get_normal().y < 0.7 and _grips(_bump.get_collider()):
		return _bump.get_normal()
	return Vector3.ZERO


## 마지막 _sweep()이 닿은 면들과 corner의 평균 법선. 닿지 않았으면 벽의 방향으로 조금씩 돌려 다시 찾는다.
func _contact_normal(corner: Vector3) -> Vector3:
	var sum := Vector3.ZERO
	if _blocked:
		for i in _bump.get_collision_count():
			sum += _bump.get_normal(i)
	sum = sum.normalized() + corner
	if sum.length() < 0.1:
		sum = _touch.slerp(_normal, 0.25)
	return sum.normalized()


## 발밑에 설 바닥이 닿아 있는지. 비탈에서는 둥근 발바닥이 먼저 닿아 원점이 _sole()만큼 뜬다.
func _floor_underfoot() -> bool:
	var from := global_position + Vector3.UP * RADIUS
	var hit := _ray(from, from + Vector3.DOWN * RADIUS * 1.6)
	return _is_floor(hit) and from.distance_to(hit["position"]) < RADIUS + 0.06 + _sole(hit["normal"])


# 턱 넘기 -------------------------------------------------------------------

## 설 수 있는 윗면이 LIP_LIMIT 안으로 내려왔고 거기까지 캡슐이 지나가면 올라선다. 깊은 자리부터 찾는다.
func _climb_onto() -> bool:
	var inward := -_flat(_normal).normalized()
	var eye := global_position + Vector3.UP * EYE
	for depth: float in [0.85, 0.6, 0.45]:
		var over := eye + inward * depth
		if not _ray(eye, over).is_empty():
			continue
		var top := _ray(over, over + Vector3.DOWN * (EYE - 0.1))
		if not _is_floor(top):
			continue
		var normal: Vector3 = top["normal"]
		var spot: Vector3 = top["position"]
		var grade := -normal.dot(inward) / normal.y  # 안쪽으로 1 m 가는 동안 오르는 높이
		if spot.y - grade * (depth - RADIUS) - global_position.y > LIP_LIMIT:
			continue
		var stand := spot + Vector3.UP * (_sole(normal) + 0.03)
		for slack: float in [0.05, 0.2, 0.4]:
			# 턱 바깥으로 slack만큼 물러난 채 윗면과 나란한 높이까지 올랐다가 안으로 들어간다
			var out := depth + slack
			var brink := stand - inward * out + Vector3.UP * (slack * 0.5 - grade * out)
			brink.y = maxf(brink.y, global_position.y)
			if _passable([global_position, brink, stand]):
				_follow_path([brink, stand], true)
				return true
	return false


## 걸어서 가장자리를 넘으면 벽을 보고 돌아 붙는다. 아래에 붙을 벽이 없으면 그대로 걸어 나가 떨어진다.
func _step_over_edge(way: Vector3) -> bool:
	if _has_floor(global_position + way * RADIUS):
		return false
	var face := _face_below(way)
	if face.is_empty():
		return false
	var normal := _limit_tilt(face["normal"])
	var brow: Vector3 = face["position"]
	var away := _flat(normal).normalized()
	var start := global_position + Vector3.UP * 0.05
	for slack: float in [0.06, 0.25, 0.45]:
		var over := brow + away * (RADIUS + slack)
		over.y = start.y
		var low := over + Vector3.DOWN * HANG
		if not _passable([start, over, low]):
			continue
		var rest := _sweep(Transform3D(global_transform.basis, low), -away * (slack + 0.3)).origin
		if _all_holds(rest, _wall_basis(normal)).is_empty():
			continue
		_latch_stick(-1.0)
		_follow_path([start, over, low, rest], false)
		_begin_wall(face, normal)
		camera.swing_behind()
		return true
	return false


## 가장자리 바깥으로 나간 자리에서 몸 쪽으로 되돌아 쏘아 찾은 벽
func _face_below(way: Vector3) -> Dictionary:
	var out := _chest() + way * 1.2
	if not _ray(_chest(), out).is_empty():
		return {}
	for down: float in [0.3, 0.6, 1.0]:
		var low := out + Vector3.DOWN * (CHEST + down)
		if not _ray(out, low).is_empty():
			return {}  # 바로 아래에 바닥이 있어 붙을 일이 없다
		var hit := _ray(low, low - way * 1.6)
		if _is_face(hit) and _flat(hit["normal"]).normalized().dot(way) > 0.4:
			return hit
	return {}


func _passable(points: Array[Vector3]) -> bool:
	for i in points.size() - 1:
		if test_move(Transform3D(global_transform.basis, points[i]), points[i + 1] - points[i]):
			return false
	return true


func _follow_path(points: Array[Vector3], up: bool) -> void:
	_go(State.MANTLE)
	_path = points
	_path_up = up


## 미리 쓸어 본 길을 일정한 빠르기로 지난다. 손발은 그동안에도 벽과 윗면을 짚는다.
func _tick_path(delta: float) -> void:
	var before := global_position
	var room := PATH_SPEED * delta
	while room > 0.0 and not _path.is_empty():
		var gap := global_position.distance_to(_path[0])
		global_position = global_position.move_toward(_path[0], room)
		room -= gap
		if room >= 0.0:
			_path.pop_front()
	_stamina = maxf(_stamina - STAMINA_COST * delta, 0.0)
	_turn(-_flat(_normal), delta)
	_tend_limbs(delta, (global_position - before) / delta)
	if not _path.is_empty():
		return
	if _path_up:
		_finish_top()
	else:
		_go(State.CLIMB)


func _finish_top() -> void:
	var wall := _wall
	var gain := global_position.y - _low
	var hit := _ray(_chest(), _chest() - _flat(_normal).normalized() * SUMMIT_LOOK)
	_stand()
	if hit.is_empty() or _owner_id(hit["collider"]) != wall:
		_ascent = ""
		topped.emit(wall, gain)


# 손과 발 -------------------------------------------------------------------

## 짚은 곳을 다시 확인하고, 뒤처진 조를 옮긴다. 한 조가 떠 있는 동안 다른 조는 떼지 않는다.
func _tend_limbs(delta: float, drift: Vector3) -> void:
	var frame := _wall_basis(_normal)
	var busy := false
	for limb in _limbs:
		if limb.swing < 1.0:
			_carry_limb(limb, delta)
			busy = busy or limb.swing < 1.0
		elif limb.held:
			_check_limb(limb, frame)
	if busy:
		return
	var strain: Array[float] = [0.0, 0.0]
	for limb in _limbs:
		strain[limb.team] = maxf(strain[limb.team], _strain(limb, frame))
	var moving := drift.length() > 0.1
	var limit := STRAIN
	if not moving:
		limit = LOOSE * 0.5  # 멈추면 놓친 손발만 다시 짚는다
	elif absf(strain[0] - strain[1]) < 0.05:
		limit = 0.1  # 나란히 짚고 있었다. 한 조가 먼저 나가야 걸음이 엇갈린다
	var team := 1 - _last_team
	if strain[team] <= limit:
		team = _last_team
	if strain[team] <= limit:
		return
	_last_team = team
	for limb in _limbs:
		if limb.team == team and (moving or not limb.held):
			_send_limb(limb, frame, drift)


func _strain(limb: Limb, frame: Basis) -> float:
	if not limb.held:
		return LOOSE
	return (limb.pos - _chest() - frame * limb.at(limb.spots[0])).slide(frame.z).length()


## 손발이 닿을 때의 몸 자리를 미리 보고 그보다 조금 앞을 짚는다. 앞을 짚을 수 없으면 지금 자리에서 찾는다.
func _send_limb(limb: Limb, frame: Basis, drift: Vector3) -> void:
	var speed := drift.length()
	var hold: Dictionary = {}
	limb.time = clampf(STRIDE / maxf(speed, 0.1), 0.12, 0.2)
	if speed > 0.1:
		hold = _find_hold(limb, global_position + drift * limb.time, frame, drift / speed * LEAD)
		# 앞선 자리는 바위 속일 수 있다. 지금 가슴에서 보이는 곳만 쓴다
		if not hold.is_empty() and not _ray(_chest(), hold["position"] + hold["way"] * 0.05).is_empty():
			hold = {}
	if hold.is_empty():
		hold = _find_hold(limb, global_position, frame, Vector3.ZERO)
	if not limb.held:
		limb.pos = _chest() + frame * limb.at(limb.spots[0])
	limb.held = false
	if not hold.is_empty():
		limb.from = limb.pos
		limb.goal = hold
		limb.swing = 0.0


func _carry_limb(limb: Limb, delta: float) -> void:
	limb.swing = minf(limb.swing + delta / limb.time, 1.0)
	if limb.swing == 1.0:
		limb.plant(limb.goal)
		return
	var goal: Vector3 = limb.goal["position"]
	var on_way := limb.from.lerp(goal, smoothstep(0.0, 1.0, limb.swing))
	var hit := _ray(on_way + _normal * 0.3, on_way - _normal * 0.5)
	if hit.is_empty():
		limb.pos = on_way
		return
	limb.normal = hit["normal"]
	limb.pos = hit["position"] + limb.normal * SKIM * sin(PI * limb.swing)


func _check_limb(limb: Limb, frame: Basis) -> void:
	var hit := _ray(limb.pos + limb.way * 0.15, limb.pos - limb.way * 0.05)
	var joint := _chest() + frame * limb.at(limb.joint)
	limb.held = _is_hold(hit) and joint.distance_to(limb.pos) < limb.reach + 0.15
	if limb.held:
		limb.pos = hit["position"]


## origin에 선 몸에서 손발 넷이 짚을 곳. 하나라도 없으면 빈 배열이다.
func _all_holds(origin: Vector3, frame: Basis) -> Array[Dictionary]:
	var holds: Array[Dictionary] = []
	for limb in _limbs:
		var hold := _find_hold(limb, origin, frame, Vector3.ZERO)
		if hold.is_empty():
			return []
		holds.append(hold)
	return holds


## 레이는 캡슐 안의 가슴에서 트인 곳으로만 이어 쏜다. 바위를 사이에 두고 짚는 일이 없다.
## 곧게 뻗어 닿는 곳이 없으면 모서리를 넘는 중이므로 안쪽으로 감아 본다. 젖은 벽에 막혔을 때는 감지 않고 멈춘다.
func _find_hold(limb: Limb, origin: Vector3, frame: Basis, lead: Vector3) -> Dictionary:
	var chest := origin + Vector3.UP * CHEST
	var joint := chest + frame * limb.at(limb.joint)
	var barred := false
	for curl: float in CURLS:
		var outward := (frame.z + frame.x * limb.side * curl).normalized()
		for spot: Vector2 in limb.spots:
			var hover := chest + frame * limb.at(spot) + lead
			var way := chest - hover
			var hit := _ray(chest, hover)  # 손이 가는 길에 바위가 있으면 그 바위를 짚는다
			if hit.is_empty():
				way = outward
				hit = _ray(hover, hover - outward * FEEL)
			if hit.is_empty():  # 손이 턱을 넘었다. 윗면을 위에서 짚는다
				var over := hover - frame.z * OVER
				way = frame.y
				hit = _ray(over, over - frame.y * OVER_DROP)
			elif not _is_hold(hit):
				barred = true
			if _is_hold(hit) and joint.distance_to(hit["position"]) <= limb.reach:
				hit["way"] = way.normalized()
				return hit
		if barred:
			break
	return {}


# 상호작용 ------------------------------------------------------------------
# prop에 보내는 순서는 src/props/prop.gd 머리말을 따른다.

func _carrying() -> bool:
	return _journey.carried() != ""


func _find_focus() -> Node3D:
	if _state == State.GROUND and not _journey.traveling:
		for prop in _props_ahead(HAND_REACH):
			if prop.prompt() != "":
				return prop
	return null


func _interact() -> void:
	var prop := _find_focus()
	if prop != null:
		prop.interact()
	else:
		_map.drop_carried()


func _strike() -> void:
	var kicking := _state == State.KICK
	for prop in _props_ahead(KICK_REACH if kicking else HAND_REACH):
		var taken: bool = prop.kick(global_position) if kicking else prop.hit(global_position)
		if taken:
			return


## 앞쪽 reach 안의 prop. 가까운 순서다. 발밑의 것은 방향을 따지지 않는다.
func _props_ahead(reach: float) -> Array[Node3D]:
	var found: Array[Node3D] = []
	var ahead := -global_transform.basis.z
	for node in get_tree().get_nodes_in_group("prop"):
		var prop := node as Node3D
		var to := prop.global_position - global_position
		var flat := _flat(to)
		if to.length() <= reach and (flat.length() < 0.5 or flat.normalized().dot(ahead) > FRONT):
			found.append(prop)
	found.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _gap(a) < _gap(b))
	return found


func _gap(prop: Node3D) -> float:
	return global_position.distance_squared_to(prop.global_position)


# 물리에 묻는 말 --------------------------------------------------------------

## from에서 motion만큼 캡슐을 곧게 밀었을 때 멈추는 자리. 몸은 옮기지 않는다.
func _sweep(from: Transform3D, motion: Vector3) -> Transform3D:
	_blocked = false
	if motion.is_zero_approx():
		return from
	_blocked = test_move(from, motion, _bump, 0.001, false, 4)
	return from.translated(_bump.get_travel())


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	_line.from = from
	_line.to = to
	return get_world_3d().direct_space_state.intersect_ray(_line)


func _chest() -> Vector3:
	return global_position + Vector3.UP * CHEST


func _has_floor(spot: Vector3) -> bool:
	return _is_floor(_ray(spot + Vector3.UP * 0.5, spot + Vector3.DOWN * 0.7))


static func _is_floor(hit: Dictionary) -> bool:
	return not hit.is_empty() and Vector3.UP.angle_to(hit["normal"]) <= FLOOR_LIMIT


## 짚을 수 있는 물체. 젖은 벽과 지면은 climb 레이어가 없다.
static func _grips(thing: Object) -> bool:
	var body := thing as CollisionObject3D
	return body != null and (body.collision_layer & LAYER_CLIMB) != 0


static func _is_hold(hit: Dictionary) -> bool:
	return not hit.is_empty() and _grips(hit["collider"])


## 몸이 붙을 수 있는 면
static func _is_face(hit: Dictionary) -> bool:
	if not _is_hold(hit):
		return false
	var tilt := Vector3.UP.angle_to(hit["normal"])
	return tilt >= WALL_FROM and tilt <= WALL_TO


## 충돌 물체가 속한 조각의 id. 교체한 조각은 물체가 더 깊이 있을 수 있어 위로 올라가며 찾는다.
static func _owner_id(node: Node) -> String:
	while node != null and not node.has_meta("id"):
		node = node.get_parent()
	return str(node.get_meta("id")) if node != null else ""


## 벽을 마주 본 몸의 틀. x는 오른쪽, y는 벽을 따라 위, z는 벽에서 바깥이다.
static func _wall_basis(normal: Vector3) -> Basis:
	var up := Vector3.UP.slide(normal).normalized()
	return Basis(up.cross(normal), up, normal)


static func _limit_tilt(normal: Vector3) -> Vector3:
	var y := clampf(normal.y, cos(WALL_TO), cos(WALL_FROM))
	return _flat(normal).normalized() * sqrt(1.0 - y * y) + Vector3.UP * y


## 둥근 발바닥이 비탈에 닿아 설 때 원점이 비탈에서 뜨는 높이
static func _sole(normal: Vector3) -> float:
	return RADIUS * (1.0 / normal.y - 1.0)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
