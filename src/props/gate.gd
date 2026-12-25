extends "res://src/props/portal.gd"
## 보스전 입구. 문턱은 portal과 같고, 넘어가는 대신 조건을 본다.
## 보스 장면은 본편 몫이라 여기서는 boss_reached까지만 낸다. 돌은 조건이 아니다.

const LESSONS := {"climb": "절벽을 끝까지 오르기", "fire": "모닥불을 차서 표적 멈추기"}


func state() -> String:
	return "open" if _missing().is_empty() else "shut"


func _entered() -> void:
	var missing := _missing()
	if missing.is_empty():
		journey.reach_boss()
	else:
		journey.tell("아직 할 일이 남았다. " + ", ".join(missing))


func _missing() -> PackedStringArray:
	var out := PackedStringArray()
	for lesson: String in row["requires"]:
		if not journey.marked("lesson", lesson):
			out.append(LESSONS.get(lesson, lesson))
	return out
