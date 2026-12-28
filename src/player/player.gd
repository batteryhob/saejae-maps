extends CharacterBody3D
## 플레이어의 이동, 등반, 상호작용. 원점은 발바닥이고 캡슐은 벽에서도 곧게 선다.
##
## 자리는 캡슐을 실제로 쓸어 본 결과로만 정하므로 바위에 묻히지 않는다. 벽에서는 캡슐이 닿은 면을 따라
## 연속으로 움직이고, 손발 넷이 모두 잡을 곳을 찾는 자리로만 간다. 손발은 매 틱 레이로 얻은 충돌면 위의 점이다.
## 돌출부와 꼭대기를 구분하지 않는다. 설 수 있는 윗면이 가슴 아래로 내려오면 어디서나 같은 규칙으로 올라선다.
##
## 몸은 짚은 손발이 버티는 만큼만 간다. 대각선의 손과 발이 한 조이고, 한 조가 떠 있는 동안 다른 조는 떼지 않는다.
## 스틱을 놓으면 떠 있던 조가 짚을 때까지 잦아들고, 막혀서 바로 서면 떠 있던 조를 그 자리에 내려놓는다. 그래서 멈춘
## 몸은 넷을 짚고 있다. 턱은 몸과 손발 넷의 자리를 박자(Beat)로 모두 정한 뒤에 넘고, 박자마다 둘 이상이 제자리에서 버틴다.
##
## 부르는 순서는 new(), add_child(), setup(map), place(transform)이다.
## 표현은 snapshot()과 carry_point()를 읽기만 한다. Skin이 없어도 모든 판정이 같다.
## 수치는 모두 [가설]이며 docs/contracts.md 7절에서 왔다. 거기 없는 값은 옆에 이유를 적었다.

signal climb_started(wall_id: String)
signal topped(wall_id: String, gain: float)  ## 벽의 꼭대기에 섰다. gain은 이 벽에서 가장 낮았던 발 높이부터 잰다
signal slipped(reason: String)  ## "released"는 회피로 놓은 것, "stamina"는 기력이 다한 것
signal landed(drop: float)

const CameraRig := preload("res://src/player/camera.gd")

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
const STAMINA_COST := 4.0  # 스틱을 끝까지 밀어 움직이는 동안 초당. 살살 밀면 _effort()가 간 거리로 센다
const CREEP := 0.2  # m/s. 이보다 느린 걸음은 모아서 센다. 막힌 채 밀면 몸이 0.04 m/s로 제자리에서 떨린다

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
const STEP_TIME := 0.15  # 턱을 넘으며 손발을 옮기는 가장 짧은 박자
const ARM_TIME := 0.25  # 몸 옆에서 손을 내밀거나 몸 옆으로 거두는 박자. 돌아서거나 허리를 펴는 동안이다
const SPAN := 1.25  # 턱을 넘을 때 엉덩관절에서 짚은 곳까지. 숙인 상체와 팔이 1.19 m, 다리가 0.99 m이고 나머지는 엉덩이를 낮춰 채운다
const SUMMIT_LOOK := 8.0  # 꼭대기 덮개의 깊이. 이 안에 같은 벽이 없으면 꼭대기다. 돌출부는 뒤로 3.5 m 안에 벽이 있다

# 손발이 더듬는 자리. 가슴에서 잰 (바깥 옆, 벽을 따라 위)이고 첫째가 제자리다. 제자리에서 앞뒤로 0.3 m를
# 오가도 손은 어깨 위, 발은 엉덩이 아래에 남아 팔다리가 접히지 않는다.
const HAND_SPOTS: Array[Vector2] = [
	Vector2(0.26, 0.5), Vector2(0.26, 0.38), Vector2(0.26, 0.08), Vector2(0.1, 0.38), Vector2(0.1, 0.08), Vector2(0.26, 0.62), Vector2(0.1, -0.2)]
const FOOT_SPOTS: Array[Vector2] = [
	Vector2(0.17, -0.9), Vector2(0.17, -0.83), Vector2(0.17, -0.55), Vector2(0.06, -0.83), Vector2(0.06, -0.55), Vector2(0.17, -1.05), Vector2(0.06, -0.3)]
const REST := Vector2(0.26, -0.39)  # 벽에서 뗀 손이 쉬는 몸 옆
const IN_HAND := Vector3(-0.3, 1.0, -0.2)  # 작은 돌을 쥔 왼손. 발바닥에서 몸 방향으로 잰다. 칼은 오른손에 든다
const AT_WAIST := Vector3(-0.1, -0.3, 0.06)  # 벽에서 돌을 차는 허리 뒤. 가슴에서 잰다. 캡슐 안이라 바위에 묻히지 않는다
const STOW_TIME := 0.2  # 돌이 손과 허리 사이를 오가는 시간
const SHOULDER := Vector2(0.19, 0.17)
const HIP := Vector2(0.1, -0.32)
const ARM := 1.0  # 어깨에서 짚는 곳까지. 팔 0.65 m에 몸을 벽으로 기울이는 거리를 더했다
const LEG := 1.05
const SLACK := 0.15  # 짚고 버티는 손발이 ARM, LEG, SPAN을 넘겨 늘어날 수 있는 여유. 이보다 멀면 놓친 것이다. 벽에서는 이 안에서 몸이 느려지다 선다
const FEEL := 1.0  # 벽을 향해 더듬는 깊이
const OVER := 0.6  # 턱을 넘은 손이 윗면을 찾아 들어가는 깊이와 내려가는 높이
const OVER_DROP := 0.7
const CURLS: Array[float] = [0.0, 0.9, 2.5]  # 손발을 몸 안쪽으로 감는 정도(0°, 42°, 68°). 날 선 능각의 등을 돌아 넘을 때 쓴다
const LEAD := 0.24  # 움직이는 쪽으로 앞서 짚는 거리
const STRAIN := 0.3  # 짚은 곳이 제자리에서 이만큼 멀어지면 옮긴다
const STRIDE := 0.27  # 한 조가 옮기는 동안 몸이 가는 거리
const SKIM := 0.04  # 옮기는 손발이 면에서 뜨는 높이. 벽에서 5 cm를 넘지 않는다
const TOUCHDOWN := 0.98  # swing이 이만큼 차면 짚는다. 남은 거리는 1 mm 안팎이다
const TAUT := 1.0  # 다 펴진 채 몸을 붙드는 손발에 더하는 STRAIN. 뒤처진 거리보다 먼저 센다
const LOOSE := 1000.0  # 아무것도 짚지 못한 손발의 STRAIN
const STILL := 0.0002  # 한 틱에 0.2 mm도 못 갔으면 몸이 선 것이다. 끝까지 밀던 스틱을 놓으면 마지막 걸음도 0.4 mm를 넘는다

# 벽을 따라 한 틱 움직여 본 결과. 손발 넷이 모두 짚을 곳을 찾았을 때만 만든다.
class Step:
	var at: Transform3D
	var facing: Vector3  # 넷을 찾은 몸이 벽을 보는 방향. _normal이 된다
	var touch: Vector3
	var touching: bool
	var holds: Array[Dictionary]

# 턱을 넘는 한 박자. 몸이 at에 닿을 때 손발 넷이 있을 자리를 함께 정한다. 앞 박자와 같은 곳을 짚는 손발이 몸을 버틴다.
class Beat:
	var at: Vector3
	var holds: Array[Dictionary]  # _limbs의 순서. 빈 것은 몸 옆에 둔 손이다
	var time := 0.0

	func _init(spot: Vector3, grips: Array[Dictionary]) -> void:
		at = spot
		holds = grips

# 손이나 발 하나. 벽틀의 자리는 가슴에서 잰 (옆, 벽을 따라 위)이고 side가 옆의 부호다.
class Limb:
	var title: String
	var side: float
	var team: int  # 대각선의 손과 발이 한 조다. 한 조가 붙어 있는 동안에만 다른 조가 움직인다
	var joint: Vector2  # 어깨나 엉덩관절
	var reach: float
	var spots: Array[Vector2]  # 첫째가 제자리다. 잡히지 않으면 다음 자리를 차례로 더듬는다
	var hold: Dictionary = {}  # 짚은 자리의 레이 결과. 옮기는 중이면 짚을 자리이고, 비었으면 몸 옆에 둔 손이다
	var held := false
	var pos := Vector3.ZERO
	var normal := Vector3.UP
	var way := Vector3.UP  # 짚은 자리에서 트인 쪽. 매 틱 이쪽에서 레이를 다시 쏜다
	var from := Vector3.ZERO
	var heading := Vector2.ZERO  # 옮길 자리를 고를 때의 벽 스틱
	var airy := false  # 몸 옆에서 나오거나 몸 옆으로 거두는 중이라 면을 스치지 않는다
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
		hold = hit
		pos = hit["position"]
		normal = hit["normal"]
		way = hit["way"]
		held = true
		swing = 1.0

	## hit으로 옮기기 시작한다. 비었으면 몸 옆으로 거둔다. 떠 있던 손발은 지금 자리에서 방향만 바꾼다.
	func launch(hit: Dictionary, seconds: float) -> void:
		if swing < 1.0 and not hold.is_empty():
			way = way.slerp(hold["way"], smoothstep(0.0, 1.0, swing)).normalized()
		airy = hit.is_empty() or hold.is_empty()
		hold = hit
		from = pos
		held = false
		swing = 0.0
		time = seconds

	func drop() -> void:
		hold = {}
		held = false
		swing = 1.0

	## 짚고 있거나 짚으러 가는 중인지. 아니면 hold는 이미 놓친 자리다.
	func sure() -> bool:
		return held or (swing < 1.0 and not hold.is_empty())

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
var _ahead := Vector3.BACK  # 다음에 돌아설 _normal. 돌아서면 넷을 짚을 수 없어 미룬 동안에만 _normal과 다르다
var _touch := Vector3.BACK  # 캡슐이 실제로 닿은 면의 법선. 몸이 움직이는 방향을 정한다
var _touching := false
var _push := 0.0  # 벽을 밀고 있던 시간
var _regrip := 0.0
var _ascent := ""  # 지금 오르는 벽. 돌출부에서 쉬어도 이어지고 다른 땅을 밟으면 끝난다
var _low := 0.0
var _path: Array[Beat] = []  # 턱을 넘는 박자. 몸이 지날 자리는 떠나기 전에 캡슐로 모두 쓸어 봤다
var _path_up := false
var _beat := 0.0  # 지금 박자에서 흐른 시간
var _beat_from := Vector3.ZERO
var _glide := Vector2.ZERO  # 마지막으로 민 벽 스틱. 놓은 뒤에는 떠 있던 손발이 짚을 때까지 이쪽으로 잦아든다
var _creep := Vector3.ZERO  # CREEP보다 느리게 간 걸음의 합. 아직 기력을 내지 않은 몫이다
var _latch := Vector2.ZERO  # 붙는 순간 누르고 있던 스틱. 놓을 때까지 오르거나 내리는 뜻으로 읽는다
var _latch_rise := 0.0
var _mirrored := false  # 벽에서 바깥을 돌아보고 있어 화면의 좌우가 몸과 반대다
var _last_team := 1
var _stow := 0.0  # 돌을 지니는 자리. 0은 손, 1은 허리
var _belt := Basis.IDENTITY  # 허리의 방향. 벽의 기울기를 부드럽게 따른다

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
	_stow = 0.0
	_belt = Basis(Vector3.UP, facing)
	_peak = global_position.y
	_safe = global_transform
	_go(State.GROUND)
	camera.snap(facing, _chest())


## 지닌 돌의 자리. 걷고 달리고 뛸 때는 왼손, 벽에 붙어 있는 동안에는 허리 뒤다. -Z가 몸의 앞이다.
func carry_point() -> Transform3D:
	var facing := Basis(Vector3.UP, rotation.y)
	var hand := global_position + facing * IN_HAND
	var waist := _chest() + _belt * AT_WAIST
	return Transform3D(facing, hand.lerp(waist, smoothstep(0.0, 1.0, _stow)))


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


# 틱 -----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_read_taps()
	var before := global_position
	if not _journey.traveling:
		camera.look(delta)
		_tick(delta)
		if _carrying():
			_armed = false
		_stow_stone(delta)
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
	_running = _run_on or _run_press > 0.0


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
	_feel_floor(delta)
	if _off_floor > GRACE:
		_go(State.AIR)
		return
	if is_on_floor():
		_note_ground(delta)
	if wish.length() < 0.3 or _stamina <= 0.0:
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
	_feel_floor(delta)
	if _clock > DODGE_TIME - 0.001:
		_go(_footing())


## 발차기와 칼질. 발을 멈추고 STRIKE_AT에 한 번 닿는다.
func _tick_act(delta: float) -> void:
	_rest(delta)
	_drive(Vector3.ZERO, GROUND_ACCEL, delta)
	move_and_slide()
	_feel_floor(delta)
	if not _struck and _clock >= STRIKE_AT:
		_struck = true
		_strike()
	if _clock >= ACT_TIME:
		_go(_footing())


## 발밑이 비어 있던 시간을 센다. 회피와 발차기 도중에도 세야 그동안 절벽을 벗어난 것을 안다.
func _feel_floor(delta: float) -> void:
	if is_on_floor():
		_off_floor = 0.0
		_peak = global_position.y
	else:
		_off_floor += delta


## 동작이 끝난 뒤의 상태. 공중에서 끝났으면 회피, 발차기, 점프를 이어 받는 땅으로 돌아가지 않는다.
func _footing() -> State:
	return State.GROUND if _off_floor <= GRACE else State.AIR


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
	if _regrip > 0.0 or _stamina <= 0.0:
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
	_ahead = normal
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
	_glide = Vector2.ZERO
	_creep = Vector3.ZERO
	_path.clear()
	for limb in _limbs:
		limb.drop()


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
		_tick_path(delta)  # 떠 있던 손발이 한 틱 굳지 않게 바로 이어 간다
		return
	if stick.y < -0.3 and _floor_underfoot():
		_stand()
		return
	# 스틱을 놓으면 떠 있던 조가 짚을 때까지만 잦아든다. 길어야 0.2 s이고 다 짚은 틱에 몸이 선다
	var pull := stick
	if stick != Vector2.ZERO:
		_glide = stick
	else:
		pull = _glide * _aloft(delta)
	var before := global_position
	_crawl(pull, stick != Vector2.ZERO, delta)
	var moved := global_position - before
	var drift := moved / delta if pull != Vector2.ZERO else Vector3.ZERO
	var effort := _effort(drift, delta)
	if effort > 0.0:
		_stamina = maxf(_stamina - STAMINA_COST * effort, 0.0)
		if _stamina == 0.0:
			_let_go("stamina")
			return
	_low = minf(_low, global_position.y)
	_turn(-_flat(_normal), delta)
	_tend_limbs(delta, drift, stick, moved.length() < STILL and not _tethered(stick, delta))


## 이 틱이 끝난 뒤에도 떠 있을 손발에 남는 몫. 모두 짚으면 0이다.
func _aloft(delta: float) -> float:
	var share := 0.0
	for limb in _limbs:
		if limb.swing < 1.0:
			share = maxf(share, 1.0 - limb.swing - delta / limb.time)
	return share if share > 1.0 - TOUCHDOWN else 0.0


## 이 틱에 기력을 쓸 시간. 끝까지 밀어 움직이면 delta 그대로이고, 살살 밀면 같은 거리에 같은 기력이 든다.
## 그래서 어떤 세기로 밀거나 끊어 밀어도 한 통은 위로 40 m다.
## CREEP보다 느린 걸음은 벡터로 모은다. 천천히 오른 만큼은 빠짐없이 내고, 제자리에서 떨리는 걸음은 서로 지워진다.
func _effort(drift: Vector3, delta: float) -> float:
	if drift.length() > CREEP:
		return clampf(_climb_time(drift * delta), _glide.length() * delta, delta)
	_creep += drift * delta
	if _creep.length() <= CREEP * delta:
		return 0.0
	var time := _climb_time(_creep)
	_creep = Vector3.ZERO
	return time


## 스틱을 끝까지 밀어 벽에서 way만큼 가는 데 걸리는 시간
static func _climb_time(way: Vector3) -> float:
	return Vector2(_flat(way).length() / CLIMB_SIDE, way.y / (CLIMB_UP if way.y > 0.0 else CLIMB_DOWN)).length()


## 스틱이 가리키는 쪽으로 간다. 짚을 곳이 없으면 옆과 위아래 가운데 갈 수 있는 쪽만 남긴다.
func _crawl(stick: Vector2, pushing: bool, delta: float) -> void:
	if stick == Vector2.ZERO and _touching:
		return
	for part in _parts(stick, pushing):
		var step := _try_step(part, delta)
		if step != null:
			_take(step, delta)
			return


## 차례로 가 볼 방향. 대각선에서 한쪽만 남기면 걸음이 짧아, 곧게 밀면 지나는 틈에도 걸린다.
## 그래서 미는 동안에는 그쪽으로만 곧게 민 걸음까지 본다. 놓은 뒤의 잦아드는 걸음은 늘리지 않는다.
func _parts(stick: Vector2, pushing: bool) -> Array[Vector2]:
	var parts: Array[Vector2] = [stick, Vector2(stick.x, 0.0), Vector2(0.0, stick.y)]
	if pushing and stick.x != 0.0 and absf(stick.y) > 0.3:
		parts.append(Vector2(0.0, signf(stick.y)))
	if pushing and stick.y != 0.0 and absf(stick.x) > 0.3:
		parts.append(Vector2(signf(stick.x), 0.0))
	return parts


## 닿은 면에서 살짝 뜨고, 면을 따라 옮기고, 다시 면까지 붙는다. 모두 캡슐로 쓸어 본 자리라 바위를 지나지 않는다.
## tied가 false이면 짚은 손발이 몸을 붙들지 않는다고 치고 본다. 갈 수 있는지 물을 때만 쓴다.
func _try_step(part: Vector2, delta: float, tied := true) -> Step:
	var axes := _surface_axes()
	var rise := CLIMB_UP if part.y > 0.0 else CLIMB_DOWN
	var motion := (axes.x * part.x * CLIMB_SIDE + axes.y * part.y * rise) * delta
	var at := _sweep(global_transform, _touch * LIFT)
	var lifted := at.origin.distance_to(global_position)
	at = _sweep(at, motion * _leash(motion) if tied else motion)
	var corner := _corner_normal()
	if _blocked:  # 막아선 면을 따라 남은 만큼 간다
		at = _sweep(at, _bump.get_remainder().slide(_bump.get_normal()))
	at = _sweep(at, -_touch * (lifted + PULL))
	var step := Step.new()
	step.at = at
	step.touching = _blocked
	step.touch = _contact_normal(corner)
	step.facing = _normal
	step.holds = _all_holds(at.origin, _wall_basis(_normal))
	if step.holds.is_empty() and _ahead != _normal:  # 미뤄 둔 만큼 돌아서면 짚을 수 있는지 본다
		step.facing = _ahead
		step.holds = _all_holds(at.origin, _wall_basis(_ahead))
	if step.holds.is_empty():
		return null
	return step


## 버티는 손발이 놓칠 만큼 몸이 앞서가지 않는다. 다 펴지기 시작하면 느려지고, 그동안 떠 있던 조가 짚어
## 뒤처진 조를 풀어 준다. 돌려주는 값은 motion 가운데 갈 수 있는 몫이다.
func _leash(motion: Vector3) -> float:
	var frame := _wall_basis(_normal)
	var share := 1.0
	for limb in _limbs:
		var arm := _arm(limb, frame)
		if limb.held and arm.dot(motion) > 0.0:
			share = minf(share, (limb.reach + SLACK - arm.length()) / SLACK)
	return maxf(share, 0.0)


## 다 펴진 손발이 몸을 붙들고 있는지. 그 손발만 아니면 갈 수 있으므로 막혀 선 것이 아니다.
func _tethered(stick: Vector2, delta: float) -> bool:
	var frame := _wall_basis(_normal)
	var stretched := func(limb: Limb) -> bool: return limb.held and _arm(limb, frame).length() > limb.reach
	if stick == Vector2.ZERO or not _limbs.any(stretched):
		return false
	for part in _parts(stick, true):
		var step := _try_step(part, delta, false)
		if step != null and step.at.origin.distance_to(global_position) > STILL:
			return true
	return false


## 옮겨 간 자리에서 벽 쪽으로 조금 돌아선다. step이 찾은 손발은 돌아서기 전의 것이므로, 돌아서도 넷을 짚을 때만 돈다.
## 확인 없이 돌면 젖은 면 곁에서 발 디딜 곳을 잃고, 거기서는 짧은 걸음이 모두 막힌다.
func _take(step: Step, delta: float) -> void:
	global_transform = step.at
	_normal = step.facing
	_touch = step.touch
	_touching = step.touching
	# 설 수 있는 윗면은 벽의 방향이 아니므로 뺀다
	var sum := _touch if _touch.y < 0.7 else Vector3.ZERO
	for hold in step.holds:
		var normal: Vector3 = hold["normal"]
		if normal.y < 0.7:
			sum += normal
	_ahead = _normal
	if sum.length() > 0.5:
		_ahead = _limit_tilt(_normal.slerp(sum.normalized(), 1.0 - exp(-10.0 * delta)).normalized())
	if not _all_holds(global_position, _wall_basis(_ahead)).is_empty():
		_normal = _ahead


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

## 설 수 있는 윗면이 LIP_LIMIT 안으로 내려왔고 거기까지 캡슐이 지나가면 올라선다. 깊은 윗면부터 찾는다.
## 턱 바깥에서 디딘 발이 그대로 설 자리가 되도록 턱 가까이에 선다. 손발이 모자라면 가장 덜 늘어나는 길로 간다.
func _climb_onto() -> bool:
	var inward := -_flat(_normal).normalized()
	var eye := global_position + Vector3.UP * EYE
	var best: Array[Beat] = []
	var least := INF
	var seen := INF
	for depth: float in [0.85, 0.6, 0.45]:
		var edge := _edge_from(eye, inward, depth)
		if edge.is_empty() or edge["position"].y - global_position.y > LIP_LIMIT:
			continue
		var lip: float = (edge["position"] - eye).dot(inward)
		if absf(lip - seen) < 0.03:
			continue  # 방금 살핀 턱이다
		seen = lip
		for inset: float in [0.22, 0.1, 0.4]:
			var top := _below(eye, inward * (lip + inset))
			if not _is_floor(top):
				continue
			var normal: Vector3 = top["normal"]
			var grade := -normal.dot(inward) / normal.y  # 안쪽으로 1 m 가는 동안 오르는 높이
			var stand: Vector3 = top["position"] + Vector3.UP * (_sole(normal) + 0.03)
			for slack: float in [0.12, 0.2, 0.4]:
				# 턱 바깥으로 slack만큼 물러난 채 윗면과 나란한 높이까지 올랐다가 안으로 들어간다
				var out := inset + RADIUS + slack
				var brink := stand - inward * out + Vector3.UP * (slack * 0.25 - grade * out)
				brink.y = maxf(brink.y, global_position.y)
				if not _passable([global_position, brink, stand]):
					continue
				var beats := _plan_up(eye, inward, lip, inset, brink, stand)
				var stretch := _stretch(beats, _gripped())
				if stretch <= SPAN:
					_follow_path(beats, true)
					return true
				if stretch < least:
					least = stretch
					best = beats
	if best.is_empty():
		return false
	_follow_path(best, true)
	return true


## 턱을 오르는 박자. 먼저 움직일 조가 손은 턱 위, 발은 턱 밑을 짚는다. 다른 조의 발이 설 자리에 올라서고 남은 발이
## 따라온다. 손은 몸이 두 발 위로 넘어올 때까지 턱을 누르다가 마지막 박자에 거둔다.
func _plan_up(eye: Vector3, inward: Vector3, lip: float, inset: float, brink: Vector3, stand: Vector3) -> Array[Beat]:
	var frame := _wall_basis(_normal)
	var lead := _lead_team()
	var foot := 3 - lead
	var high := global_position.lerp(brink, 0.55)
	var tops: Array[Dictionary] = []
	for i in _limbs.size():
		var limb := _limbs[i]
		var across := frame.x * limb.side
		if i > 1:
			tops.append(_top_hold(eye, across, inward, [Vector2(0.1, lip + inset), Vector2(0.0, lip + inset)]))
		elif limb.sure() and limb.hold["normal"].y > 0.7 and _span(brink, limb.hold) <= SPAN:
			tops.append(limb.hold)  # 이미 턱 위를 짚었다
		else:
			tops.append(_hand_top(eye, across, inward, lip, inset))
	# 턱 밑 디딤. 오를 높이가 얼마 안 남았으면 지금 디딘 곳이 그 자리이고, 거기도 멀면 바로 턱 위를 딛는다
	var under := tops[foot]
	if _limbs[foot].sure() and _span(high, _limbs[foot].hold) <= SPAN:
		under = _limbs[foot].hold
	for drop: float in [0.85, 0.6, 0.35]:
		if drop > brink.y - global_position.y - 0.2:
			continue
		var hold := _find_hold(_limbs[foot], brink + Vector3.DOWN * drop, frame, Vector3.ZERO)
		if not hold.is_empty() and _span(high, hold) <= SPAN:
			under = hold
			break
	var first: Array[Dictionary] = []
	var second: Array[Dictionary] = []
	for i in _limbs.size():
		second.append(under if i == foot else tops[i])
		first.append(second[i] if _limbs[i].team == lead else _limbs[i].hold)
	var stood: Array[Dictionary] = [{}, {}, tops[2], tops[3]]
	return [
		Beat.new(global_position.lerp(brink, 0.25), first),
		Beat.new(high, second),
		Beat.new(brink, tops),
		Beat.new(brink.lerp(stand, 0.5), tops),
		Beat.new(stand, stood),
	]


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
		var finals := _all_holds(rest, _wall_basis(normal))
		if finals.is_empty():
			continue
		var beats := _plan_down(start, over, low, rest, normal, finals)
		if beats.is_empty():
			continue
		for i: int in [2, 3]:
			_limbs[i].plant(beats[0].holds[i])
		_last_team = 1 - _last_team
		_latch_stick(-1.0)
		_follow_path(beats, false)
		_begin_wall(face, normal)
		camera.swing_behind()
		return true
	return false


## 턱을 내려가는 박자. 두 발로 선 채 돌아서서 손으로 턱을 누르고, 한 발을 벽에 내려 디딘 다음 다른 조가 매달릴
## 자리(finals)로 간다. 먼저 내려간 조가 마지막에 따라간다. 버틸 손발이 둘이 안 되면 빈 배열이다.
func _plan_down(start: Vector3, over: Vector3, low: Vector3, rest: Vector3, normal: Vector3, finals: Array[Dictionary]) -> Array[Beat]:
	var frame := _wall_basis(normal)
	var inward := -_flat(normal).normalized()
	var eye := over + Vector3.UP
	var edge: Dictionary = {}
	for depth: float in [0.85, 0.6, 0.45, 1.1]:
		edge = _edge_from(eye, inward, depth)
		if not edge.is_empty():
			break
	if edge.is_empty():
		return []
	var lip: float = (edge["position"] - eye).dot(inward)
	var lead := 1 - _last_team
	var foot := 3 - lead
	var sink := over.lerp(low, 0.33)
	var facing := Basis(Vector3.UP, rotation.y)
	var stood: Array[Dictionary] = []
	var pressed: Array[Dictionary] = []
	for i in _limbs.size():
		var limb := _limbs[i]
		if i > 1:
			# 발은 지금 선 자리를 그대로 딛고 그 위에서 몸만 돈다. 가장자리를 벗어난 발은 안쪽을 디딘다
			var sole := _top_hold(start + Vector3.UP, facing.x * limb.side, inward,
				[Vector2(0.1, 0.0), Vector2(0.1, 0.12), Vector2(0.04, 0.2), Vector2(0.0, 0.3)])
			stood.append(sole)
			pressed.append(sole)
			continue
		var press := finals[i]
		if press["normal"].y < 0.7 or _span(over, press) > SPAN:
			press = _hand_top(eye, frame.x * limb.side, inward, lip, 0.1)
			if finals[i]["normal"].y > 0.7 and _is_hold(press):
				finals[i] = press  # 어느 쪽이든 턱 위다. 매달린 뒤에 또 옮기지 않는다
		stood.append({})
		pressed.append(press)
	var under := stood[foot]
	for drop: float in [0.85, 0.6, 1.1]:
		var hold := _find_hold(_limbs[foot], over + Vector3.DOWN * drop, frame, Vector3.ZERO)
		if not hold.is_empty() and _span(sink, hold) <= SPAN:
			under = hold
			break
	var stepped: Array[Dictionary] = []
	var crossed: Array[Dictionary] = []
	for i in _limbs.size():
		stepped.append(under if i == foot else pressed[i])
		crossed.append(stepped[i] if _limbs[i].team == lead else finals[i])
	var beats: Array[Beat] = [
		Beat.new(start, stood),
		Beat.new(over, pressed),
		Beat.new(sink, stepped),
		Beat.new(over.lerp(low, 0.67), crossed),
		Beat.new(low, finals),
		Beat.new(rest, finals),
	]
	if _stretch(beats, stood) == INF:
		return []
	return beats


## eye에서 수평으로 over만큼 나가 그 아래 있는 면. 사이에 바위가 있으면 비었다.
func _below(eye: Vector3, over: Vector3) -> Dictionary:
	if not _ray(eye, eye + over).is_empty():
		return {}
	return _ray(eye + over, eye + over + Vector3.DOWN * (EYE - 0.1))


## depth만큼 안쪽에 있는 윗면을 바깥으로 되짚어 그 윗면이 끝나는 자리. 설 수 있는 윗면이 없으면 비었다.
func _edge_from(eye: Vector3, inward: Vector3, depth: float) -> Dictionary:
	var edge := _below(eye, inward * depth)
	if not _is_floor(edge):
		return {}
	while depth > 0.2:
		depth -= 0.05
		var next := _below(eye, inward * depth)
		if not _is_floor(next) or absf(next["position"].y - edge["position"].y) > 0.08:
			break
		edge = next
	return edge


## 윗면에서 손발이 디딜 자리. spots는 (바깥 옆, 안쪽)이고 앞의 것부터 찾는다.
func _top_hold(eye: Vector3, across: Vector3, inward: Vector3, spots: Array[Vector2]) -> Dictionary:
	for spot in spots:
		var hit := _below(eye, across * spot.x + inward * spot.y)
		if _is_floor(hit):
			hit["way"] = Vector3.UP
			return hit
	return {}


## 턱을 누를 손의 자리. 턱에서 손 하나 길이만큼 안쪽이고, 거기가 막혔으면 가운데로 모은다.
func _hand_top(eye: Vector3, across: Vector3, inward: Vector3, lip: float, inset: float) -> Dictionary:
	return _top_hold(eye, across, inward, [Vector2(0.26, lip + 0.14), Vector2(0.18, lip + 0.14),
		Vector2(0.26, lip + 0.24), Vector2(0.1, lip + 0.16), Vector2(0.0, lip + inset)])


## 먼저 움직일 조. 떠 있는 조가 있으면 그 조이고 없으면 다음 차례다.
func _lead_team() -> int:
	for limb in _limbs:
		if limb.swing < 1.0:
			return limb.team
	return 1 - _last_team


func _gripped() -> Array[Dictionary]:
	var holds: Array[Dictionary] = []
	for limb in _limbs:
		holds.append(limb.hold if limb.held else {})
	return holds


## 박자를 다 지나는 동안 손발이 가장 멀어지는 거리. 버티는 손발이 둘이 안 되는 박자가 있으면 INF다.
func _stretch(beats: Array[Beat], braced: Array[Dictionary]) -> float:
	var worst := 0.0
	var at := global_position
	for beat in beats:
		var count := 0
		for i in _limbs.size():
			var hold := beat.holds[i]
			if hold.is_empty():
				continue
			worst = maxf(worst, _span(beat.at, hold))
			if is_same(hold, braced[i]):  # 앞 박자부터 짚고 있으므로 떠나는 자리에서도 닿아야 한다
				worst = maxf(worst, _span(at, hold))
				count += 1
		if count < 2:
			return INF
		at = beat.at
		braced = beat.holds
	return worst


## at에 선 몸의 엉덩관절에서 짚은 곳까지
static func _span(at: Vector3, hold: Dictionary) -> float:
	return (at + Vector3.UP * (CHEST + HIP.y)).distance_to(hold["position"])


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


func _follow_path(beats: Array[Beat], up: bool) -> void:
	_go(State.MANTLE)
	_path = beats
	_path_up = up
	for limb in _limbs:
		if limb.hold.is_empty():
			limb.pos = _beside(limb)  # 마지막으로 벽을 짚었던 먼 자리가 남아 있다
	_start_beat()


## 몸이 at까지 가는 동안 옮길 손발도 다 짚게 한다. 옮길 손발이 있으면 그만큼 천천히 간다.
func _start_beat() -> void:
	var beat := _path[0]
	_beat = 0.0
	_beat_from = global_position
	var moving: Array[int] = []
	var least := 0.001
	for i in _limbs.size():
		var limb := _limbs[i]
		var hold := beat.holds[i]
		if limb.swing == 1.0 and (is_same(limb.hold, hold) or (limb.hold.is_empty() and hold.is_empty())):
			continue
		moving.append(i)
		least = maxf(least, ARM_TIME if limb.hold.is_empty() or hold.is_empty() else STEP_TIME)
	beat.time = maxf(_beat_from.distance_to(beat.at) / PATH_SPEED, least)
	for i in moving:
		_limbs[i].launch(beat.holds[i], beat.time)


## 미리 쓸어 본 길을 박자대로 지난다. 짚은 손발은 제자리에서 몸을 버티고 매 틱 그 면이 있는지 다시 확인한다.
func _tick_path(delta: float) -> void:
	_stamina = maxf(_stamina - STAMINA_COST * delta, 0.0)
	_turn(-_flat(_normal), delta)
	var left := delta
	while left > 0.0 and not _path.is_empty():
		var beat := _path[0]
		var step := minf(left, beat.time - _beat)
		left -= step
		_beat += step
		global_position = _beat_from.lerp(beat.at, minf(_beat / beat.time, 1.0))
		for limb in _limbs:
			if limb.swing < 1.0:
				_carry_limb(limb, step)
			else:
				_check_limb(limb)
		if _beat > beat.time - 0.0001:
			_path.pop_front()
			if not _path.is_empty():
				_start_beat()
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

## 짚은 곳을 다시 확인하고 뒤처진 조를 옮긴다. 한 조가 떠 있는 동안 다른 조는 떼지 않는다.
## 몸이 막혀 섰으면(stopped) 떠 있던 손발을 그 자리에 내려놓고, 놓친 손발만 다시 짚는다.
func _tend_limbs(delta: float, drift: Vector3, stick: Vector2, stopped: bool) -> void:
	var frame := _wall_basis(_normal)
	var busy := false
	for limb in _limbs:
		if limb.swing == 1.0:
			_check_limb(limb)
			continue
		# 이 틱에 다 옮겨 짚을 손발은 가던 자리에 짚게 둔다
		if stopped and limb.swing + delta / limb.time <= TOUCHDOWN and _set_down(limb, frame):
			continue
		# 가는 쪽이 바뀌었으면 지금 손발이 있는 데서 새 자리로 돌린다. 거의 다 왔으면 짚고 나서 옮긴다
		if stick != Vector2.ZERO and limb.swing < 0.6 and stick.distance_to(limb.heading) > 0.5:
			_send_limb(limb, frame, drift, stick)
		_carry_limb(limb, delta)
		busy = busy or limb.swing < 1.0
	if busy:
		return
	var axes := _surface_axes()
	var course := (axes.x * stick.x + axes.y * stick.y).slide(frame.z).normalized()
	var strain: Array[float] = [0.0, 0.0]
	for limb in _limbs:
		strain[limb.team] = maxf(strain[limb.team], _strain(limb, frame, course))
	# 다 펴진 손발이 몸을 붙들어 멈춘 것은 멈춘 것이 아니다. 그 조를 옮겨야 다시 간다
	var moving := stick != Vector2.ZERO and not stopped and (drift.length() > 0.1 or maxf(strain[0], strain[1]) >= TAUT)
	var limit := STRAIN
	if not moving:
		limit = LOOSE * 0.5  # 멈추면 놓친 손발만 다시 짚는다
	elif absf(strain[0] - strain[1]) < 0.05:
		limit = 0.1  # 나란히 짚고 있었다. 한 조가 먼저 나가야 걸음이 엇갈린다
	var team := 1 - _last_team
	if strain[team] <= limit or strain[_last_team] > strain[team] + STRAIN * 0.5:
		team = _last_team
	for _try in 2:  # 고른 조가 더 나은 자리를 못 찾으면 다른 조를 본다
		var sent := false
		for limb in _limbs:
			if limb.team != team or strain[team] <= limit:
				continue
			# 짚고 있는 손발은 다른 조가 둘 다 버틸 때만 뗀다
			if not limb.held or (moving and strain[1 - team] < LOOSE):
				sent = _send_limb(limb, frame, drift, stick) or sent
		if sent:
			_last_team = team
			return
		team = 1 - team


## 짚은 곳에서 어깨나 엉덩관절까지
func _arm(limb: Limb, frame: Basis) -> Vector3:
	return _chest() + frame * limb.at(limb.joint) - limb.pos


## 손발이 course로 가는 몸에 얼마나 뒤처졌는지. 앞서 짚은 만큼은 곧 몸이 따라가므로 빼고 센다.
func _strain(limb: Limb, frame: Basis, course: Vector3) -> float:
	if not limb.held:
		return LOOSE
	var gap := (limb.pos - _chest() - frame * limb.at(limb.spots[0])).slide(frame.z)
	gap -= course * clampf(gap.dot(course), 0.0, 0.4)
	if limb.joint.y > 0.0 and limb.normal.y > 0.7:
		gap -= frame.y * minf(gap.dot(frame.y), 0.0)  # 턱 위를 누르는 손은 몸이 올라가도 그대로 둔다
	var arm := _arm(limb, frame)
	return gap.length() + (TAUT if arm.length() > limb.reach and arm.dot(course) > 0.0 else 0.0)


## 손발이 닿을 때의 몸 자리를 미리 보고 그보다 조금 앞을 짚는다. 앞을 짚을 수 없으면 지금 자리에서 찾는다.
## 새로 짚을 곳을 찾은 뒤에만 뗀다. 옮기기 시작했으면 true다.
func _send_limb(limb: Limb, frame: Basis, drift: Vector3, stick: Vector2) -> bool:
	var speed := drift.length()
	var time := clampf(STRIDE / maxf(speed, 0.1), 0.12, 0.2)
	var hold: Dictionary = {}
	if speed > 0.1:
		hold = _find_hold(limb, global_position + drift * time, frame, drift / speed * LEAD)
		# 앞선 자리는 바위 속일 수 있다. 지금 가슴에서 보이는 곳만 쓴다
		if not hold.is_empty() and not _ray(_chest(), hold["position"] + hold["way"] * 0.05).is_empty():
			hold = {}
	if hold.is_empty():
		hold = _find_hold(limb, global_position, frame, Vector3.ZERO)
	if hold.is_empty():
		return false
	if limb.held and _arm(limb, frame).length() <= limb.reach and limb.pos.distance_to(hold["position"]) < 0.08:
		return false  # 옮겨도 같은 자리다
	limb.launch(hold, time)
	limb.heading = stick
	return true


## 떠 있는 손발을 지금 자리에서 짚을 자리까지 면을 스치며 옮긴다. 몸 옆으로 드나드는 손만 허공을 지난다.
func _carry_limb(limb: Limb, delta: float) -> void:
	limb.swing += delta / limb.time
	var hold := limb.hold
	if limb.swing > TOUCHDOWN:
		if hold.is_empty():
			limb.drop()
			limb.pos = _beside(limb)
		else:
			limb.plant(hold)
		return
	var share := smoothstep(0.0, 1.0, limb.swing)
	if limb.airy:
		var side := _beside(limb)
		limb.pos = limb.from.lerp(side, share) if hold.is_empty() else side.lerp(hold["position"], share)
		return
	var on_way := limb.from.lerp(hold["position"], share)
	var way := limb.way.slerp(hold["way"], share).normalized()
	var hover := on_way + way * 0.3
	var hit := _ray(_chest(), hover)  # 사이에 바위가 있으면 그 바위를 스친다
	if hit.is_empty():
		hit = _ray(hover, hover - way * 0.8)
	if hit.is_empty():
		return  # 지난 틱에 스치던 자리에 머문다
	limb.normal = hit["normal"]
	limb.pos = hit["position"] + limb.normal * SKIM * sin(PI * limb.swing)


## 떠 있는 손발을 바로 밑의 면에 내려놓는다. 뜬 높이만큼만 내려간다. 밑이 젖었거나 너무 멀면 false이고, 그 손발은
## 가던 자리까지 마저 간다.
func _set_down(limb: Limb, frame: Basis) -> bool:
	var hit := _ray(limb.pos + limb.normal * 0.15, limb.pos - limb.normal * 0.05)
	if limb.airy or not _is_hold(hit) or limb.pos.distance_to(hit["position"]) > 0.05:
		return false
	var joint := _chest() + frame * limb.at(limb.joint)
	if joint.distance_to(hit["position"]) > limb.reach + SLACK * 0.9:  # 버티는 한도에 딱 맞추면 다음 틱에 놓친다
		return false
	hit["way"] = limb.normal
	limb.plant(hit)
	return true


## 벽에서 뗀 손이 쉬는 자리. 몸이 도는 대로 따라 돈다.
func _beside(limb: Limb) -> Vector3:
	return _chest() + Basis(Vector3.UP, rotation.y) * limb.at(REST)


## 짚은 곳에 아직 면이 있고 팔다리가 닿는지. 턱 위는 잡히는 벽이 아니라 지면일 수 있고, 거기 디딘 발도 몸을 버틴다.
func _check_limb(limb: Limb) -> void:
	if limb.hold.is_empty():
		limb.pos = _beside(limb)
		return
	var hit := _ray(limb.pos + limb.way * 0.15, limb.pos - limb.way * 0.05)
	if _state == State.MANTLE:
		limb.held = (_is_hold(hit) or _is_floor(hit)) and _span(global_position, limb.hold) <= SPAN + SLACK
	else:
		limb.held = _is_hold(hit) and _arm(limb, _wall_basis(_normal)).length() <= limb.reach + SLACK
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
# prop에 보내는 순서는 src/props/prop.gd 머리말을 따른다. interact에서는 발밑의 돌만 그보다 앞선다.

const UNDERFOOT := 0.5  # 발밑으로 치는 거리. 이 안의 prop은 방향을 따지지 않는다


func _carrying() -> bool:
	return _journey.carried() != ""


## 돌은 움직임을 막지 않고 지니는 자리만 바뀐다. 손을 놓치거나 턱에 올라서면 다시 손으로 온다. 놓는 것은 attack과 interact뿐이다.
func _stow_stone(delta: float) -> void:
	_stow = move_toward(_stow, 1.0 if _on_wall() else 0.0, delta / STOW_TIME)
	var lean := _wall_basis(_normal) if _state == State.CLIMB else Basis(Vector3.UP, rotation.y)
	_belt = _belt.slerp(lean, 1.0 - exp(-14.0 * delta)).orthonormalized()


## 지금 interact를 받을 prop. 화면 안내와 _interact()가 이 답 하나를 쓴다.
## 자리를 옮기는 prop은 돌뿐이라 기도 자리 위에도 놓인다. 기도 자리는 늘 쓸 수 있으므로 가까운 순서만 따르면
## 그 위에 선 채로는 돌을 들 수 없다. 돌은 들고 나면 비켜나므로 다음 입력은 기도 자리가 받는다.
func _find_focus() -> Node3D:
	if _state == State.GROUND and not _journey.traveling:
		for prop in _props_ahead(UNDERFOOT):
			if prop.get_meta("kind") == "stone" and prop.prompt() != "":
				return prop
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
		if to.length() <= reach and (flat.length() < UNDERFOOT or flat.normalized().dot(ahead) > FRONT):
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
