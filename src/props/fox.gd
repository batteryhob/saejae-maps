extends "res://src/props/prop.gd"
## 억새여우. 찾으면 reveals의 자리가 지도에 뜨고 그 둘레의 안개가 걷힌다. 찍을 것과 걷을 곳은 map_root.gd가 정한다.


func state() -> String:
	return "found" if journey.marked("found", id) else "hidden"


func prompt() -> String:
	return "살펴보기" if state() == "hidden" else ""


func interact() -> void:
	var before := _pinned()
	if not journey.mark("found", id):
		return
	# mark()가 돌아오면 지도는 이미 바뀌어 있다. 새로 뜬 것이 없으면 표시했다고 하지 않는다.
	# 안개가 걷혀 먼저 뜬 자리는 그대로 지도에 있고, 먼저 챙기거나 쌓은 것은 뜨지 않는다
	var after := _pinned()
	if after > before:
		journey.tell("억새여우가 숨은 자리를 알려 주었다. {map} 지도에 표시했다.")
	elif after > 0:
		journey.tell("억새여우가 알려 줄 자리는 이미 {map} 지도에 표시되어 있다.")
	else:
		journey.tell("억새여우가 알려 줄 것은 이미 찾았다.")


## reveals 가운데 지금 지도에 떠 있는 수. 여우를 찾았다고 줄지는 않는다.
func _pinned() -> int:
	return map.pins().filter(func(pin: Dictionary) -> bool: return pin["id"] in row["reveals"]).size()


func _size() -> Vector2:
	return Vector2(0.4, 0.6)
