extends "res://src/props/prop.gd"
## 기도굴의 기도 자리. 디스크에 쓰는 곳은 여기뿐이다. yaw는 기도할 때 바라보는 방향이다.


func prompt() -> String:
	return "기도하기"


## 든 돌은 기도해도, 저장을 이어 해도 손에 남는다.
func interact() -> void:
	journey.pray(id)


func _size() -> Vector2:
	return Vector2(0.6, 1.2)
