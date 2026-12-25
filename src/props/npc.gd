extends "res://src/props/prop.gd"
## 말을 거는 사람. 말을 걸 때마다 다음 줄을 들려주고 끝나면 처음으로 돌아간다.

var _next := 0


func state() -> String:
	return "met" if journey.marked("met", id) else "new"


func prompt() -> String:
	return "말 걸기"


func interact() -> void:
	var lines: Array = row["lines"]
	journey.mark("met", id)
	journey.tell(lines[_next])
	_next = (_next + 1) % lines.size()


func _size() -> Vector2:
	return Vector2(0.35, 1.7)
