extends Camera3D
## 플레이어를 따르는 카메라. player가 물리 틱마다 look()과 follow()를 차례로 부른다.
##
## 보는 방향은 yaw와 pitch뿐이고 이동 입력도 이 yaw를 기준으로 삼는다.
## 거리는 구를 쓸어 정한다. 구는 플레이어의 캡슐 안에서 출발하므로 고르지 않은 암벽 곁에서도
## 바위 속에서 시작하지 않는다. 움직이거나 시점을 돌리는 동안에는 곧 놓일 자리에서도 미리 재서 막히기 전에
## 나눠 다가간다. 그래도 이번 틱에 몸에서 잰 거리를 넘지는 않는다.
## 벽에서 위를 보게 하는 것은 사용자의 입력뿐이다. 올려다볼수록 카메라가 몸 아래로 물러나, 몸은 화면 아래쪽
## HUD 위에 남고 그 위로 벽이 천정까지 들어온다. 직접 고른 시야는 다시 움직여도 잠시 지킨 뒤 천천히 몸 높이로 돌린다.
##
## 거리와 각도는 모두 [가설]이다. 화각 65°, 땅 5.5 m, 벽 3.2 m는 docs/contracts.md 7절의 값이다.
## 올려다볼 때와 미리 다가갈 때의 값은 docs/peek-check.md에서, HUD 한도와 시야를 지키는 시간은 docs/climb-camera.md에서 정했다.

const LAYER_WORLD := 1 << 0
const FOV := 65.0  # 뒤가 트였으면 올려다봐도 그대로다. 넓히면 먼 바위가 그만큼 작아진다
const PITCH_UP := deg_to_rad(90.0 - FOV * 0.5)  # 화면 위 끝이 천정에 닿는 57.5°. 더 들면 벽이 아니라 머리 뒤의 하늘이 들어온다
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
const PEEK := deg_to_rad(17.5)  # 끝까지 올려다볼 때 몸을 화면 가운데에서 아래로 내리는 각도. 팔이 40°보다 서면 딛고 선 턱의 끝에 막힌다
const PEEK_FROM := deg_to_rad(10.0)
const PEEK_ARM := 8.5  # 끝까지 올려다볼 때의 거리. 쉬는 턱과 벽이 같아 옮겨 붙어도 구도가 이어진다. 8.3 m보다 짧으면 발이 HUD에 가린다
# 평지처럼 뒤가 막히면 카메라가 몸에 붙는다. 그때는 화각을 넓히고 팔을 더 세워야 몸과 벽이 함께 담긴다
const CRAMPED := 0.7  # 바라는 거리에서 이만큼 막히면 아래 두 값을 다 쓴다
const CRAMPED_FOV := 72.0
const CRAMPED_PEEK := deg_to_rad(14.0)  # 이보다 크면 평지에서 골반이 HUD에 걸려 시선이 PITCH_UP까지 오르지 못한다
const HIPS := 0.32  # 가슴에서 골반까지
const SAFE := 0.78  # 화면 가운데에서 HUD의 기력 막대까지. 화면 높이의 절반을 1로 센다
const HIDDEN := 0.75  # 카메라가 가슴에 이보다 다가오면 pose.gd가 몸을 숨긴다

const PROBE := 0.2  # 카메라 구의 반지름. 캡슐의 0.35 m보다 작아야 한다
const BLEND_TIME := 0.4
const ARM_RATE := 5.0  # 카메라가 물러나고 다가오는 빠르기. 양쪽이 같다
const MAX_LAG := 1.2
const RETURN_AFTER := 1.5  # 직접 본 뒤 벽에서 이만큼 움직여야 되돌리기 시작한다. 멈춰서 살피는 동안은 세지 않는다
const RETURN_EASE := 1.0  # 되돌리는 빠르기가 다 오르는 시간
const RETURN_RATE := 1.8
const LID_RATE := 6.0
const SWING_SPEED := 5.0  # 절벽 위에서 내려설 때 몸 뒤로 도는 속도, rad/s

# 움직이거나 시점을 돌리는 동안에는 곧 놓일 자리의 거리를 미리 재고, 막힐 때까지 남은 시간에 나눠 다가간다
const FORESIGHT := 0.5  # 내다보는 시간, s. 짧으면 급히 당기고 길면 방향을 바꿀 때 헛당긴다
const LOOKS := 5  # 그 사이에 재는 횟수. 달려도 0.6 m마다라 구의 지름을 더하면 굵기 0.2 m인 줄기도 빠지지 않는다
const BEAT := FORESIGHT / LOOKS
const SETTLE := FORESIGHT - BEAT * 0.5  # 다가가는 시간. 두 번 재는 사이에 먼저 막힐 수 있어 반 박자 일찍 닿는다
const TRUST := 7.0  # 내다볼 때 믿는 가장 빠른 걸음, m/s. 회피는 더 빨라도 4 m에서 끝난다
const TRUST_TURN := 1.0  # 내다볼 때 믿는 가장 빠른 회전, rad/s. 땅에서 이만큼 돌면 팔 끝이 달리기와 비슷한 5.5 m/s로 지난다
const CHEST := 1.25  # 발바닥에서 가슴까지. player.gd와 같다
const FLOOR_LIMIT := deg_to_rad(40.0)  # 걸을 수 있는 가장 가파른 면. player.gd와 같다
const SLIDE_GAIN := 80.0  # 트인 뒤 물러나는 속도가 느는 빠르기, m/s². 벽에서 스틱으로 올려다볼 때는 약 60이라 걸리지 않는다

var yaw := 0.0  # 0은 북쪽(-z), 양수는 서쪽
var pitch := GROUND_PITCH  # 양수는 위
var swinging := false  # 몸 뒤로 도는 중

var _spin := Vector2.ZERO
var _mouse := Vector2.ZERO
var _since_look := RETURN_AFTER + RETURN_EASE  # 마지막으로 직접 본 뒤 벽에서 움직인 시간. 본 적이 없으면 지킬 시야도 없다
var _on_wall := false
var _behind := 0.0  # 벽을 마주 보는 yaw
var _cling := 0.0  # 0은 땅, 1은 벽의 거리와 회전축
var _outward := Vector3.BACK
var _pivot := Vector3.ZERO
var _reach := GROUND_ARM
var _cramped := 0.0  # 뒤가 막힌 정도. 0은 트인 자리, 1은 올려다보는 평지
var _lid := PITCH_UP  # 골반이 HUD 위에 남는 가장 높은 시선
var _here := Vector3.ZERO  # 지난 틱의 inside
var _aim := 0.0  # 지난 틱의 yaw
var _turn := 0.0  # 사용자가 시점을 돌리는 속도, rad/s
var _slide := 0.0  # 카메라가 물러나는 속도, m/s. 다가올 때는 음수다
var _beat := 0.0  # 내다보는 순간은 BEAT마다 하나씩 시간에 고정한다. 마지막 하나가 지난 뒤로 흐른 시간
var _ball := PhysicsShapeQueryParameters3D.new()
var _line := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	top_level = true
	fov = FOV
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
	_cramped = 0.0
	_lid = PITCH_UP
	_turn = 0.0
	_slide = 0.0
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
		return
	_since_look = 0.0
	swinging = false
	yaw = wrapf(yaw - turn.x, -PI, PI)
	pitch = clampf(pitch - turn.y, PITCH_DOWN, PITCH_UP)


## 몸을 따라간다. inside는 캡슐 안의 점이고 wall은 붙어 있는 벽의 법선이다. 땅에서는 ZERO를 받는다.
func follow(delta: float, inside: Vector3, wall: Vector3, moving: bool) -> void:
	_mouse = Vector2.ZERO  # 입력이 막힌 동안 모인 움직임이 나중에 한꺼번에 돌지 않게 한다
	var turned := angle_difference(_aim, yaw)  # 지난 틱 뒤로 사용자가 돌린 각도. 벽을 따라 도는 것은 들지 않는다
	var now_on_wall := wall != Vector3.ZERO
	if now_on_wall:
		_turn_with_wall(delta, wall, moving)
	_aim = yaw
	_on_wall = now_on_wall
	_cling = move_toward(_cling, 1.0 if now_on_wall else 0.0, delta / BLEND_TIME)
	var blend := smoothstep(0.0, 1.0, _cling)

	var goal := inside + Vector3.UP * lerpf(GROUND_LIFT, WALL_LIFT, blend) + _outward * WALL_GAP * blend
	var lag := _pivot - goal
	lag *= Vector3(exp(-30.0 * delta), exp(-14.0 * delta), exp(-30.0 * delta))
	var before := _pivot
	_pivot = goal + lag.limit_length(MAX_LAG)
	var drift := Vector3.ZERO
	if delta > 0.0:
		# 착지한 뒤나 벽에 붙는 동안 회전축만 뒤따라가는 움직임과 낮은 턱에서 몸만 덜컥하는 움직임은 곧 끝난다.
		# 둘이 함께 간 만큼만 앞으로도 이어진다고 본다
		var went := inside - _here
		drift = ((_pivot - before).clamp(went.min(Vector3.ZERO), went.max(Vector3.ZERO)) / delta).limit_length(TRUST)
		_turn = lerpf(_turn, clampf(turned / delta, -TRUST_TURN, TRUST_TURN), 1.0 - exp(-12.0 * delta))  # 마우스는 틱마다 고르지 않다
	_here = inside

	var peek := smoothstep(PEEK_FROM, PITCH_UP, pitch)
	var tuck := peek * lerpf(PEEK, CRAMPED_PEEK, _cramped)
	var back := Basis.from_euler(Vector3(pitch - tuck, yaw, 0.0)) * Vector3.BACK
	var length := lerpf(lerpf(GROUND_ARM, WALL_ARM - WALL_GAP, blend), PEEK_ARM, peek)
	var base := _clear(inside, _pivot)
	var arm := back * maxf(length, _reach)
	var room := base.distance_to(_clear(base, base + arm))
	var ahead := _foresee(delta, inside, base, arm, drift)
	var weight := 1.0 - exp(-ARM_RATE * delta)
	# 시선을 따라 늘고 줄 때는 양쪽이 같은 빠르기라, 올려다볼 때와 내릴 때 화면이 똑같이 움직인다.
	# 막혔다 트이면 속도를 올리며 물러나고, 곧 다시 막힐 자리면 그만큼만 물러난다
	var rest := minf(room, length)
	if rest > _reach:
		rest = clampf(ahead.y, _reach, rest)
	if delta > 0.0:
		_slide = minf((rest - _reach) * weight / delta, maxf(_slide, 0.0) + SLIDE_GAIN * delta)
	# 막힐 자리에는 ahead.x를 따라 미리 다가간다. 미리 보지 못한 것이 들어오면 바로 room까지 당겨 바위를 지나지 않는다
	_reach = minf(_reach + _slide * delta, minf(room, ahead.x))
	var blocked := smoothstep(0.0, CRAMPED, 1.0 - room / length)
	var closing := smoothstep(0.0, CRAMPED, 1.0 - minf(room, ahead.y) / length)  # 화각도 막히기 전부터 옮긴다
	_cramped = maxf(blocked, lerpf(_cramped, closing, weight))
	fov = lerpf(FOV, CRAMPED_FOV, _cramped * peek)
	var eye := base + back * _reach
	global_transform = Transform3D(Basis.from_euler(Vector3(_sight(delta, eye, inside), yaw, 0.0)), eye)


## 지금처럼 움직이고 돌면 곧 놓일 팔을 미리 잰다. x는 이번 틱에 허용하는 거리, y는 그동안 가장 짧을 거리다.
func _foresee(delta: float, inside: Vector3, base: Vector3, arm: Vector3, drift: Vector3) -> Vector2:
	var ahead := Vector2(INF, INF)
	var run := drift * FORESIGHT
	var sweep := run.length()
	if delta <= 0.0 or sweep + absf(_turn) * FORESIGHT * arm.length() < 0.05:
		return ahead  # 거의 멈췄다. 지금 잰 팔로 충분하다
	var until := FORESIGHT
	var hips := inside + Vector3.DOWN * HIPS
	if sweep > 0.001:  # 골반이 벽이나 땅에 닿는 데까지만 내다본다. 그 너머에서 재면 바위 속의 거리로 헛당긴다
		until *= hips.distance_to(_clear(hips, hips + run)) / sweep
	# 땅에서 회전축까지의 높이. 내리막에서 뒤따라오느라 더 뜬 몫은 곧 사라지므로 뺀다
	var stand := CHEST + minf(base.y - inside.y, GROUND_LIFT)
	_beat = fposmod(_beat + delta, BEAT)
	for i in LOOKS:
		var left := BEAT * (i + 1) - _beat
		if left > until:
			break
		var from := base + drift * left
		if not _on_wall:  # 내리막이 완만해지거나 오르막이 나오면 몸은 땅을 뚫지 않고 그 위로 간다
			from.y = maxf(from.y, _ground_below(hips + drift * left) + stand)
		var room := from.distance_to(_clear(from, from + arm.rotated(Vector3.UP, _turn * left)))
		ahead.y = minf(ahead.y, room)
		if room < _reach:
			# 남은 거리를 남은 시간의 smoothstep에 맞춰 줄인다. 천천히 떠나 제때 멈추고, 늦게 본 것은 남은 만큼 서두른다
			var due := maxf(left - BEAT * 0.5, 0.0)
			var keep := smoothstep(0.0, SETTLE, due) / smoothstep(0.0, SETTLE, due + delta)
			ahead.x = minf(ahead.x, lerpf(room, _reach, keep))
	return ahead


## 골반에서 발이 놓일 높이까지 내려다봐 닿은 땅의 높이. 땅이 더 낮거나 걸을 수 없게 가파르면 -INF다.
func _ground_below(hips: Vector3) -> float:
	_line.from = hips
	_line.to = hips + Vector3.DOWN * (CHEST - HIPS)
	var hit := get_world_3d().direct_space_state.intersect_ray(_line)
	if hit.is_empty() or Vector3.UP.angle_to(hit["normal"]) > FLOOR_LIMIT:
		return -INF
	var ground: Vector3 = hit["position"]
	return ground.y


## 화면에 쓰는 시선의 높이. pitch 그대로이되 골반이 HUD 밑으로 내려가기 전에 멈춘다. 뒤가 높은 비탈처럼
## 카메라가 몸 아래로 물러날 자리가 없는 곳에서만 걸린다. 몸이 숨을 만큼 다가갔으면 담을 몸이 없으므로 풀어 준다.
func _sight(delta: float, eye: Vector3, inside: Vector3) -> float:
	var hips := inside + Vector3.DOWN * HIPS - eye
	var ahead := -hips.dot(Basis(Vector3.UP, yaw).z)
	var limit := atan2(hips.y, ahead) + atan(SAFE * tan(deg_to_rad(fov) * 0.5))
	limit = lerpf(PITCH_UP, limit, smoothstep(HIDDEN, HIDDEN + 0.5, eye.distance_to(inside)))
	# 한도가 오르면 바로 따라 입력을 늦추지 않고, 내려가면 천천히 따라 화면이 꺾이지 않는다
	_lid = maxf(limit, lerpf(_lid, limit, 1.0 - exp(-LID_RATE * delta)))
	return minf(pitch, _lid)


## 모퉁이를 돌면 벽을 보는 각도를 지킨 채 함께 돈다. 되돌리는 것은 몸이 움직일 때만이다.
## 멈춰서 살피는 동안에는 시야를 건드리지 않고, 다시 움직여도 고른 시야를 잠시 지킨 뒤 서서히 돌린다.
func _turn_with_wall(delta: float, wall: Vector3, moving: bool) -> void:
	var outward := Vector3(wall.x, 0.0, wall.z).normalized()
	var behind := atan2(outward.x, outward.z)
	if _on_wall:
		yaw = wrapf(yaw + angle_difference(_behind, behind), -PI, PI)
	_behind = behind
	_outward = outward
	if swinging:  # 좌우만 돈다. 내려다보며 가장자리를 넘었다면 그 높낮이는 사용자가 고른 것이다
		yaw = wrapf(rotate_toward(yaw, behind, SWING_SPEED * delta), -PI, PI)
		swinging = absf(angle_difference(yaw, behind)) > 0.02
	elif moving:
		_since_look += delta
		var share := smoothstep(RETURN_AFTER, RETURN_AFTER + RETURN_EASE, _since_look)
		var weight := 1.0 - exp(-RETURN_RATE * share * delta)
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
