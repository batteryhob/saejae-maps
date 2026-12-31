extends "probe.gd"
## 실제 장면에서 스테이지를 처음부터 끝까지 지난다. 출입구는 걸어서 지나고, 물건과 기도는 살피기 입력으로 쓴다.
## --case=new는 새로 시작해 관문을 지나 기도하고, --case=resume은 새 프로세스가 그 저장을 제목에서 이어 한다.
## 맵 사이의 먼 길은 걷지 않고 옮겨 선다. 길과 벽을 실제로 지나는 시험은 맵 담당의 재생 검사다.

const ROUTES := {4: ["j", "JK", "k", "KL", "l"], 5: ["m", "MN", "n", "NO", "o"]}
const ERRANDS := {4: ["j_story", "l_help"], 5: []}

var stage := 0
var route: Array = []


func _test() -> void:
	stage = option("stage").to_int()
	route = ROUTES[stage]
	await open_title()
	expect(journey.stage == stage, "--stage=%d로 연다" % stage)
	if option("case") == "resume":
		await _resume()
	else:
		await _new()


func _new() -> void:
	expect(not journey.has_save() and current_scene._picked == 1, "저장이 없으면 새로 시작이 골라져 있다")
	await tap("ui_accept")
	if not expect(await arrived(0) and arrivals.back() == [route[0], "start"], "첫 맵에서 시작한다: %s" % [arrivals]):
		return
	_hud()
	await _teach()
	await _fox()
	await cross(route[1], route[2])
	_hud()
	await _fox()
	await cross(route[3], route[4])
	_hud()
	await _fox()

	var gate: Node3D = world.piece("BOSS")
	if stage == 4:
		# 사연을 듣지 않고 온 사람. 관문은 남은 일을 알리고, 되돌아가 들은 뒤 다시 와서 연다
		await _knock(false, ["사연", "증표"])
		await use("l_help")
		expect(said("강철이 돕기 1/2") and gate.state() == "shut", "증표만으로는 열리지 않는다")
		await _knock(false, ["사연"])
		await cross(route[3], route[2])
		await cross(route[1], route[0])
		await use("j_story")
		expect(said("강철이 돕기 2/2  3관으로 가자."), "둘을 채우면 관문을 가리킨다: %s" % [notes.slice(-2)])
		expect(not world.piece("j_story").visible, "들은 사연은 다시 놓이지 않는다")
		await cross(route[1], route[2])
		await cross(route[3], route[4])
		expect(not world.piece("l_help").visible, "챙긴 증표는 다시 놓이지 않는다")
	else:
		await cross(route[3], route[2])
		await cross(route[1], route[0])
		await cross(route[1], route[2])
		await cross(route[3], route[4])
		expect(world.piece("BOSS").state() == "open", "부탁이 없는 관문은 열려 있다")
	await _knock(true, [])
	var progress: Dictionary = journey.snapshot()
	expect(progress["stacked"] == 0 and progress["carried"] == "", "돌 없이 관문을 지난다")

	# 돌을 들고 기도한다. 다른 맵에 하나를 두고 와서 세 맵이 한 진행을 나누는지도 본다
	var stones: Array = world.props_of("stone").map(func(prop: Node3D) -> String: return prop.id)
	await use(stones[0])
	expect(journey.carried() == stones[0], "돌을 든다")
	await cross(route[3], route[2])
	expect(journey.carried() == stones[0] and world.piece(stones[0]).visible, "맵을 넘어도 손에 있다")
	await tap("interact")
	expect(journey.stone(stones[0]).get("map") == route[2], "돌을 내려놓으면 그 맵에 남는다")
	await ticks(40)
	await cross(route[3], route[4])
	expect(world.piece(stones[0]) == null, "두고 온 돌은 여기 없다")
	await use(stones[1])
	await use(_only("prayer").id)
	expect(journey.has_save() and journey.snapshot()["prayer"] == _only("prayer").id, "기도하면 저장한다")
	expect(FileAccess.file_exists("user://s%d.json" % stage), "s%d.json에 적는다" % stage)
	for other in range(1, 6):
		expect(other == stage or not FileAccess.file_exists("user://s%d.json" % other), "s%d.json은 만들지 않는다" % other)


func _resume() -> void:
	expect(journey.has_save() and current_scene._picked == 0 and not current_scene._buttons[0].disabled, "저장이 있으면 이어하기가 골라져 있다")
	for other: int in [3, 4 if stage == 5 else 5]:
		journey.choose_stage(other)
		expect(not journey.has_save(), "%d스테이지에는 저장이 없다" % other)
	journey.choose_stage(stage)
	await tap("ui_accept")
	var last: String = route[4]
	if not expect(await arrived(0) and arrivals.back() == [last, _only("prayer").id], "기도한 자리에서 잇는다: %s" % [arrivals]):
		return
	var progress: Dictionary = journey.snapshot()
	var taken: Array = progress["marks"]["taken"]
	expect(ERRANDS[stage].all(func(id: String) -> bool: return id in taken) and taken.size() == ERRANDS[stage].size(), "부탁이 남아 있다: %s" % [taken])
	expect(progress["marks"]["found"].size() == 3, "찾은 여우 셋이 남아 있다")
	var stones: Array = props_in(data_of(last), "stone").map(func(row: Dictionary) -> String: return row["id"])
	expect(journey.carried() == stones[1] and world.piece(stones[1]).visible, "들고 기도한 돌이 손에 있다")
	expect(journey.stone(stones[0]).get("map") == route[2], "다른 맵에 둔 돌을 기억한다")
	expect(world.piece("BOSS").state() == "open", "이어 해도 관문이 열려 있다")
	await use(_only("plinth").id)
	expect(journey.stacked() == 1 and journey.carried() == "", "기단에 쌓는다")
	await _knock(true, [])
	await cross(route[3], route[2])
	expect(world.piece(stones[0]) != null and world.piece(stones[0]).visible, "두고 온 돌이 그 자리에 있다")
	expect(_only("plinth").state() == "1", "기단은 스테이지 전체의 수를 보인다")


func _only(kind: String) -> Node3D:
	return world.props_of(kind)[0]


## 관문으로 걸어 들어간다. 열려 있으면 한 번 인계하고, 닫혀 있으면 남은 일만 알린다.
func _knock(open: bool, names: Array) -> void:
	var gate: Node3D = world.piece("BOSS")
	expect(gate.state() == ("open" if open else "shut"), "관문이 %s" % ("열려 있다" if open else "닫혀 있다"))
	await ticks(5)
	notes.clear()
	var before := bosses
	var there := await walk_out("BOSS", func() -> bool: return bosses > before or not notes.is_empty())
	await ticks(30)
	expect(there and bosses == before + int(open), "관문에서 인계 신호 %d" % (bosses - before))
	if open:
		var ending: String = load("res://src/view/hud.gd").get_script_constant_map()["ENDINGS"][world.data["map"]]
		expect(notes.is_empty() and _shown(ending), "끝맺는 말을 띄운다")
	else:
		for title: String in ["사연", "증표"]:
			expect(said(title) == (title in names), "남은 일에 %s: %s" % [title, notes])
	await stand(world._arrival("BOSS").origin, world._arrival("BOSS").basis.z * -1.0)


## 화면 아래 알림에 그 글이 떠 있는가
func _shown(text: String) -> bool:
	return world.get_node(^"Hud")._talk.get_children().any(func(box: Node) -> bool: return box.get_meta(&"said", "") == text)


## 지도의 이웃 이름과, 출발점까지 이어 잰 높이
func _hud() -> void:
	var map: String = world.data["map"]
	var hud: Node = world.get_node(^"Hud")
	expect(hud._height_from == "출발점 기준", map + "의 높이를 출발점에서 잰다")
	for row: Dictionary in props_in(world.data, "portal"):
		expect(hud._atlas._beyond[row["id"]] == data_of(row["to"])["title"], "%s의 지도에서 %s 너머의 이름" % [map, row["id"]])


## 첫 맵의 탐험 안내는 한 번만 뜬다.
func _teach() -> void:
	var hint: Node3D = world.props_of("hint")[0]
	# J의 첫 안내 반경에는 출발점도 포함된다. 맵 입장 때 이미 뜬 안내도 함께 센다.
	for turn in 2:
		expect(await stand(hint.global_position, Vector3.FORWARD), "안내 자리에 선다")
		await ticks(20)
		expect(notes.count(hint.row["text"]) == 1 and hint.state() == "seen", "탐험 안내 %d번째: %s" % [turn + 1, notes])
		if turn == 0:
			expect(await stand(world.data.arenas[0].center, Vector3.FORWARD), "안내 범위에서 벗어난다")
	await stand(world._arrival("start").origin, Vector3.FORWARD)


## 여우를 찾으면 두 곳이 안개 속에서도 뜨고, 안개는 발길로만 걷힌다.
func _fox() -> void:
	var map: String = world.data["map"]
	var fox: Node3D = _only("fox")
	var goals: Array = fox.row["reveals"]
	var seen := func() -> Array: return world.pins().map(func(pin: Dictionary) -> String: return pin["id"])
	if not expect(await beside(fox), map + " 여우 앞에 선다"):
		return
	await ticks(30)
	var fog: PackedInt32Array = journey.revealed(map)
	expect(not goals.any(func(id: String) -> bool: return id in seen.call()), map + " 찾기 전에는 두 곳을 찍지 않는다")
	await tap("interact")
	expect(fox.state() == "found" and goals.all(func(id: String) -> bool: return id in seen.call()), map + " 두 곳을 지도에 찍는다")
	var kinds: Array = world.pins().filter(func(pin: Dictionary) -> bool: return pin["id"] in goals).map(
			func(pin: Dictionary) -> String: return pin["kind"])
	kinds.sort()
	expect(kinds == [["npc", "stone"], ["midboss", "stone"], ["stone", "stone"]][route.find(map) >> 1], "%s가 알려 준 종류 %s" % [map, kinds])
	await ticks(30)
	expect(journey.revealed(map) == fog, map + " 안개는 그대로다")
