extends "res://src/props/prop.gd"
## 억새여우. 찾으면 reveals의 id가 지도에 뜬다. 표시할 목록은 map_root.pins()가 만든다.


func state() -> String:
	return "found" if journey.marked("found", id) else "hidden"


func prompt() -> String:
	return "살펴보기" if state() == "hidden" else ""


func interact() -> void:
	if journey.mark("found", id):
		journey.tell("억새여우가 숨은 자리를 알려 주었다. {map} 지도에 표시했다.")


func _size() -> Vector2:
	return Vector2(0.4, 0.6)
