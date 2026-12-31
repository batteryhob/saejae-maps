extends SceneTree
## 물 계획(maps/<맵>_water.gd)과 걷는 자리가 어긋나는지 실제 지면에서 25 cm 간격으로 견준다. 맵과 게임을 바꾸지 않는다.
## 실패: 계획에 빠진 stream 바닥, 여울로 적지 않았는데 길의 가운데가 젖는 자리, 물이 든 전투터와 물건 자리.
## 길의 가장자리만 젖는 자리는 실패가 아니라 숫자로 알린다.
## godot --headless --path . --script res://tests/preart-spring/dry.gd -- d f
const Ground := preload("res://src/geo/ground.gd")
const Wall := preload("res://src/geo/wall.gd")
const Water := preload("res://src/geo/water.gd")
const STEP := 0.25


func _initialize() -> void:
	var bad := 0
	for field: String in OS.get_cmdline_user_args():
		bad += _check(field)
	print("DRY_DONE ", bad)
	quit(int(bad > 0))


func _check(field: String) -> int:
	var data: Dictionary = load("res://maps/%s_data.gd" % field).DATA
	var plan: Dictionary = load("res://maps/%s_water.gd" % field).PLAN
	var ground := Ground.new()
	ground.setup(data)
	var walls := {}
	for row: Dictionary in data["walls"]:
		walls[row["id"]] = Wall.new()
		walls[row["id"]].setup(row)
	var water := Water.new()
	water.setup(data, ground, walls, plan)
	var bad: Array[String] = []
	var edge := {}
	var points := 0
	var planned: Array = plan["flows"].keys() + plan["pools"].map(func(p: Dictionary) -> String: return p["id"])
	for row: Dictionary in data["floors"]:
		if row["kind"] == "stream":
			if not row["id"] in planned:
				bad.append("%s: 물길인데 계획에 없다" % row["id"])
			continue
		if row["kind"] == "pad":
			continue
		var spans := _spans(water, row["id"])
		var line := Ground.trace(row["pts"], STEP)
		for n: int in line.size():
			var spot := line[n]
			var way := Vector2(line[mini(n + 1, line.size() - 1)][0] - line[maxi(n - 1, 0)][0], line[mini(n + 1, line.size() - 1)][2] - line[maxi(n - 1, 0)][2]).normalized()
			var side := -spot[5]
			while side <= spot[4]:
				var p := Vector2(spot[0], spot[2]) + Vector2(way.y, -way.x) * side
				var here := water.at(p.x, p.y)
				points += 1
				if here.get("wet", false) and not _in_ford(here, spans):
					edge[row["id"]] = maxf(edge.get(row["id"], 0.0), here["depth"])
				side += STEP
			var mid := water.at(spot[0], spot[2])
			if mid.get("wet", false) and not _in_ford(mid, spans):
				bad.append("%s: 여울이 아닌 (%.1f, %.1f)에서 길 가운데가 %.1f cm 잠긴다" % [row["id"], spot[0], spot[2], mid["depth"] * 100.0])
	for row: Dictionary in data["arenas"]:
		var r := 0.0
		while r <= row["clear"]:
			for a: int in 72:
				bad.append_array(_soaked(water, row["id"], Vector2(row["center"].x, row["center"].z) + Vector2.from_angle(a * TAU / 72.0) * r))
			r += STEP
	for row: Dictionary in data["props"]:
		if row["pos"] is Vector3:
			bad.append_array(_soaked(water, row["id"], Vector2(row["pos"].x, row["pos"].z)))
	var worst := edge.keys().map(func(id: String) -> String: return "%s %.1f" % [id, edge[id] * 100.0])
	print("DRY %s 표본 %d, 어긋남 %d, 여울 %d, 가장자리만 젖는 길(cm) %s" % [field, points, bad.size(), water.zones("ford").size(), worst])
	for text: String in bad.slice(0, 12):
		print("  ", text)
	return bad.size()


## 길이 건너는 여울의 [구간, 처음, 끝]. 양 끝을 1 m 늘려 물가의 비스듬한 접근을 포함한다.
func _spans(water: RefCounted, path: String) -> Array:
	var out := []
	for ford: Dictionary in water.zones("ford"):
		if ford["path"] == path:
			for part: Dictionary in ford["parts"]:
				out.append([part["reach"], part["from"] - 1.0, part["to"] + 1.0])
	return out


func _in_ford(here: Dictionary, spans: Array) -> bool:
	return spans.any(func(s: Array) -> bool: return s[0] == here["reach"] and here["run"] >= s[1] and here["run"] <= s[2])


func _soaked(water: RefCounted, id: String, p: Vector2) -> Array[String]:
	var here: Dictionary = water.at(p.x, p.y)
	if here.get("wet", false):
		return ["%s: (%.1f, %.1f)가 %.1f cm 잠긴다" % [id, p.x, p.y, here["depth"] * 100.0]]
	return []
