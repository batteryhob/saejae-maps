extends "res://src/props/prop.gd"
## 억새여우. 찾으면 reveals의 자리가 지도에 뜨고 그 둘레의 안개가 걷힌다. 찍을 것과 걷을 곳은 map_root.gd가 정한다.


func state() -> String:
	return "found" if journey.marked("found", id) else "hidden"


func prompt() -> String:
	return "살펴보기" if state() == "hidden" else ""


func interact() -> void:
	if not journey.mark("found", id):
		return
	# 여우보다 먼저 챙기거나 쌓은 것은 지도에 뜨지 않는다. 그때는 표시했다고 하지 않는다
	var shown: bool = map.pins().any(func(pin: Dictionary) -> bool: return pin["id"] in row["reveals"])
	if shown:
		journey.tell("억새여우가 숨은 자리를 알려 주었다. {map} 지도에 표시했다.")
	else:
		journey.tell("억새여우가 알려 줄 것은 이미 찾았다.")


func _size() -> Vector2:
	return Vector2(0.4, 0.6)
