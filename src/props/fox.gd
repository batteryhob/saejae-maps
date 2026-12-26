extends "res://src/props/prop.gd"
## 억새여우. 찾으면 reveals의 두 곳이 지도에 뜬다. 안개는 걷지 않는다. 무엇을 찍을지는 map_root.gd의 pins()가 정한다.

# 부르는 이름. 키는 지도 표시의 종류를 알파벳순으로 이은 것이다. 한 마리가 알려 주는 조합은 앞의 셋뿐이다
const NAMES := {
	"npc stone": "장인과 소원성취돌",
	"stone stone": "소원성취돌 두 개",
	"midboss stone": "중간보스와 소원성취돌",
	# 둘의 사정이 다르면 따로 부른다
	"npc": "장인",
	"midboss": "중간보스",
	"stone": "소원성취돌 하나",
}


func state() -> String:
	return "found" if journey.marked("found", id) else "hidden"


func prompt() -> String:
	return "살펴보기" if state() == "hidden" else ""


## 새로 뜬 곳, 이미 떠 있던 곳, 챙겨서 뜨지 않는 돌을 가려 말한다. 알림은 한 번만 낸다.
func interact() -> void:
	var before := _pinned()
	if not journey.mark("found", id):
		return
	var after := _pinned()  # mark()가 돌아오면 pins()는 이미 바뀌어 있다
	var fresh: Array[String] = []
	var known: Array[String] = []
	var taken: Array[String] = []
	for goal: String in row["reveals"]:
		if not after.has(goal):
			taken.append("stone")  # 들거나 쌓거나 다른 맵에 둔 돌이다. npc는 자리를 뜨지 않는다
		elif before.has(goal):
			known.append(after[goal])
		else:
			fresh.append(after[goal])

	var lines := PackedStringArray()
	if fresh.is_empty():
		lines.append("억새여우를 찾았다.")
	else:
		lines.append("억새여우가 %s의 자리를 {map} 지도에 표시했다." % _names(fresh))
	if not known.is_empty():
		lines.append("%s의 자리는 이미 {map} 지도에 있다." % _names(known))
	if not taken.is_empty():
		lines.append("%s는 이미 챙겼다." % _names(taken))
	journey.tell(" ".join(lines))


## 지금 지도에 떠 있는 것. id → 표시의 종류
func _pinned() -> Dictionary:
	var kinds := {}
	for pin: Dictionary in map.pins():
		kinds[pin["id"]] = pin["kind"]
	return kinds


static func _names(kinds: Array[String]) -> String:
	kinds.sort()
	return NAMES[" ".join(PackedStringArray(kinds))]


func _size() -> Vector2:
	return Vector2(0.4, 0.6)
