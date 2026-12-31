extends "res://src/props/prop.gd"
## 처음 들어설 때 한 번 뜨는 안내. {look_up} 같은 토큰은 HUD가 버튼 이름으로 바꾼다.


func state() -> String:
	return "seen" if journey.marked("hinted", id) else "new"


func presence(inside: bool) -> void:
	if inside and journey.mark("hinted", id):
		journey.tell(row["text"])


func _build() -> void:
	var shape := CylinderShape3D.new()
	shape.radius = row["r"]
	shape.height = ZONE_HEIGHT
	_add_shape(shape, ZONE_CENTER)
