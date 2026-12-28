extends "res://src/props/kickrock.gd"
## 물차기. 바닥과 장애물을 검사하는 거리, 기절과 재사용은 기존 발차기 규칙을 따른다.
## 바닥에 남는 웅덩이에서 부채꼴로 퍼진다. 같은 전투터의 앞쪽 표적만 맞는다.

func spread(along: float) -> float:
	return 0.55 + along * 0.4


func _in_lane(to: Vector3, ahead: Vector3) -> bool:
	var along := to.dot(ahead)
	return along >= 0.0 and to.length_squared() <= run * run and absf(to.cross(ahead).y) <= spread(along)


func _size() -> Vector2:
	return Vector2(0.65, 0.35)
