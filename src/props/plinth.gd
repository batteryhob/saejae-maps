extends "res://src/props/prop.gd"
## 기도굴 앞의 기단. 세 맵의 기단이 모두 스테이지 전체 개수를 보인다. 쌓은 돌은 되돌리지 않는다.


func state() -> String:
	return str(journey.stacked())


func prompt() -> String:
	return "돌 쌓기" if journey.carried() != "" else ""


func interact() -> void:
	journey.stack()


func _size() -> Vector2:
	return Vector2(0.7, 0.5)
