extends "res://src/props/prop.gd"
## 다리를 영구히 여는 레버. 기록에는 레버가 아니라 link의 id를 적는다. 충돌과 표시는 map_root가 켠다.


func state() -> String:
	return "open" if journey.marked("opened", row["link"]) else "shut"


func prompt() -> String:
	return "레버 당기기" if state() == "shut" else ""


func interact() -> void:
	journey.mark("opened", row["link"])


func _size() -> Vector2:
	return Vector2(0.15, 1.1)
