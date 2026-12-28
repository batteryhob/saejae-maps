extends Node3D
## 플레이어의 Skin. 관절만 있는 무채색 대역이며 부모의 snapshot()과 carry_point()를 읽기만 한다.
##
## 벽에서는 contacts의 실제 접점에 손발을 놓고 팔꿈치와 무릎을 굽힌다. 멀리 짚은 손발에는 엉덩이를 옮겨 닿고, 턱을
## 누르며 올라설 때는 허리를 숙인다. 그렇게 옮긴 몸과 굽힌 마디가 바위에 묻히지 않도록 벽에 붙은 동안에는 바위의 충돌
## 면도 질의로 읽는다. 땅에서는 걸음과 바닥 기울기로 발을 놓는다.
## 충돌, 접점, 이동은 여기서 정하지 않는다. 지우거나 아트로 바꿔도 플레이 결과가 같다.
##
## player.gd는 표현을 모르므로 스스로 붙이지 않는다. blockout.dress()가 kind가 "player"인 조각에
## 충돌 면에서 뽑은 메시 대신 이 스크립트의 노드를 "Skin"이라는 이름으로 붙인다.
## art/<map>/player.tscn이 있으면 그 장면이 대신 붙는다. 그 장면도 부모의 snapshot()과 carry_point()만 읽으면 된다.

const CHEST := 1.25
const SHOULDER := Vector2(0.19, 0.17)  # 가슴에서 (옆, 위)
const HIP := Vector2(0.1, -0.32)
const TORSO := 0.49  # 엉덩관절에서 어깨까지. SHOULDER.y - HIP.y
const ARM := Vector2(0.32, 0.34)  # 윗마디와 아랫마디
const LEG := Vector2(0.46, 0.46)
const ANKLE := 0.07
const HAND_DEPTH := 0.04  # 접점에서 손목까지
const FOOT_DEPTH := 0.14  # 벽을 앞꿈치로 디딜 때 접점에서 발목까지. 윗면을 디디면 ANKLE이다
const HUG := 0.12  # 매달린 몸통을 캡슐의 축보다 벽 쪽으로 붙이는 거리. 몸통은 캡슐 안에 남아 바위에 묻히지 않는다
const LEAN := 0.35  # 멀리 짚은 손발을 따라 엉덩이가 옮겨 가는 한계
const BOW := 1.7  # 턱을 누르며 허리를 숙이는 한계(rad). 수평보다 조금 더 숙인다
const GAP := 0.005  # 엉덩이, 몸통, 머리와 바위 사이에 남기는 틈
const STRETCH := 1.2  # 몸이 바위에 막혀 모자란 팔다리를 늘이는 한계. 손발을 접점에서 떼는 대신 쓴다
const SWIVEL := 15.0  # 벽에서 팔꿈치와 무릎이 도는 빠르기(rad/s). 축에 수직으로 잰 pole의 길이를 곱해 쓴다
const GRASP := Vector3(0.0, -0.02, 0.0)  # 쥔 돌의 밑에서 왼손의 손목까지
# 바위에 막힌 팔꿈치와 무릎이 지금 자리에서 빈자리를 찾는 차례(rad). 양쪽을 번갈아 넓힌다
const SEARCH: Array[float] = [0.0, 0.15, -0.15, 0.3, -0.3, 0.5, -0.5, 0.8, -0.8, 1.2, -1.2]
const TOO_CLOSE := 0.75  # 카메라가 이보다 가까우면 화면을 가리지 않게 숨는다
const LAYER_WORLD := 1 << 0

var _player: Node3D
var _state := ""
var _time := 0.0  # 지금 state가 된 뒤로 흐른 시간
var _phase := 0.0  # 걸음의 위상. 1이 한 주기다
var _frame := Basis.IDENTITY
var _height := CHEST
var _hug := 0.0
var _bow := 0.0  # 지금 허리를 숙인 각도
var _holding := 0.0  # 돌을 든 뒤로 흐른 시간. 빈손이면 0이다

# 순서는 contacts와 같다. hand_l, hand_r, foot_l, foot_r
var _free: Array[Vector3] = [Vector3(-0.25, 0.85, 0.0), Vector3(0.25, 0.85, 0.0), Vector3(-0.1, ANKLE, 0.0), Vector3(0.1, ANKLE, 0.0)]
var _grip: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _palm: Array[Vector3] = [Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK]  # 손바닥과 발바닥이 닿은 면의 법선
var _weld: Array[float] = [0.0, 0.0, 0.0, 0.0]  # 0은 땅의 자세, 1은 접점
var _fold: Array[Vector3] = [Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK]  # 팔꿈치와 무릎이 축에서 튀어나온 쪽

var _uppers: Array[MeshInstance3D] = []
var _lowers: Array[MeshInstance3D] = []
var _tips: Array[MeshInstance3D] = []
var _torso: MeshInstance3D
var _hips: MeshInstance3D
var _head: MeshInstance3D
var _nose: MeshInstance3D
var _blade: MeshInstance3D
var _solids: Array[PhysicsShapeQueryParameters3D] = []  # 엉덩이, 몸통, 머리. 그린 상자보다 사방으로 GAP만큼 크다
var _line := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	_player = get_parent() as Node3D
	top_level = true
	global_transform = Transform3D.IDENTITY
	_torso = _part(_box(Vector3(0.34, 0.42, 0.2)), 0.55)
	_hips = _part(_box(Vector3(0.28, 0.18, 0.2)), 0.5)
	_head = _part(_box(Vector3(0.2, 0.24, 0.22)), 0.65)
	_nose = _part(_box(Vector3(0.06, 0.06, 0.06)), 0.85)
	_blade = _part(_box(Vector3(0.03, 0.03, 0.85)), 0.9)
	for i in 4:
		var hand := i < 2
		var shade := 0.4 if i % 2 == 0 else 0.72  # 왼쪽은 어둡고 오른쪽은 밝다. 어느 손발이 움직이는지 읽힌다
		var bones := ARM if hand else LEG
		_uppers.append(_part(_rod(bones.x, 0.05 if hand else 0.075), shade))
		_lowers.append(_part(_rod(bones.y, 0.042 if hand else 0.058), shade))
		_tips.append(_part(_box(Vector3(0.09, 0.1, 0.06) if hand else Vector3(0.1, 0.07, 0.2)), shade))
	for part: MeshInstance3D in [_hips, _torso, _head]:
		var box := BoxShape3D.new()
		box.size = (part.mesh as BoxMesh).size + Vector3.ONE * GAP * 2.0
		box.margin = 0.001  # 기본값은 상자의 모서리를 둥글려 몸의 모서리가 빠진다
		var solid := PhysicsShapeQueryParameters3D.new()
		solid.shape = box
		solid.collision_mask = LAYER_WORLD
		_solids.append(solid)
	_line.collision_mask = LAYER_WORLD
	_line.hit_back_faces = false


func _process(delta: float) -> void:
	var now: Dictionary = _player.snapshot()
	var state: String = now["state"]
	if state != _state:
		_state = state
		_time = 0.0
	_time += delta
	var pos: Vector3 = now["pos"]
	var pace: Vector3 = now["vel"]
	var normal: Vector3 = now["normal"]
	var on_wall: bool = now["wall"] != ""
	var armed: bool = now["armed"]
	var yaw: float = now["yaw"]
	var speed := Vector2(pace.x, pace.z).length()
	var stance := Basis(Vector3.UP, deg_to_rad(yaw))
	var blend := 1.0 - exp(-14.0 * delta)

	# 매달린 몸은 벽과 나란하다. 턱을 넘는 동안에는 땅에서처럼 곧게 서고 허리만 숙인다
	var goal := stance * Basis(Vector3.RIGHT, -0.5 if state == "dodge" else -0.03 * minf(speed, 6.0))
	if state == "climb":
		var up := Vector3.UP.slide(normal).normalized()
		goal = Basis(up.cross(normal), up, normal)
	_frame = _frame.slerp(goal, blend).orthonormalized()
	_height = lerpf(_height, CHEST - (0.0 if on_wall else _crouch(speed)), blend)
	_hug = lerpf(_hug, HUG if state == "climb" else 0.0, blend)
	var home := pos + Vector3.UP * _height + _frame.y * HIP.y - _frame.z * _hug

	_phase = fposmod(_phase + delta * speed / maxf(_half_stride(speed) * 4.0, 0.2), 1.0)
	var pose := _free_pose(speed, armed)
	_holding = _holding + delta if now["carrying"] else 0.0
	if _holding > 0.0:  # 왼손이 돌을 받친다. 벽을 떠나면 허리로 가서 돌과 함께 돌아온다. 오른손은 그대로 흔든다
		var stone: Transform3D = _player.carry_point()
		pose[0] = stance.inverse() * (stone.origin - pos) + GRASP

	var contacts: Array = now["contacts"]
	var tips: Array[Vector3] = []
	for i in 4:
		# 걸음은 발이 미끄러지지 않게 바로 따르고, state가 막 바뀌었을 때만 부드럽게 잇는다
		var rate := 16.0 if i < 2 else lerpf(14.0, 240.0, clampf(_time / 0.25, 0.0, 1.0))
		if i == 0:  # 돌을 쥔 손도 막 들었을 때만 부드럽게 잇고 그 뒤로는 돌에서 떨어지지 않는다
			rate = lerpf(16.0, 240.0, clampf(_holding / 0.25, 0.0, 1.0))
		_free[i] = _free[i].lerp(pose[i], 1.0 - exp(-rate * delta))
		if on_wall:
			var contact: Dictionary = contacts[i]
			var at: Vector3 = contact["pos"]
			var outward: Vector3 = contact["normal"]
			# 접점은 그대로 쓰고 법선만 고르게 편다. 면이 바뀔 때 손목과 발목이 튀지 않는다. 막 닿은 손발은 바로 맞춘다
			_palm[i] = _turn_toward(_palm[i], outward, 1.0 if _weld[i] == 0.0 else 1.0 - exp(-25.0 * delta))
			_grip[i] = at + _palm[i] * (HAND_DEPTH if i < 2 else lerpf(FOOT_DEPTH, ANKLE, _level(i)))
		_weld[i] = move_toward(_weld[i], 1.0 if on_wall else 0.0, delta / 0.12)
		var offset := stance * _free[i]
		if i > 1 and not on_wall and normal.y > 0.5:
			offset.y -= (normal.x * offset.x + normal.z * offset.z) / normal.y
		tips.append((pos + offset).lerp(_grip[i], smoothstep(0.0, 1.0, _weld[i])))

	# 허리를 숙이고, 그래도 모자란 쪽으로 엉덩이를 조금씩 옮기며 손발 넷이 모두 닿는 자리를 찾는다.
	# 손이 엉덩이 옆을 지날 때 각도가 튀므로 숙이고 펴는 빠르기를 제한한다.
	# 한 번에 모자란 거리의 0.4를 옮기므로 여덟 번이면 2% 안으로 좁혀진다
	var hips := home
	var spine := _frame
	var least := _bow - 7.0 * delta
	var most := _bow + 10.0 * delta
	for _pass in 8:
		_bow = clampf(_stoop(hips, tips), least, most)
		spine = Basis(_frame.x, -_bow) * _frame
		var pull := _pull(hips, spine, tips)
		if pull.is_zero_approx():
			break
		hips = home + (hips + pull * 0.4 - home).limit_length(LEAN)

	# 그 자리가 바위 속이면 허리는 그대로 두고 몸을 바위 앞으로 꺼낸다. 꺼낼 때마다 그 거리 안에서만 손발 쪽으로 다시
	# 당기므로 면을 따라 미끄러지고, 막 닿기 시작할 때도 튀지 않는다. 뒤의 네 번은 꺼내기만 해서 바위 밖에서 끝난다
	var pitch: float = now["cam_pitch"]
	var nod := deg_to_rad(clampf(pitch, -40.0, 75.0)) * (0.7 if on_wall else 0.3)
	for n in (12 if _weld[0] > 0.0 else 0):
		var push := _push_out(_trunk(hips, spine, nod), pos)
		if push.is_zero_approx():
			break
		hips += push
		if n < 8:
			hips += (_pull(hips, spine, tips) * 0.4).limit_length(push.length())

	for i in 4:
		_draw_limb(i, _joint(i, hips, spine), tips[i], stance, delta)
	var trunk := _trunk(hips, spine, nod)
	_hips.global_transform = trunk[0]
	_torso.global_transform = trunk[1]
	_head.global_transform = trunk[2]
	_nose.global_transform = trunk[2].translated_local(Vector3.FORWARD * 0.13)
	var aim := -stance.z
	if state == "swing":  # 휘두르는 동안 막대가 손이 도는 쪽을 가리켜야 닿는 범위가 읽힌다
		aim = (stance * Vector3(_free[1].x, 0.0, _free[1].z)).normalized()
	_blade.visible = armed
	_blade.global_transform = Transform3D(Basis.looking_at(aim), tips[1] + aim * 0.45)
	var eye := get_viewport().get_camera_3d()
	visible = eye == null or eye.global_position.distance_to(hips - spine.y * HIP.y) > TOO_CLOSE


# 자세 ---------------------------------------------------------------------

func _crouch(speed: float) -> float:
	match _state:
		"dodge":
			return 0.4
		"air":
			return 0.0
		"kick", "swing":
			return 0.08
	return 0.03 + 0.01 * minf(speed, 6.0)


## 땅과 공중에서의 손발 자리. 발바닥 원점에서 몸 방향으로 잰 (오른쪽, 위, 뒤)이다.
func _free_pose(speed: float, armed: bool) -> Array[Vector3]:
	var left := _step(_phase, speed)
	var right := _step(_phase + 0.5, speed)
	var feet: Array[Vector3] = [Vector3(-0.1, ANKLE + left.y, -left.x), Vector3(0.1, ANKLE + right.y, -right.x)]
	var hands: Array[Vector3] = [Vector3(-0.26, 0.86, -right.x * 0.7), Vector3(0.26, 0.86, -left.x * 0.7)]
	if armed:
		hands[1] = Vector3(0.28, 0.98, -0.32)
	match _state:
		"air":
			hands = [Vector3(-0.42, 1.15, -0.15), Vector3(0.42, 1.15, -0.15)]
			feet = [Vector3(-0.12, 0.3, -0.2), Vector3(0.12, 0.16, 0.16)]
		"dodge":
			hands = [Vector3(-0.35, 0.65, -0.3), Vector3(0.35, 0.65, -0.3)]
			feet = [Vector3(-0.2, ANKLE, -0.25), Vector3(0.2, ANKLE, 0.3)]
		"kick":
			var out := sin(PI * clampf(_time / 0.3, 0.0, 1.0))
			hands = [Vector3(-0.35, 1.1, -0.1), Vector3(0.35, 1.0, 0.15)]
			feet = [Vector3(-0.1, ANKLE, 0.05), Vector3(0.1, ANKLE + 0.6 * out, -0.8 * out)]
		"swing":
			var turn := lerpf(1.3, -1.1, smoothstep(0.04, 0.2, _time))
			hands = [Vector3(-0.3, 1.0, -0.1), Vector3(sin(turn) * 0.55, 1.2, -cos(turn) * 0.55)]
			feet = [Vector3(-0.15, ANKLE, -0.2), Vector3(0.15, ANKLE, 0.2)]
	return [hands[0], hands[1], feet[0], feet[1]]


static func _half_stride(speed: float) -> float:
	return minf(speed * 0.085, 0.5)


## 한 발의 (앞, 위). 앞 절반은 들어 옮기고 뒤 절반은 땅을 디딘 채 뒤로 밀린다.
static func _step(phase: float, speed: float) -> Vector2:
	var half := _half_stride(speed)
	var t := fposmod(phase, 1.0)
	if t < 0.5:
		return Vector2(lerpf(-half, half, smoothstep(0.0, 0.5, t)), sin(TAU * t) * half * 0.45)
	return Vector2(lerpf(half, -half, t * 2.0 - 1.0), 0.0)


# 뼈대 ---------------------------------------------------------------------

## 두 손이 닿으려면 허리를 얼마나 숙여야 하는지. 벽에서는 거의 0이고, 턱을 누르며 올라설 때 깊이 숙인다.
## 벽에서 어깨보다 높이 짚은 손에는 숙이지 않는다. 숙이면 머리가 어깨보다 멀리 나가 캡슐 밖의 바위에 묻힌다.
func _stoop(hips: Vector3, tips: Array[Vector3]) -> float:
	var bow := 0.0
	for i in 2:
		var to := tips[i] - hips
		var aside := to.dot(_frame.x) - SHOULDER.x * _side(i)
		var profile := Vector2(to.dot(_frame.y), -to.dot(_frame.z))  # 몸 옆에서 본 (위, 앞)
		var far := profile.length()
		if far < 0.01:
			continue
		# 어깨는 엉덩관절에서 TORSO만큼 떨어진 원을 그린다. 손까지가 팔 길이가 되는 각도를 코사인 법칙으로 구한다
		var reach := _length(i) - 0.01
		var share := (far * far + TORSO * TORSO + aside * aside - reach * reach) / (2.0 * TORSO * far)
		var need := profile.angle() - acos(clampf(share, -1.0, 1.0))
		bow = maxf(bow, need * (1.0 - _weld[i] * smoothstep(TORSO * 0.5, TORSO, profile.x)))
	return minf(bow, BOW)


## 어깨나 엉덩관절. 허리는 엉덩관절에서 굽으므로 어깨만 spine을 따른다.
func _joint(i: int, hips: Vector3, spine: Basis) -> Vector3:
	if i < 2:
		return hips + spine * Vector3(SHOULDER.x * _side(i), TORSO, 0.0)
	return hips + _frame * Vector3(HIP.x * _side(i), 0.0, 0.0)


## 닿지 않는 손발이 몸을 끌어당기는 쪽. 길이는 모자란 거리를 더한 것이다.
func _pull(hips: Vector3, spine: Basis, tips: Array[Vector3]) -> Vector3:
	var pull := Vector3.ZERO
	for i in 4:
		var to := tips[i] - _joint(i, hips, spine)
		pull += to.normalized() * maxf(to.length() - _length(i), 0.0)
	return pull


## 엉덩이, 몸통, 머리 상자의 자리. 바위에 묻혔는지 잴 때와 그릴 때 같은 것을 쓴다.
func _trunk(hips: Vector3, spine: Basis, nod: float) -> Array[Transform3D]:
	var chest := hips - spine.y * HIP.y
	var look := _frame.slerp(spine, 0.5) * Basis(Vector3.RIGHT, nod)
	return [Transform3D(_frame, hips), Transform3D(spine, chest - spine.y * 0.02), Transform3D(look, chest + spine.y * 0.4)]


## 상자들을 바위에서 꺼내려면 몸을 얼마나 옮겨야 하는지. 상자마다 가장 깊이 든 면 하나만 보므로 되풀이해 부른다.
## 상자 질의는 상자의 중심이 이미 지나친 면을 세지 않는다. 그런 면은 캡슐의 축에서 엉덩이, 몸통, 머리로 이은 레이로 먼저
## 찾는다. 축은 늘 바위 밖에 있고 나머지 구간은 몸속이므로, 레이에 걸린 면은 몸이 정말로 지나친 면이다.
func _push_out(trunk: Array[Transform3D], pos: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var push := Vector3.ZERO
	_line.from = Vector3(pos.x, trunk[0].origin.y, pos.z)
	for i in 3:
		var at := trunk[i].translated(push)
		_line.to = at.origin
		var hit := space.intersect_ray(_line)
		if not hit.is_empty():
			var face: Vector3 = hit["normal"]
			var entry: Vector3 = hit["position"]
			at.origin += face * (face.dot(entry - at.origin) + GAP)
		_solids[i].transform = at
		hit = space.get_rest_info(_solids[i])
		if not hit.is_empty():
			var out: Vector3 = hit["normal"]
			var spot: Vector3 = hit["point"]
			# spot에서 바위 속으로 곧게 들어가 상자의 세 쌍 면을 벗어나는 거리. 가장 짧은 것이 상자가 묻힌 깊이다
			var way := out * at.basis
			var half := (_solids[i].shape as BoxShape3D).size * 0.5
			var exits := (half + spot * at * way.sign()) / way.abs()
			at.origin += out * maxf(exits[exits.min_axis_index()], 0.0)
		push = at.origin - trunk[i].origin
		_line.from = at.origin
	return push


## 단위 법선 from을 to 쪽으로 share만큼 짧은 호를 따라 돌린다. to가 ZERO이면 닿은 면을 모르는 것이므로 from을 지킨다.
## 곧게 선 면에 머물면 둘 사이가 1e-21 rad까지 좁혀진다. Vector3.slerp()는 그 외적을 길이로 나눠 축을 만들다가 단위
## 길이를 맞추지 못한다. 쿼터니언의 호에는 그 나눗셈이 없어 두 법선이 나란해도 된다.
static func _turn_toward(from: Vector3, to: Vector3, share: float) -> Vector3:
	if to.is_zero_approx():
		return from
	var arc := Quaternion(from, to.normalized()).normalized()
	return (Quaternion.IDENTITY.slerp(arc, share) * from).normalized()


## 짚은 면이 윗면에 가까운 정도. 0은 벽이고 1은 바닥이다.
func _level(i: int) -> float:
	return smoothstep(0.5, 0.9, _palm[i].y)


## 짚은 면에 맞춘 손발의 틀. 손바닥은 면을 덮고, 발은 벽을 앞꿈치로 디디다 윗면에서는 발바닥을 붙인다.
func _plane(i: int) -> Basis:
	var out := _palm[i]
	var right := _frame.x.slide(out)
	if right.length() < 0.2:
		right = _frame.y.cross(out)
	right = right.normalized()
	var flex := 0.0 if i < 2 else PI * 0.5 * _level(i)
	return Basis(right, flex) * Basis(right, out.cross(right), out)


static func _side(i: int) -> float:
	return -1.0 if i % 2 == 0 else 1.0


static func _length(i: int) -> float:
	var bones := ARM if i < 2 else LEG
	return bones.x + bones.y


## 어깨와 손목, 엉덩관절과 발목 사이에 마디 둘을 접어 넣는다.
func _draw_limb(i: int, root: Vector3, tip: Vector3, stance: Basis, delta: float) -> void:
	var hand := i < 2
	var bones := ARM if hand else LEG
	var side := _side(i)
	# 땅에서 팔꿈치는 뒤, 무릎은 앞을 본다. 벽에서는 앞이 막혀 있으므로 둘 다 옆과 바깥으로 굽힌다.
	# 턱 위를 짚으면 턱 모서리를 지나지 않게 둘 다 위로 넘긴다
	var on_ground := Vector3(side * 0.3, -0.2, 1.0) if hand else Vector3(side * 0.15, 0.1, -1.0)
	var on_wall := Vector3(side * 0.35, -1.1, 1.1) if hand else Vector3(side * 0.7, 0.25, 0.7)
	var on_top := Vector3(side * 0.5, 0.5, 0.8) if hand else Vector3(side * 0.15, 0.5, -1.0)
	var pole := (stance * on_ground).lerp(_frame * on_wall.lerp(on_top, _level(i)), _weld[i])
	var to := tip - root
	var grow := clampf(to.length() / (bones.x + bones.y - 0.002), 1.0, lerpf(1.0, STRETCH, _weld[i]))
	bones *= grow
	var span := clampf(to.length(), absf(bones.x - bones.y) + 0.05, bones.x + bones.y - 0.002)
	var along := to.normalized() if to.length() > 0.001 else Vector3.DOWN
	var near := (bones.x * bones.x - bones.y * bones.y + span * span) / (2.0 * span)
	var out := sqrt(maxf(bones.x * bones.x - near * near, 0.0))
	var hub := root + along * near  # 팔꿈치는 축에 수직인 원을 돈다. 그 중심이고 out이 반지름이다
	var wrist := root + along * span
	var want := pole.slide(along)
	_fold[i] = want.normalized() if _weld[i] == 0.0 else _swivel(i, root, wrist, hub, out, want, delta)
	var elbow := hub + _fold[i] * out
	_lay(_uppers[i], root, elbow, grow)
	_lay(_lowers[i], elbow, wrist, grow)
	var turn := _plane(i) if _weld[i] > 0.5 else stance
	_tips[i].global_transform = Transform3D(turn, wrist - turn.z * (0.02 if hand else 0.05) - turn.y * (0.0 if hand else 0.035))


## 벽에서 팔꿈치나 무릎이 축의 어느 쪽으로 튀어나올지. 지난 프레임의 쪽에서 굽히고 싶은 쪽 want로 돌리다 바위 앞에 세운다.
## 어깨가 짚은 손을 지나칠 때 pole은 축과 나란해지고, want는 짧아졌다가 한두 틱 만에 반대편으로 뒤집힌다. 그대로 따르면
## 팔꿈치가 그 사이의 바위를 지난다. 그래서 want가 짧을수록 천천히 따른다. 마디의 길이와 어깨, 손발은 바뀌지 않는다.
## 팔꿈치는 어깨보다 몸 안쪽으로 들이지 않는다. 머리는 어깨보다 안쪽에서 끄덕이기만 하므로 위팔에 닿지 않는다.
## 다만 그 자리가 바위에 막히면 바위를 먼저 피한다.
func _swivel(i: int, root: Vector3, wrist: Vector3, hub: Vector3, out: float, want: Vector3, delta: float) -> Vector3:
	var along := root.direction_to(wrist)
	var way := _fold[i].slide(along)
	if way.length() < 0.1:
		return want.normalized()
	way = way.normalized()
	var turn := way.signed_angle_to(want, along)
	# 몸 안쪽으로 뒤집힌 want를 따라가면 팔꿈치가 목을 지난다. want가 돌아올 때까지 제 쪽에 둔다
	if i < 2 and absf(turn) > PI * 0.5 and want.dot(_frame.x) * _side(i) < 0.0:
		turn = 0.0
	var most := SWIVEL * want.length() * delta
	turn = clampf(turn, -most, most)
	# 몸을 가로질러 짚은 손의 want는 머리 쪽을 본다. 팔꿈치가 어깨 바깥에 남는 각을 몸 바깥쪽 aside에서 재고 그 안에서만
	# 돌린다. 원이 통째로 안쪽이면 가장 바깥에 둔다. 이미 안쪽이면 튀지 않게 SWIVEL의 빠르기로 꺼낸다
	if i < 2:
		var aside := (_frame.x * _side(i)).slide(along)
		var seat := aside.signed_angle_to(way, along)
		var inward := (root - hub).dot(_frame.x) * _side(i)  # 원의 중심이 어깨에서 안쪽으로 든 거리
		var rim := out * aside.length()  # 원을 도는 팔꿈치가 옆으로 오가는 반폭
		if inward > -rim:
			var limit := maxf(acos(minf(inward / rim, 1.0)), absf(seat) - SWIVEL * delta)
			turn = clampf(seat + turn, -limit, limit) - seat
	var fits := func(angle: float) -> bool: return _clears(i, root, wrist, hub, way.rotated(along, angle) * out)
	if fits.call(turn):
		return way.rotated(along, turn)
	# 막혔으면 가까운 빈자리를 찾고, 막힌 각과의 사이를 반씩 좁혀 바위 바로 앞에 선다.
	# SEARCH의 두 칸 앞은 같은 쪽에서 방금 막힌 각이다
	var back := -1.0 if turn > 0.0 else 1.0
	for k in SEARCH.size():
		var open: float = SEARCH[k] * back
		if not fits.call(open):
			continue
		var shut: float = turn if k == 0 else SEARCH[maxi(k - 2, 0)] * back
		for _half in 5:
			var middle := (open + shut) * 0.5
			if fits.call(middle):
				open = middle
			else:
				shut = middle
		return way.rotated(along, open)
	return want.normalized()  # 가까이에 빈자리가 없다


## 팔꿈치가 hub에서 bend만큼 나간 자리에 있을 때 마디 둘이 바위에 걸리지 않는지. 마디는 굵으므로 팔꿈치보다 바깥쪽과 짚은
## 면 쪽으로 HAND_DEPTH씩 더 나간 점까지 손목과 어깨에서 레이를 쏜다.
func _clears(i: int, root: Vector3, wrist: Vector3, hub: Vector3, bend: Vector3) -> bool:
	_line.to = hub + bend + (bend.normalized() - _palm[i]) * HAND_DEPTH
	for from: Vector3 in [wrist, root]:
		_line.from = from
		if not get_world_3d().direct_space_state.intersect_ray(_line).is_empty():
			return false
	return true


static func _lay(part: MeshInstance3D, from: Vector3, to: Vector3, grow: float) -> void:
	var along := (to - from).normalized()
	var turn := Basis(Quaternion(Vector3.UP, along)) * Basis.from_scale(Vector3(1.0, grow, 1.0))
	part.global_transform = Transform3D(turn, (from + to) * 0.5)


static func _box(size: Vector3) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = size
	return box


static func _rod(length: float, radius: float) -> CapsuleMesh:
	var rod := CapsuleMesh.new()
	rod.radius = radius
	rod.height = length + radius * 1.4  # 마디 사이에 틈이 보이지 않게 끝을 겹친다
	rod.radial_segments = 10
	rod.rings = 2
	return rod


func _part(mesh: PrimitiveMesh, shade: float) -> MeshInstance3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(shade, shade, shade)
	paint.roughness = 1.0
	mesh.material = paint
	var part := MeshInstance3D.new()
	part.mesh = mesh
	add_child(part)
	return part
