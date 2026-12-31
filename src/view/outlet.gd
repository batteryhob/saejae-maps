extends Node3D
## 물길 양옆의 돌은 검수한 충돌과 같은 면에 지형 붓결을 입힌다.
const Surface := preload("res://src/view/surface.gd")


func _ready() -> void:
	add_child(Surface.shell(get_parent(), Surface.tones()))
