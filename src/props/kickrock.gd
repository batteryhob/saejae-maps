extends "res://src/props/prop.gd"
## 차는 돌. 2스테이지 전투터마다 하나다. 차면 몸이 향한 쪽으로 곧게 굴러가 그 길에 선 표적을 모두 멈춘다.
## 모닥불은 플레이어 반대쪽으로 튀지만, 이 돌은 어느 쪽에서 차든 몸의 앞으로 간다. 수치는 모두 [가설]이다.
## 손에 드는 소원성취돌(stone)과 다른 물건이다. 들 수 없고 Journey에 기록을 남기지 않으며, 얼마 뒤 제자리에 다시 놓인다.

const LAYER_WORLD := 1 << 0
const REACH := 7.0  # 모닥불과 같다. 전투터의 clear 14 m가 이 거리에서 나온다
const HALF_WIDTH := 1.2  # 굴러간 선에서 표적의 가운데까지. 7 m 앞의 표적은 10° 가까이 빗나가도 맞는다
const RESET := 8.0
const STEP := 0.5  # 바닥을 살피는 간격
const CLEARANCE := 0.3  # 앞이 막혔는지 보는 높이. 돌의 반지름이다

# 마지막으로 굴러간 길과 거리. 표현은 읽기만 한다. 찬 뒤에는 -Z도 굴러간 쪽을 가리킨다
var path := PackedVector3Array()  # 바닥의 점. STEP마다 하나이고 첫 점은 제자리다
var run := 0.0


func state() -> String:
	return "out" if _left > 0.0 else "set"


func kick(_from: Vector3) -> bool:
	if _left > 0.0:
		return false
	var ahead: Vector3 = -map.player.carry_point().basis.z
	ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
	path = _roll(ahead)
	run = minf(path.size() * STEP, REACH)  # 막힌 걸음까지 친다. 벽에 붙어 선 표적도 맞는다
	look_at(global_position + ahead)
	_hold(RESET)
	for target: Area3D in map.props_of("dummy"):
		if target.row["arena"] == row["arena"] and _in_lane(target.global_position - global_position, ahead):
			target.stun()
	return true


## to는 돌에서 표적까지. 높낮이는 보지 않는다. 오르내림과 막힘은 _roll()이 바닥을 따라 이미 살폈다.
func _in_lane(to: Vector3, ahead: Vector3) -> bool:
	var along := to.dot(ahead)
	return along >= 0.0 and along <= run and absf(to.cross(ahead).y) <= HALF_WIDTH


## 바닥을 따라 곧게 간 길. 벽, 벼랑, 설 수 없는 비탈 앞에서 멈춘다. 전투터의 clear 안에는 그런 것이 없으므로 그 안에서는 막히지 않는다.
func _roll(ahead: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array([global_position])
	var lift := Vector3.UP * CLEARANCE
	while out.size() <= roundi(REACH / STEP):
		var under := _under(out[-1] + ahead * STEP)
		if under.is_empty() or rad_to_deg(under["normal"].angle_to(Vector3.UP)) > map.FLOOR_LIMIT_DEG:
			break
		if not _ray(out[-1] + lift, under["position"] + lift).is_empty():
			break
		out.append(under["position"])
	return out


## 그 자리의 바닥. 삼각면의 모서리를 꼭 맞게 지나는 광선은 드물게 빠지므로 1 cm 비켜 한 번 더 본다.
func _under(spot: Vector3) -> Dictionary:
	for aside: Vector3 in [Vector3.ZERO, Vector3(0.01, 0.0, 0.004)]:
		var hit := _ray(spot + aside + Vector3.UP * STEP, spot + aside + Vector3.DOWN * STEP)
		if not hit.is_empty():
			return hit
	return {}


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, to, LAYER_WORLD))


func _size() -> Vector2:
	return Vector2(0.4, 0.65)
