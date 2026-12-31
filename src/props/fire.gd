extends "res://src/props/prop.gd"
## 모닥불. 차면 플레이어 반대쪽 부채꼴로 불씨가 튀어 그 안의 표적을 멈춘다. 수치는 모두 [가설]이다.

## 발차기 때만 불씨를 뿌린다. 재점화를 수동으로 취소하면 남은 불씨도 거둔다.
signal kick_effect(active: bool)

const REACH := 7.0
const SPREAD_DEG := 35.0
const RELIGHT := 8.0

var _enabled := true


func _ready() -> void:
	add_to_group(&"fire_sources")


## 수동으로 끈 불은 이 맵에서 다시 켤 때까지 꺼져 있다. 발차기로 꺼진 동안에도 직접 지정할 수 있다.
func set_lit(on: bool) -> void:
	if _left > 0.0:
		_left = 0.0
		set_physics_process(false)
		kick_effect.emit(false)
	_enabled = on
	refresh()


func is_lit() -> bool:
	return _enabled and _left == 0.0


func state() -> String:
	return "lit" if is_lit() else "out"


func kick(from: Vector3) -> bool:
	var away := _flat(global_position - from)
	if not is_lit() or away.is_zero_approx():
		return false
	if _burst(away, RELIGHT, _in_sparks):
		journey.mark("lesson", "fire")
	if _left > 0.0:
		kick_effect.emit(true)
	return true


func _in_sparks(to: Vector3, away: Vector3) -> bool:
	to = _flat(to)
	return to.length() <= REACH and rad_to_deg(away.angle_to(to)) <= SPREAD_DEG


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _size() -> Vector2:
	return Vector2(0.5, 0.7)
