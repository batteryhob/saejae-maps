extends "res://src/props/prop.gd"
## 말을 거는 사람. 말을 걸 때마다 다음 줄을 들려주고 끝나면 처음으로 돌아간다.
## role이 midboss면 사람이 아니라 필드 중간보스가 설 자리다. 살펴보면 lines로 무엇을 얻는 곳인지 알릴 뿐 몸, AI, 전투는 없다.

var _next := 0


func state() -> String:
	return "met" if journey.marked("met", id) else "new"


func prompt() -> String:
	return "재료 사냥터 살펴보기" if row["role"] == "midboss" else "말 걸기"


func interact() -> void:
	var lines: Array = row["lines"]
	journey.mark("met", id)
	journey.tell(lines[_next])
	_next = (_next + 1) % lines.size()


func _size() -> Vector2:
	return Vector2(0.35, 1.7)
