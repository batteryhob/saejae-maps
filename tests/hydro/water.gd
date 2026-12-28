extends SceneTree
## 연 맵에서 src/geo/water.gd와 land.gd가 주는 값을 그대로 적는다. water.py가 부른다. 플레이어를 옮기지 않고 맵도 바꾸지 않는다.
##
## 한 줄에 하나씩 적는다.
##   물 전체            {ms, rivers, reaches, sections, falls, zones}
##   job.points마다     water.at()
##   job.spots마다      [land.at(), 풀, 나무, 바위를 놓으면 안 되는 까닭]
##   job.rasters마다    land.raster()의 칸들. 하나는 [x, z, 가로, 세로, 간격]이다
##   걸린 시간과, 부르기 전후의 snapshot()이 같은지

const Land := preload("res://src/geo/land.gd")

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

	_clock = Time.get_ticks_usec()
	var rows: Array = job.points.map(func(p: Array) -> Dictionary: return water.at(p[0], p[1]))
	_lap("water.at")
	for row: Dictionary in rows:
		_put(out, row)

	_clock = Time.get_ticks_usec()
	rows = job.spots.map(func(p: Array) -> Array: return [land.at(p[0], p[1])])
	_lap("land.at")
	land.bars(0.0, 0.0, "tree")
	_lap("first tree")
	for n: int in job.spots.size():
		for what: String in ["low", "tree", "rock"]:
			rows[n].append(land.bars(job.spots[n][0], job.spots[n][1], what))
	_lap("land.bars")
	for row: Array in rows:
		_put(out, row)

	for area: Array in job.rasters:
		_clock = Time.get_ticks_usec()
		var bits: PackedInt32Array = land.raster(Rect2(area[0], area[1], area[2], area[3]), area[4])
		_lap("raster")
		_put(out, bits)
	_put(out, {"ms": _laps, "same": before == var_to_str(world.snapshot())})
	out.close()
	print("WATER_DONE")
	quit()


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
