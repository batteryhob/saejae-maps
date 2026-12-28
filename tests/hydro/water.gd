extends SceneTree
## 연 맵에서 src/geo/water.gd와 land.gd가 주는 값을 그대로 적는다. water.py가 부른다. 플레이어를 옮기지 않고 맵도 바꾸지 않는다.
##
## 첫 줄은 물 전체, 다음 줄부터 job.points의 점마다 water.at()이다.

const Water := preload("res://src/geo/water.gd")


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
	var from := Time.get_ticks_usec()
	var water := Water.of(world)
	var took := (Time.get_ticks_usec() - from) / 1000.0
	var out := FileAccess.open(path + ".out", FileAccess.WRITE)
	var book := {"ms": took, "rivers": water.rivers(), "reaches": {}, "sections": {}, "falls": water.falls(), "zones": water.zones()}
	for river: Dictionary in water.rivers():
		for id: String in river["reaches"]:
			book["reaches"][id] = water.reach(id)
			book["sections"][id] = water.sections(id)
	out.store_line(JSON.stringify(_plain(book), "", true, true))
	from = Time.get_ticks_usec()
	var rows: Array = []
	for p: Array in job.points:
		rows.append(water.at(p[0], p[1]))
	took = (Time.get_ticks_usec() - from) / 1000.0
	for row: Dictionary in rows:
		out.store_line(JSON.stringify(_plain(row), "", true, true))
	out.store_line(JSON.stringify({"points": rows.size(), "ms": took, "same": before == var_to_str(world.snapshot())}))
	out.close()
	print("WATER_DONE")
	quit()


## 벡터를 배열로 바꾼다.
static func _plain(value: Variant) -> Variant:
	if value is Vector3:
		return [value.x, value.y, value.z]
	if value is Vector2:
		return [value.x, value.y]
	if value is PackedVector2Array or value is Array:
		return Array(value).map(func(one: Variant) -> Variant: return _plain(one))
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = _plain(value[key])
		return out
	return value
