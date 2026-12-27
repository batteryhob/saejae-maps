extends SceneTree
## 맵 몇 장만 골라 구조 검사와 지면 검사를 돌리고, 높이 격자와 보행 표시를 파일로 남긴다. 장면은 열지 않는다.
## 보행 표시는 tests/reaudit/space/grid.gd와 같은 규칙이다.

const MAIN := 16


func _initialize() -> void:
	var out := OS.get_environment("RW_OUT")
	var schema = load("res://src/schema.gd")
	var bad := 0
	for id in OS.get_environment("RW_MAPS").split(",", false):
		bad += _survey(schema, id, out)
	quit(1 if bad > 0 else 0)


func _survey(schema, id: String, out: String) -> int:
	var data = load("res://maps/" + id + "_data.gd").get_script_constant_map()["DATA"]
	var errors: PackedStringArray = schema.check(data)
	for line in errors:
		print("CHECK ", line)
	if not errors.is_empty():
		return 1
	var ground = schema.Ground.new()
	ground.setup(data)
	var built: PackedStringArray = schema.check_built(data, ground)
	for line in built:
		print("BUILT ", line)
	for line in schema.report(data, ground):
		print("REPORT ", line)
	var book = schema._survey(data)
	var plots = schema._plots(book)
	var field = schema._reach(book, plots, ground)
	var main_ids := {}
	var used := {}
	for route in data.routes:
		for ref in route.via:
			used[ref] = true
			if route.kind == "main":
				main_ids[ref] = true
	for ref in main_ids:
		for plot in plots.get(ref, []):
			schema._stamp(field, plot, MAIN)
	var floors := {}
	for row in data.floors:
		var rows := []
		for p in plots[row.id][0].rows:
			rows.append(Array(p))
		var steps := []
		if row.has("pts"):
			for p in schema.Ground.trace(row.pts, 1.0):  # 패드 입력 계획의 from, to가 재는 길이
				steps.append([p[0], p[1], p[2], p[3]])
		floors[row.id] = {"kind": row.kind, "rows": rows, "poly": row.get("poly", []), "y": row.get("y", 0.0),
			"main": main_ids.has(row.id), "used": used.has(row.id), "trace": steps}
	var walls := {}
	for row in data.walls:
		var relief := []
		for r in row.relief:
			if r.kind in ["cone", "fan"]:
				relief.append([r.id, r.u, r.y])
		walls[row.id] = {"line": row.line, "apron": row.apron, "main": main_ids.has(row.id), "relief": relief}
	var props := {}
	for row in data.props:
		var pos = row.pos
		if pos is String:
			props[row.id] = {"kind": row.kind, "on": pos}
		else:
			props[row.id] = {"kind": row.kind, "pos": [pos.x, pos.y, pos.z]}
	var arenas := {}
	for row in data.arenas:
		arenas[row.id] = {"pos": [row.center.x, row.center.y, row.center.z], "clear": row.clear}
	var beats := {}
	for row in data.beats:
		beats[row.id] = [row.pos.x, row.pos.y, row.pos.z]
	var ridges := {}
	for row in data.ridges:
		ridges[row.id] = row.pts
	var links := {}
	for row in data.links:
		links[row.id] = [[row.from.x, row.from.y, row.from.z], [row.to.x, row.to.y, row.to.z], row.w]
	var solids := {}
	for row in data.solids:
		solids[row.id] = {"kind": row.kind, "size": [row.size.x, row.size.y, row.size.z], "at": row.at}
	var info := {"id": id, "title": data.title, "bounds": [data.bounds.position.x, data.bounds.position.y,
		data.bounds.size.x, data.bounds.size.y], "size": [ground.size.x, ground.size.y], "cell": ground.cell,
		"floors": floors, "walls": walls, "props": props, "arenas": arenas, "beats": beats, "ridges": ridges,
		"links": links, "solids": solids}
	var f := FileAccess.open(out.path_join(id + ".heights"), FileAccess.WRITE)
	f.store_buffer(ground.heights.to_byte_array())
	f.close()
	f = FileAccess.open(out.path_join(id + ".state"), FileAccess.WRITE)
	f.store_buffer(field.state)
	f.close()
	f = FileAccess.open(out.path_join(id + ".json"), FileAccess.WRITE)
	f.store_line(JSON.stringify(info))
	f.close()
	print("DONE ", id)
	return 1 if not built.is_empty() else 0
