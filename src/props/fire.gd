extends "res://src/props/prop.gd"
## 모닥불. 차면 플레이어 반대쪽 부채꼴로 불씨가 튀어 그 안의 표적을 멈춘다. 수치는 모두 [가설]이다.

const REACH := 7.0
const SPREAD_DEG := 35.0
const RELIGHT := 8.0


func state() -> String:
	return "out" if _left > 0.0 else "lit"


func kick(from: Vector3) -> bool:
	var away := _flat(global_position - from)
	if _left > 0.0 or away.is_zero_approx():
		return false
	if _burst(away, RELIGHT, _in_sparks):
		journey.mark("lesson", "fire")
	return true


func _in_sparks(to: Vector3, away: Vector3) -> bool:
	to = _flat(to)
	return to.length() <= REACH and rad_to_deg(away.angle_to(to)) <= SPREAD_DEG


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _size() -> Vector2:
	return Vector2(0.5, 0.7)
