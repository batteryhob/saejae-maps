extends "probe.gd"
## 스키마의 4·5스테이지 규칙. 정상 세 맵은 통과하고, 규약을 하나만 어긴 사본은 바로 그 자리를 짚어 거부해야 한다.
## 1~3스테이지의 아홉 맵도 같은 검사를 지나고, 새 지물과 새 부탁을 넣으면 거부하는지 본다.

const HOPE := {  # 공동 연동 규약. src의 표를 읽지 않고 따로 적는다
	"jkl": {"doors": {"j": ["start", "JK"], "k": ["JK", "KL"], "l": ["KL", "BOSS"]}, "kick": "leaf",
		"requires": ["help", "story"], "quest": {"j_story": "story", "l_help": "help"}},
	"mno": {"doors": {"m": ["start", "MN"], "n": ["MN", "NO"], "o": ["NO", "BOSS"]}, "kick": "snow",
		"requires": [], "quest": {}}}
const KICKS := ["fire", "kickrock", "splash", "leaf", "snow"]

var schema: GDScript


func _test() -> void:
	schema = load("res://src/schema.gd")
	for letters: String in HOPE:
		var maps := _group(letters)
		_normal(maps, HOPE[letters])
		_reject(maps, HOPE[letters])
	for letters: String in ["abc", "def", "ghi"]:
		_old(_group(letters))
	_stage()


func _group(letters: String) -> Array:
	return Array(letters.split("")).map(func(map: String) -> Dictionary: return data_of(map))


# 정상 -----------------------------------------------------------------------

func _normal(maps: Array, hope: Dictionary) -> void:
	for data: Dictionary in maps:
		var issues: PackedStringArray = schema.check(data)
		expect(issues.is_empty(), "%s 구조 통과: %s" % [data["map"], issues])
		_lay(data, hope)
	var issues: PackedStringArray = schema.check_stage(maps)
	expect(issues.is_empty(), "%s 묶음 통과: %s" % [maps[0]["map"], issues])


## 배치가 규약대로인가. 스키마가 막지 않는 것까지 데이터에서 바로 센다.
func _lay(data: Dictionary, hope: Dictionary) -> void:
	var map: String = data["map"]
	var ends: Array = hope["doors"][map]
	var place: int = hope["doors"].keys().find(map)
	expect(data["default_entry"] == ends[0], map + " 첫 입구")
	var doors: Array = data["props"].filter(func(row: Dictionary) -> bool: return row["kind"] in ["start"] + DOORS)
	var ids: Array = doors.map(func(row: Dictionary) -> String: return row["id"])
	ids.sort()
	var want: Array = ends.duplicate()
	want.sort()
	expect(ids == want, "%s 출입구 %s" % [map, ids])
	expect(props_in(data, "stone").size() == [1, 1, 2][place], map + " 돌 1+1+2")
	var roles := props_in(data, "npc").map(func(row: Dictionary) -> String: return row["role"])
	expect(roles == [["artisan"], ["midboss"], []][place], "%s 역할 %s" % [map, roles])
	var fox: Array = props_in(data, "fox")
	var goals := (props_in(data, "npc") + props_in(data, "stone")).map(func(row: Dictionary) -> String: return row["id"])
	var told: Array = fox[0]["reveals"].duplicate() if fox.size() == 1 else []
	goals.sort()
	told.sort()
	expect(told == goals and goals.size() == 2, "%s 여우 한 마리가 두 곳 모두 %s" % [map, told])
	var taught := props_in(data, "hint").filter(func(row: Dictionary) -> bool: return "{kick}" in row["text"]).size()
	expect(taught == 1 if place == 0 else true, "%s 발차기 안내 %d" % [map, taught])
	for row: Dictionary in data["props"]:
		if row["kind"] in KICKS:
			expect(row["kind"] == hope["kick"], row["id"] + " 지물 종류")
	var errands := {}
	for row: Dictionary in props_in(data, "loot"):
		if not row["item"] in ["gotgam", "herb", "sansam"]:
			errands[row["id"]] = row["item"]
	var wanted := {}
	for id: String in hope["quest"]:
		if id.begins_with(map + "_"):
			wanted[id] = hope["quest"][id]
	expect(errands == wanted, "%s 부탁 %s" % [map, errands])
	var finds := _finds(data, hope).size()
	expect(finds > 0, "%s에 필드 아이템(곶감·약초·산삼)이 하나는 있어야 한다. 지금은 %d개" % [map, finds])
	if place == 2:
		var needs: Array = props_in(data, "gate")[0]["requires"].duplicate()
		needs.sort()
		expect(needs == hope["requires"], "%s 관문 조건 %s" % [map, needs])
	# 기도굴은 출구 직전이다. 곧은 거리로 재므로 입구보다 출구에 훨씬 가까운지까지만 본다
	var at := {}
	for row: Dictionary in data["props"]:
		at[row["id"]] = row["pos"]
	var prayer: Vector3 = props_in(data, "prayer")[0]["pos"]
	var plinth: Vector3 = props_in(data, "plinth")[0]["pos"]
	var ahead: float = prayer.distance_to(at[ends[1]])
	expect(ahead < prayer.distance_to(at[ends[0]]) * 0.5, "%s 기도굴에서 출구까지 %.0f m" % [map, ahead])
	expect(prayer.distance_to(plinth) < 20.0, "%s 기도굴에서 기단까지 %.0f m" % [map, prayer.distance_to(plinth)])


## 부탁이 아닌 loot
static func _finds(data: Dictionary, hope: Dictionary) -> Array:
	return props_in(data, "loot").filter(func(row: Dictionary) -> bool: return not hope["quest"].has(row["id"]))


# 거부 -----------------------------------------------------------------------

## change가 사본을 하나만 고친다. where는 오류가 짚어야 할 자리다. 다른 규칙에 우연히 걸린 것은 치지 않는다.
func _refuse(data: Dictionary, where: String, change: Callable) -> void:
	var trial := data.duplicate(true)
	change.call(trial)
	expect(trial != data, "%s: 고친 것이 없는 시험이다" % where)
	var issues: PackedStringArray = schema.check(trial)
	expect(Array(issues).any(func(line: String) -> bool: return line.begins_with(where + ": ")),
			"%s의 %s를 짚어 거부한다: %s" % [data["map"], where, issues])


func _set_field(data: Dictionary, id: String, field: String, value: Variant) -> void:
	_refuse(data, "%s.%s" % [id, field], func(trial: Dictionary) -> void: _row(trial, id)[field] = value)


## 같은 종류를 하나 더 두거나 모두 뺀다.
func _wrong_count(data: Dictionary, kind: String, more: bool) -> void:
	_refuse(data, "%s.%s" % [data["map"], kind], func(trial: Dictionary) -> void:
		if more:
			var extra: Dictionary = props_in(trial, kind)[0].duplicate(true)
			extra["id"] = data["map"] + "_extra"
			trial["props"].append(extra)
		else:
			trial["props"] = trial["props"].filter(func(row: Dictionary) -> bool: return row["kind"] != kind))


static func _row(data: Dictionary, id: String) -> Dictionary:
	return data["props"].filter(func(row: Dictionary) -> bool: return row["id"] == id)[0]


func _reject(maps: Array, hope: Dictionary) -> void:
	for place in 3:
		var data: Dictionary = maps[place]
		var map: String = data["map"]
		var kick: Dictionary = props_in(data, hope["kick"])[0]
		var arena: String = kick["arena"]
		for other: String in KICKS:
			if other != hope["kick"]:
				_set_field(data, kick["id"], "kind", other)
		_set_field(data, kick["id"], "arena", "no_such_arena")
		_refuse(data, arena + ".props", func(trial: Dictionary) -> void:
			trial["props"] = trial["props"].filter(func(row: Dictionary) -> bool: return row["id"] != kick["id"]))
		_refuse(data, arena + ".props", func(trial: Dictionary) -> void:
			trial["props"].append(kick.merged({"id": map + "_extra"}, true)))
		_refuse(data, "g_leaf1.id", func(trial: Dictionary) -> void: _row(trial, kick["id"])["id"] = "g_leaf1")
		_refuse(data, map + ".default_entry", func(trial: Dictionary) -> void:
			trial["default_entry"] = props_in(trial, "prayer")[0]["id"])
		for kind: String in ["fox", "prayer", "plinth"]:
			_wrong_count(data, kind, false)
			_wrong_count(data, kind, true)
		_wrong_count(data, "stone", place != 2)  # J, K는 둘이면, L은 하나도 없으면
		var fox: Dictionary = props_in(data, "fox")[0]
		var goals: Array = fox["reveals"]
		for told: Array in [[], [goals[0]], [goals[0], goals[0]], goals + [fox["id"]], [goals[0], "g_stone1"], [goals[0], kick["id"]]]:
			_set_field(data, fox["id"], "reveals", told)
		for door: String in hope["doors"][map]:
			var row := _row(data, door)
			if row["kind"] == "portal":
				for to: String in [map, "g", "a" if map != "a" else "b", hope["doors"].keys()[2 - place] if place != 1 else "i"]:
					_set_field(data, door, "to", to)
				_refuse(data, "%s.%s" % [map, door], func(trial: Dictionary) -> void:
					trial["props"] = trial["props"].filter(func(prop: Dictionary) -> bool: return prop["id"] != door))
				_refuse(data, "GH.id", func(trial: Dictionary) -> void: _row(trial, door)["id"] = "GH")
		if place == 0:
			_refuse(data, map + ".hint", func(trial: Dictionary) -> void:
				trial["props"] = trial["props"].filter(func(row: Dictionary) -> bool: return not "{kick}" in str(row.get("text", ""))))
			_refuse(data, map + ".hint", func(trial: Dictionary) -> void:
				var hint: Dictionary = props_in(trial, "hint").filter(func(row: Dictionary) -> bool: return "{kick}" in row["text"])[0]
				trial["props"].append(hint.merged({"id": map + "_extra"}, true)))
		if place < 2:
			var npc: Dictionary = props_in(data, "npc")[0]
			_set_field(data, npc["id"], "role", "midboss" if npc["role"] == "artisan" else "artisan")
			_wrong_count(data, "npc", false)
			_wrong_count(data, "npc", true)
			_refuse(data, map + ".gate", func(trial: Dictionary) -> void:
				trial["props"].append(props_in(maps[2], "gate")[0].duplicate(true)))
		else:
			for needs: Array in [["fire", "climb"], ["skirt"], ["trace_g", "trace_h", "trace_i"], ["story"], ["help"],
					["help", "story", "skirt"], ["help", "story"] if hope["requires"].is_empty() else []]:
				_set_field(data, "BOSS", "requires", needs)
			var turned: Dictionary = data.duplicate(true)
			_row(turned, "BOSS")["requires"].reverse()
			expect(schema.check(turned).is_empty(), map + " 관문 조건은 적은 차례를 가리지 않는다")
			_wrong_count(data, "gate", false)
			_refuse(data, map + ".npc", func(trial: Dictionary) -> void:
				trial["props"].append(props_in(maps[0], "npc")[0].merged({"id": map + "_extra"}, true)))
		# 부탁. 있어야 할 것이 없거나, 다른 물건이거나, 다른 자리에 있으면 거부한다
		for id: String in hope["quest"]:
			if id.begins_with(map + "_"):
				_refuse(data, "%s.%s" % [map, id], func(trial: Dictionary) -> void:
					trial["props"] = trial["props"].filter(func(row: Dictionary) -> bool: return row["id"] != id))
				for item: String in ["herb", "skirt", "trace_g", "help" if id == "j_story" else "story"]:
					_set_field(data, id, "item", item)
		var finds := _finds(data, hope)
		if not finds.is_empty():  # 하나도 없으면 _lay가 실패로 적었다. 이 시험만 건너뛰고 다음 맵으로 간다
			for item: String in ["story", "help", "skirt", "trace_g", "coin"]:
				_set_field(data, finds[0]["id"], "item", item)


# 앞 스테이지 -------------------------------------------------------------------

func _old(maps: Array) -> void:
	for data: Dictionary in maps:
		var issues: PackedStringArray = schema.check(data)
		expect(issues.is_empty(), "%s 구조 통과: %s" % [data["map"], issues])
		var kick: Dictionary = data["props"].filter(func(row: Dictionary) -> bool: return row["kind"] in KICKS)[0]
		for kind: String in ["leaf", "snow"]:
			_set_field(data, kick["id"], "kind", kind)
		var loot: Dictionary = props_in(data, "loot").filter(
				func(row: Dictionary) -> bool: return row["item"] in ["gotgam", "herb", "sansam"])[0]
		for item: String in ["story", "help"]:
			_set_field(data, loot["id"], "item", item)
		for gate: Dictionary in props_in(data, "gate"):
			for needs: Array in [[], ["help", "story"]]:
				_set_field(data, "BOSS", "requires", needs)
	var issues: PackedStringArray = schema.check_stage(maps)
	expect(issues.is_empty(), "%s 묶음 통과: %s" % [maps[0]["map"], issues])


# 묶음 -----------------------------------------------------------------------

func _refuse_stage(maps: Array, part: String, what: String) -> void:
	var issues: PackedStringArray = schema.check_stage(maps)
	expect(Array(issues).any(func(line: String) -> bool: return part in line), "%s 묶음을 거부한다: %s" % [what, issues.slice(0, 3)])


func _stage() -> void:
	var g := _group("ghi")
	var j := _group("jkl")
	var m := _group("mno")
	for maps: Array in [j, m]:
		var last: String = maps[2]["map"]
		_refuse_stage(maps.slice(0, 2), "stage.%s: 맵이 없다" % last, last + " 빠진")
		_refuse_stage([maps[0], maps[0], maps[2]], "한 번씩만 있어야 한다", last + " 겹친")
	_refuse_stage([j[0], j[1], m[2]], "stage.o:", "4와 5가 섞인")
	_refuse_stage([g[0], j[1], j[2]], "stage.k:", "3과 4가 섞인")
	_refuse_stage(j + m, "stage.m:", "여섯 맵")
	# 한쪽만 이어진 출입구. 맵 하나의 검사도 걸리지만 묶음도 양쪽을 대조해야 한다
	var torn := m.duplicate(true)
	_row(torn[1], "NO")["to"] = "m"
	_refuse_stage(torn, "NO.to: n와 o의 출입구가 서로를 가리키지 않는다", "한쪽만 이어진")
	# 다른 맵의 지형을 그대로 옮긴 복제
	var copied := j.duplicate(true)
	copied[1]["walls"][0]["line"] = copied[0]["walls"][0]["line"].duplicate(true)
	_refuse_stage(copied, "복제다", "벽을 베낀")
