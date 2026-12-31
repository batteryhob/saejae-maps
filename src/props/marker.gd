extends "res://src/props/prop.gd"
## 출발점과 계절 지물. 바닥에 맞춰 둔 위치와 방향은 Skin에서 읽는다. 접근 판정은 없다.


func _build() -> void:
	collision_layer = 0
