extends "res://src/props/prop.gd"
## 전투터의 간격을 재는 중립 기둥. 적이 아니며 피해와 반격이 없다.

const STUN := 3.0  # [가설]


func state() -> String:
	return "stunned" if _left > 0.0 else "idle"


## 불씨를 맞았다. fire가 부른다.
func stun() -> void:
	_hold(STUN)


func hit(_from: Vector3) -> bool:
	return true


func _size() -> Vector2:
	return Vector2(0.35, 1.8)
