extends "probe.gd"
## 다섯 스테이지의 저장. 파일이 따로이고, 섞이거나 어긋난 저장은 없는 것으로 다루며, 멀쩡한 것은 그대로 되살아난다.

const STAGES := {1: "abc", 2: "def", 3: "ghi", 4: "jkl", 5: "mno"}
const ERRANDS := {4: ["j_story", "l_help"], 5: []}
const KINDS := {"taken": "loot", "found": "fox", "met": "npc", "hinted": "hint"}  # 기록 → 그 id로 놓인 물건

var saved := {}  # 스테이지 → 저장한 글


func _test() -> void:
	# 다른 사람의 저장을 덮지 않도록, 실행기가 만든 빈 프로필에서만 돈다
	if OS.get_environment("HIGHPASS_PROFILE") != OS.get_user_data_dir() or not DirAccess.get_files_at("user://").is_empty() \
			and Array(DirAccess.get_files_at("user://")).any(func(file: String) -> bool: return file.begins_with("s")):
		expect(false, "빈 임시 프로필에서만 돌린다: %s" % OS.get_user_data_dir())
		return
	expect(journey.STAGES.size() == 5, "스테이지 다섯")
	for stage: int in STAGES:
		expect("".join(PackedStringArray(journey.STAGES.get(stage, []))) == STAGES[stage], "%d스테이지의 맵 차례" % stage)
		for map in STAGES[stage]:
			expect(journey.stage_of(map) == stage, "%s는 %d스테이지다" % [map, stage])
	for stage: int in STAGES:
		for map in STAGES[stage]:
			_save(stage, map)
	for stage: int in [4, 5]:
		_damage(stage)


func _path(stage: int) -> String:
	return "user://s%d.json" % stage


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _first(map: String, kind: String) -> String:
	return props_in(data_of(map), kind)[0]["id"]


## 그 맵에서 돌을 들고, 여우를 찾고, 부탁을 채우고 기도한다. 다른 스테이지의 파일은 한 글자도 바뀌지 않아야 한다.
func _save(stage: int, map: String) -> void:
	journey.begin("a" if stage != 1 else "d")  # 다른 스테이지를 거쳐 빈 진행으로 온다
	journey.begin(map)
	journey.arrive(data_of(map)["default_entry"])
	var clean: Dictionary = journey.snapshot()
	expect(clean["stage"] == stage and clean["stones"].is_empty() and clean["marks"]["taken"].is_empty()
			and journey.revealed(map).is_empty(), map + "에 남의 진행이 새지 않는다")
	journey.lift(_first(map, "stone"))
	journey.mark("found", _first(map, "fox"))
	journey.reveal(map, PackedInt32Array([10, 391]))
	for id: String in ERRANDS.get(stage, []):
		journey.mark("taken", id)
	journey.pray(_first(map, "prayer"))
	var text := FileAccess.get_file_as_string(_path(stage))
	var raw: Variant = JSON.parse_string(text)
	expect(journey.has_save() and raw is Dictionary, map + "에서 저장된다")
	expect(raw["map"] == map and raw["prayer"] == _first(map, "prayer"), map + " 저장한 자리")
	expect(raw["stones"] == {_first(map, "stone"): {"at": "carried"}}, map + " 든 돌")
	expect(raw["marks"]["taken"] == ERRANDS.get(stage, []), map + " 부탁")
	expect(raw["fog"].keys().size() == 3 and raw["fog"][map].size() == 2, map + " 안개")
	expect(not FileAccess.file_exists(_path(stage) + ".tmp"), map + " 임시 파일을 남기지 않는다")
	for other: int in saved:
		if other != stage:
			expect(FileAccess.get_file_as_string(_path(other)) == saved[other], "%s의 기도가 %d스테이지 저장을 건드리지 않는다" % [map, other])
			_write(_path(stage), saved[other])
			expect(not journey.has_save(), "%d스테이지 저장을 %d스테이지로 읽지 않는다" % [other, stage])
			_write(_path(stage), text)
	saved[stage] = text
	# 이름을 바꾸지 못한 임시 파일은 다 쓴 것이라도 저장이 아니다
	DirAccess.rename_absolute(_path(stage), _path(stage) + ".tmp")
	expect(not journey.has_save(), map + " 임시 파일만 있으면 읽지 않는다")
	DirAccess.rename_absolute(_path(stage) + ".tmp", _path(stage))
	expect(journey.has_save(), map + " 정식 파일은 읽는다")


## 하나씩 망가뜨린 저장. 원본은 받고 망가진 것은 모두 없는 것으로 다룬다.
func _damage(stage: int) -> void:
	var good: String = saved[stage]
	var maps: String = STAGES[stage]
	journey.begin(maps[0])
	journey.arrive("start")
	var stone := _first(maps[0], "stone")
	var near: Vector3 = data_of(maps[1])["props"][0]["pos"]
	var ground := {"at": "ground", "map": maps[1], "pos": [near.x, near.y, near.z]}
	expect(journey.stage == stage and journey.has_save(), "%d 원본을 읽는다" % stage)
	var fine := {
		"다른 맵에 놓은 돌": func(raw: Dictionary) -> void: raw["stones"] = {stone: ground},
		"쌓은 돌 셋과 든 돌": func(raw: Dictionary) -> void:
			raw["stones"] = {}
			for map in maps:
				for row: Dictionary in props_in(data_of(map), "stone"):
					raw["stones"][row["id"]] = {"at": "plinth" if raw["stones"].size() < 3 else "carried"},
		"지금 맵의 모든 배움과 활동": func(raw: Dictionary) -> void:
			raw["marks"]["lesson"] = ["climb", "fire"]
			for key: String in KINDS:
				raw["marks"][key] = []
				for map in maps:
					raw["marks"][key].append_array(props_in(data_of(map), KINDS[key]).map(func(row: Dictionary) -> String: return row["id"])),
	}
	for title: String in fine:
		_write(_path(stage), _changed(good, fine[title]))
		expect(journey.has_save(), "%d %s: 받는다" % [stage, title])
	var other: String = "m" if stage == 4 else "j"
	var bad := {
		"다른 스테이지의 맵": func(raw: Dictionary) -> void: raw["map"] = other,
		"다른 스테이지의 기도굴": func(raw: Dictionary) -> void: raw["prayer"] = other + "_prayer",
		"없는 기도굴": func(raw: Dictionary) -> void: raw["prayer"] = maps[2] + "_nowhere",
		"기도굴이 아닌 것": func(raw: Dictionary) -> void: raw["prayer"] = _first(maps[2], "stone"),
		"다른 스테이지의 돌": func(raw: Dictionary) -> void: raw["stones"] = {_first(other, "stone"): {"at": "carried"}},
		"없는 돌": func(raw: Dictionary) -> void: raw["stones"] = {maps[0] + "_stone9": {"at": "carried"}},
		"두 손의 돌": func(raw: Dictionary) -> void:
			raw["stones"] = {stone: {"at": "carried"}, _first(maps[1], "stone"): {"at": "carried"}},
		"다른 스테이지에 놓은 돌": func(raw: Dictionary) -> void: raw["stones"] = {stone: ground.merged({"map": other}, true)},
		"자리 없는 돌": func(raw: Dictionary) -> void: raw["stones"] = {stone: {"at": "ground", "map": maps[1]}},
		"다른 스테이지의 부탁": func(raw: Dictionary) -> void: raw["marks"]["taken"].append(other + "_story"),
		"앞 스테이지의 흔적": func(raw: Dictionary) -> void: raw["marks"]["taken"].append("g_trace"),
		"다른 스테이지의 안개": func(raw: Dictionary) -> void: raw["fog"][other] = [1],
		"없는 맵의 안개": func(raw: Dictionary) -> void: raw["fog"]["zz"] = [1],
		"빠진 맵의 안개": func(raw: Dictionary) -> void: raw["fog"].erase(maps[2]),
		"없는 배움": func(raw: Dictionary) -> void: raw["marks"]["lesson"].append("someday"),
		"다른 기록의 id": func(raw: Dictionary) -> void: raw["marks"]["met"].append(_first(maps[0], "fox")),
		"빠진 기록": func(raw: Dictionary) -> void: raw["marks"].erase("taken"),
		"모르는 기록": func(raw: Dictionary) -> void: raw["marks"]["extra"] = [],
		"다른 버전": func(raw: Dictionary) -> void: raw["v"] = 2,
	}
	for key: String in KINDS:
		bad["없앤 id가 남은 " + key] = func(raw: Dictionary) -> void: raw["marks"][key].append(maps[0] + "_removed")
	for title: String in bad:
		_write(_path(stage), _changed(good, bad[title]))
		expect(not journey.has_save(), "%d %s: 거부한다" % [stage, title])
	_write(_path(stage), good.left(good.length() >> 1))
	expect(not journey.has_save(), "%d 잘린 저장: 거부한다" % stage)
	_write(_path(stage), good)
	expect(journey.has_save(), "%d 되돌린 원본을 읽는다" % stage)


static func _changed(text: String, change: Callable) -> String:
	var raw: Dictionary = JSON.parse_string(text)
	change.call(raw)
	return JSON.stringify(raw)
