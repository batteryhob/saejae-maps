extends "res://src/props/prop.gd"
## 기도굴의 기도 자리. 디스크에 쓰는 곳은 여기뿐이다. yaw는 기도할 때 바라보는 방향이다.


func prompt() -> String:
	return "기도하기"


func interact() -> void:
	# 든 돌은 손에 남기고, 저장본에만 내려놓은 자리로 적는다
	journey.pray(id, map.drop_spot() if journey.carried() != "" else null)


func _size() -> Vector2:
	return Vector2(0.6, 1.2)
