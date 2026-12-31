extends SceneTree
## 연 맵에서 src/geo/water.gd와 land.gd가 주는 값을 그대로 적는다. water.py가 부른다. 플레이어를 옮기지 않고 맵도 바꾸지 않는다.
##
## 한 줄에 하나씩 적는다. job에 없는 것은 건너뛴다.
##   물 전체            {rivers, reaches, sections, falls, zones}
##   job.points마다     water.at()
##   job.spots마다      [land.at(), 풀, 나무, 바위를 놓으면 안 되는 까닭]
##   job.rasters마다    land.raster()의 칸들. 하나는 [x, z, 가로, 세로, 간격]이다
##   job.scan           물 둘레를 그 간격으로 훑은 것 {cells, wet, parts, count, jumps}. jumps는 수면이 튀는 자리다
##   job.lines          선마다 [젖은 점, 이웃한 점의 가장 큰 차이, 그 자리 x, z]. 하나는 [x0, z0, x1, z1, 간격]이다
##   job.paths          물길이 아닌 길마다 가운데가 젖는 구간 [길 id, 처음, 끝, 가장 깊은 곳]
##   job.land           물길에서 10 m 안의 점들에 선 표시와 까닭. [점의 수, 씨앗]
##   걸린 시간과, 부르기 전후의 snapshot()이 같은지

const Land := preload("res://src/geo/land.gd")
const Ground := preload("res://src/geo/ground.gd")
const WHY: PackedStringArray = ["edge", "slope", "path", "water", "arena", "kick", "prop", "wall", "solid", "brink", "sight", "ahead", "camera"]

var _clock := 0
var _laps := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	var path := OS.get_environment("WATER")
	var job: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	change_scene_to_file("res://maps/" + str(job.map) + ".tscn")
	await process_frame
	while not current_scene:
		await process_frame
	var world: Node3D = current_scene
	if not world._open:
		await world.playable
	var before: String = var_to_str(world.snapshot())
	var out := FileAccess.open(path + ".out", FileAccess.WRITE)

	_clock = Time.get_ticks_usec()
	var land := Land.of(world)
	var water: RefCounted = land.water
	_lap("of")
	var book := {"rivers": water.rivers(), "reaches": {}, "sections": {}, "falls": water.falls(), "zones": water.zones()}
	for river: Dictionary in water.rivers():
		for id: String in river["reaches"]:
			book["reaches"][id] = water.reach(id)
			book["sections"][id] = water.sections(id)
	_put(out, book)

	var points: Array = job.get("points", [])
	var spots: Array = job.get("spots", [])
	_clock = Time.get_ticks_usec()
	var rows: Array = points.map(func(p: Array) -> Dictionary: return water.at(p[0], p[1]))
	_lap("water.at")
	for row: Dictionary in rows:
		_put(out, row)

	_clock = Time.get_ticks_usec()
	rows = spots.map(func(p: Array) -> Array: return [land.at(p[0], p[1])])
	_lap("land.at")
	land.bars(0.0, 0.0, "tree")
	_lap("first tree")
	for n: int in spots.size():
		for what: String in ["low", "tree", "rock"]:
			rows[n].append(land.bars(spots[n][0], spots[n][1], what))
	_lap("land.bars")
	for row: Array in rows:
		_put(out, row)

	for area: Array in job.get("rasters", []):
		_clock = Time.get_ticks_usec()
		var bits: PackedInt32Array = land.raster(Rect2(area[0], area[1], area[2], area[3]), area[4])
		_lap("raster")
		_put(out, bits)
	if job.has("scan"):
		_clock = Time.get_ticks_usec()
		_put(out, _scan(water, book["sections"], job.scan))
		_lap("scan")
	if job.has("lines"):
		_put(out, job.lines.map(func(line: Array) -> Array: return _line(water, line)))
	if job.has("paths"):
		_put(out, _paths(water, world.data["floors"]))
	if job.has("land"):
		_put(out, _marks(land, world.data["floors"], int(job.land[0]), int(job.land[1])))
	_put(out, {"ms": _laps, "same": before == var_to_str(world.snapshot())})
	out.close()
	print("WATER_DONE")
	quit()


## 단면 둘레의 칸을 모두 묻는다. 이웃한 두 젖은 칸의 수면이 1 cm 넘게 다르면 사이를 반씩 좁혀 본다. 비탈이면 차이가 사라지고 튀는 자리면 남는다.
## parts는 젖은 칸이 이어진 덩이의 수다. 폭포도 물로 친다.
func _scan(water: RefCounted, sections: Dictionary, step: float) -> Dictionary:
	var near := {}
	for id: String in sections:
		for row: Dictionary in sections[id]:
			var mid: Vector3 = (row["left"] + row["right"]) * 0.5
			var half: Vector2 = Vector2.ONE * (row["width"] * 0.5 + 1.0)
			var low := Vector2i(((Vector2(mid.x, mid.z) - half) / step).floor())
			var high := Vector2i(((Vector2(mid.x, mid.z) + half) / step).ceil())
			for iz: int in range(low.y, high.y + 1):
				for ix: int in range(low.x, high.x + 1):
					near[Vector2i(ix, iz)] = true
	var level := {}
	var falls := {}
	for c: Vector2i in near:
		var here: Dictionary = water.at(c.x * step, c.y * step)
		if here.get("wet", false):
			level[c] = here["surface"]
			if here["kind"] == "fall":
				falls[c] = true
	var jumps: Array = []
	for c: Vector2i in level:
		for way: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			var d := c + way
			if level.has(d) and absf(level[d] - level[c]) > 0.01 and not falls.has(c) and not falls.has(d):
				var left := _narrow(water, Vector2(c) * step, Vector2(d) * step)
				if left[0] > 0.003:
					jumps.append(left)
	jumps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var parts: Array = []
	var seen := {}
	for c: Vector2i in level:
		if seen.has(c):
			continue
		var open: Array[Vector2i] = [c]
		var count := 0
		seen[c] = true
		while not open.is_empty():
			var at: Vector2i = open.pop_back()
			count += 1
			for iz: int in range(-1, 2):
				for ix: int in range(-1, 2):
					var next := at + Vector2i(ix, iz)
					if level.has(next) and not seen.has(next):
						seen[next] = true
						open.append(next)
		parts.append([count, c.x * step, c.y * step])
	parts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	return {"cells": near.size(), "wet": level.size(), "parts": parts.slice(0, 40), "count": jumps.size(), "jumps": jumps.slice(0, 2000)}


## [남은 차이, x, z, 앞 구간, 앞 run, 뒤 구간, 뒤 run]
func _narrow(water: RefCounted, a: Vector2, b: Vector2) -> Array:
	var one: Dictionary = water.at(a.x, a.y)
	var two: Dictionary = water.at(b.x, b.y)
	for k: int in 10:
		var m := (a + b) * 0.5
		var mid: Dictionary = water.at(m.x, m.y)
		if not mid.get("wet", false):
			return [0.0]
		if absf(mid["surface"] - one["surface"]) >= absf(two["surface"] - mid["surface"]):
			b = m
			two = mid
		else:
			a = m
			one = mid
	return [absf(two["surface"] - one["surface"]), a.x, a.y, one["reach"], one["run"], two["reach"], two["run"]]


func _line(water: RefCounted, line: Array) -> Array:
	var a := Vector2(line[0], line[1])
	var b := Vector2(line[2], line[3])
	var count := roundi(a.distance_to(b) / line[4])
	var out := [0, 0.0, a.x, a.y]
	var last: Variant = null
	for k: int in count + 1:
		var p := a.lerp(b, float(k) / count)
		var here: Dictionary = water.at(p.x, p.y)
		var up: Variant = here["surface"] if here.get("wet", false) and here["kind"] != "fall" else null
		if up != null:
			out[0] += 1
			if last != null and absf(up - last) > out[1]:
				out = [out[0], absf(up - last), p.x, p.y]
		last = up
	return out


func _paths(water: RefCounted, floors: Array) -> Array:
	var out: Array = []
	for row: Dictionary in floors:
		if row["kind"] in ["stream", "pad"]:
			continue
		var from := -1.0
		var last := 0.0
		var deep := 0.0
		for step: PackedFloat32Array in Ground.trace(row["pts"], 0.25):
			var here: Dictionary = water.at(step[0], step[2])
			if here.get("wet", false):
				from = step[3] if from < 0.0 else from
				last = step[3]
				deep = maxf(deep, here["depth"])
			elif from >= 0.0 and step[3] - last > 1.0:
				out.append([row["id"], from, last, deep])
				from = -1.0
				deep = 0.0
		if from >= 0.0:
			out.append([row["id"], from, last, deep])
	return out


## 점마다 정수 하나. 아래 8비트는 land.at()의 area, 그 위로 풀, 나무, 바위마다 WHY의 차례대로 까닭이 선다.
func _marks(land: RefCounted, floors: Array, count: int, seed_value: int) -> Array:
	var line := PackedVector2Array()
	for row: Dictionary in floors:
		if row["kind"] == "stream":
			for step: PackedFloat32Array in Ground.trace(row["pts"], 1.0):
				line.append(Vector2(step[0], step[2]))
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_value
	var out: Array = []
	for n: int in count:
		var p := line[dice.randi() % line.size()] + Vector2.from_angle(dice.randf() * TAU) * sqrt(dice.randf()) * 10.0
		var bits: int = land.at(p.x, p.y)["area"]
		var shift := 8
		for what: String in ["low", "tree", "rock"]:
			for why: String in land.bars(p.x, p.y, what):
				bits |= 1 << (shift + WHY.find(why))
			shift += WHY.size()
		out.append([snappedf(p.x, 0.001), snappedf(p.y, 0.001), bits])
	return out


func _lap(title: String) -> void:
	_laps[title] = _laps.get(title, 0.0) + (Time.get_ticks_usec() - _clock) / 1000.0
	_clock = Time.get_ticks_usec()


func _put(out: FileAccess, value: Variant) -> void:
	out.store_line(JSON.stringify(_plain(value), "", true, true))


## 벡터를 배열로 바꾼다. INF는 JSON에 없어 빈 값으로 적는다.
static func _plain(value: Variant) -> Variant:
	if value is Vector3:
		return [value.x, value.y, value.z]
	if value is Vector2:
		return [value.x, value.y]
	if value is float and is_inf(value):
		return null
	if value is PackedVector2Array or value is PackedInt32Array or value is PackedStringArray or value is Array:
		return Array(value).map(func(one: Variant) -> Variant: return _plain(one))
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = _plain(value[key])
		return out
	return value
