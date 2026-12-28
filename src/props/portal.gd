extends "res://src/props/prop.gd"
## 이웃 맵으로 나가는 문. yaw가 나가는 방향이고 폭 w, 깊이 4 m다.

const DEPTH := 4.0

var _armed := false  # 이 문으로 도착했으면 플레이어가 한 번 벗어난 뒤에 켜진다


func presence(inside: bool) -> void:
	if inside and _armed:
		_entered()
	_armed = not inside


func _entered() -> void:
	journey.travel(row["to"], id)


func _build() -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(row["w"], ZONE_HEIGHT, DEPTH)
	_add_shape(box, ZONE_CENTER)
