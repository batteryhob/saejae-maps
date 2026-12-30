extends "probe.gd"
## 4스테이지의 사연과 증표, 5스테이지의 조건 없는 관문. 실제 loot.gd와 gate.gd를 빈 바닥에 세워 모든 순서를 돌린다.
## 맵 사이를 오가며 채우는 일은 travel.gd가 실제 장면에서 본다.

const Loot := preload("res://src/props/loot.gd")
const Gate := preload("res://src/props/gate.gd")
const NAMES := {"story": "사연", "help": "증표"}

var field := Node3D.new()


func _test() -> void:
	root.add_child(field)
	var gate := _put(Gate, {"id": "BOSS", "kind": "gate", "w": 5.0, "requires": ["help", "story"]})
	for order: Array in [[], ["story"], ["help"], ["story", "help"], ["help", "story"]]:
		_fresh("l", "KL")
		var items := {"story": _put(Loot, {"id": "j_story", "kind": "loot", "item": "story"}),
			"help": _put(Loot, {"id": "l_help", "kind": "loot", "item": "help"})}
		# 다른 스테이지의 배움과 평범한 물건은 조건을 채우지 않는다
		for row: Array in [["lesson", "climb"], ["lesson", "fire"], ["taken", "l_gotgam1"], ["met", "j_artisan"], ["found", "l_fox1"]]:
			journey.mark(row[0], row[1])
		var held := 0
		for item: String in order:
			held += 1
			expect(items[item].state() == "there" and items[item].prompt() != "", item + " 놓여 있다")
			notes.clear()
			items[item].interact()
			items[item].interact()
			expect(notes.size() == 1 and "강철이 돕기 %d/2" % held in notes[0], "%s 한 번만 챙기고 센다: %s" % [item, notes])
			expect(("3관으로 가자" in notes[0]) == (held == 2), "%s 둘을 채웠을 때만 관문을 가리킨다" % item)
			expect(items[item].state() == "taken" and items[item].prompt() == "" and not items[item].visible, item + " 사라진다")
		var open := order.size() == 2
		expect(gate.state() == ("open" if open else "shut"), "%s 뒤의 관문 %s" % [order, gate.state()])
		notes.clear()
		var before := bosses
		gate.presence(false)
		gate.presence(true)
		gate.presence(true)
		expect(bosses == before + int(open), "%s 뒤 문턱에서 인계 신호 %d" % [order, bosses - before])
		for item: String in NAMES:
			expect(notes.any(func(text: String) -> bool: return NAMES[item] in text) == (not open and not item in order),
					"%s 뒤 남은 일에 %s: %s" % [order, item, notes])
		expect(journey.stacked() == 0 and journey.carried() == "", "돌은 조건이 아니다")
		for item: Node in items.values():
			item.free()

	# 하나뿐인 물건은 다른 id로 챙긴 기록에 넘어가지 않는다
	_fresh("l", "KL")
	for id: String in ["l_story", "k_help", "j_help", "story", "help"]:
		journey.mark("taken", id)
	expect(gate.state() == "shut", "엉뚱한 id의 기록으로는 열리지 않는다")

	# 도착한 자리가 문턱이면 한 번 벗어난 뒤에 받는다
	var before := bosses
	_fresh("o", "NO")
	var free_gate := _put(Gate, {"id": "BOSS", "kind": "gate", "w": 5.0, "requires": []})
	expect(free_gate.state() == "open", "5스테이지 관문은 처음부터 열려 있다")
	free_gate.presence(true)
	expect(bosses == before, "문턱에서 시작하면 바로 넘기지 않는다")
	free_gate.presence(false)
	notes.clear()
	free_gate.presence(true)
	free_gate.presence(true)
	expect(bosses == before + 1 and notes.is_empty(), "5스테이지는 부탁 없이 한 번 인계한다")

	# 앞 스테이지의 문구와 셈은 그대로다
	_fresh("i", "HI")
	for n in 3:
		var letter: String = "ghi"[n]
		var trace := _put(Loot, {"id": letter + "_trace", "kind": "loot", "item": "trace_" + letter})
		notes.clear()
		trace.interact()
		expect(notes[0].ends_with(["왕꾸구리 흔적 1/3", "왕꾸구리 흔적 2/3", "왕꾸구리 흔적 3/3  2관으로 가자."][n]), "흔적 문구: %s" % [notes])
	_fresh("f", "EF")
	var skirt := _put(Loot, {"id": "f_skirt", "kind": "loot", "item": "skirt"})
	journey.mark("taken", "d_skirt")
	expect(skirt.state() == "there", "엉뚱한 id의 기록은 치마로 읽지 않는다")
	notes.clear()
	skirt.interact()
	expect(notes == (["성황신의 잃어버린 치마를 챙겼다. 성황신전 입구로 가져가자."] as Array[String]), "치마 문구: %s" % [notes])

	# 지도와 끝맺는 말. 빠지면 1스테이지의 말이 대신 나온다
	var hud: Dictionary = load("res://src/view/hud.gd").get_script_constant_map()["ENDINGS"]
	var atlas: Dictionary = load("res://src/view/atlas.gd").get_script_constant_map()["GATES"]
	expect("3관" in atlas.get("l", "") and "4스테이지" in hud.get("l", ""), "L의 관문 이름과 끝맺는 말")
	expect("학주전" in atlas.get("o", "") and "5스테이지" in hud.get("o", ""), "O의 관문 이름과 끝맺는 말")


func _put(script: GDScript, row: Dictionary) -> Area3D:
	var prop: Area3D = script.new()
	field.add_child(prop)
	prop.setup(field, row)
	prop.refresh()
	journey.changed.connect(prop.refresh.unbind(2))
	return prop


## 그 맵이 든 스테이지를 빈 진행으로 연다. 다른 스테이지의 맵을 거치면 진행이 비워진다.
func _fresh(map: String, entry: String) -> void:
	journey.begin("a" if map != "a" else "d")
	journey.begin(map)
	journey.arrive(entry)
