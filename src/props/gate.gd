extends "res://src/props/portal.gd"
## 보스전 입구. 문턱은 portal과 같고, 넘어가는 대신 조건을 본다.
## 보스 장면은 본편 몫이라 여기서는 boss_reached까지만 낸다. 돌은 조건이 아니다.
## 1스테이지는 배운 것(lesson)을, 2~4스테이지는 챙긴 물건과 들은 사연(taken)을 묻는다. 5스테이지는 조건이 없어 처음부터 열려 있다.
## 관문은 Journey의 기록을 읽기만 하고 따로 적지 않는다.

const Loot := preload("res://src/props/loot.gd")
const TASKS := {"climb": "절벽을 끝까지 오르기", "fire": "모닥불을 차서 표적 멈추기",
	"skirt": "성황신의 잃어버린 치마를 찾아 가져오기",
	"trace_g": "물안개골 물가의 흔적", "trace_h": "층층폭포의 젖은 바위", "trace_i": "용추물목 급류의 흔적",
	"story": "강철이의 사연 듣기", "help": "강철이의 승천을 도울 증표 찾기"}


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
	for need: String in row["requires"]:
		if not _met(need):
			out.append(TASKS.get(need, need))
	return out


func _met(need: String) -> bool:
	if Loot.ONLY.has(need):
		return Loot.holds(journey, need)
	return journey.marked("lesson", need)
