extends SceneTree
## QA only. Record the production reachability grid and a separate projection of main routes.
## SPACE_MAPS names the maps run.py asks for. All registered maps are required unless SPACE_INTERIM is set.

const MAIN := 16
const ROSTER := [["a", "b", "c"], ["d", "e", "f"], ["g", "h", "i"], ["j", "k", "l"], ["m", "n", "o"]]


func _initialize() -> void:
	var schema = load("res://src/schema.gd")
	if not schema.get_script_constant_map().has("STAGES"):
		push_error("Missing stage roster")
		quit(1)
		return
	var roster: Array = []
	for stage in schema.STAGES:
		roster.append(stage.maps)
	if roster.size() < 3 or roster != ROSTER.slice(0, roster.size()):
		push_error("Unexpected stage roster " + str(roster))
		quit(1)
		return
	var known := "".join(roster.map(func(maps): return "".join(maps)))
	var wanted := OS.get_environment("SPACE_MAPS")
	if wanted == "":
		wanted = known
	var strange := Array(wanted.split("")).any(func(id): return not id in known)
	if strange or (wanted != known and OS.get_environment("SPACE_INTERIM") == ""):
		push_error("Schema registers %s, asked to measure %s" % [known, wanted])
		quit(1)
		return
	for stage in roster.size():
		for id in roster[stage]:
			if not id in wanted:
				continue
			if not measure(schema, stage + 1, id):
				quit(1)
				return
			print("SPACE ", id)
	quit(0)


func measure(schema, stage: int, id: String) -> bool:
	var data = load("res://maps/" + id + "_data.gd").get_script_constant_map()["DATA"]
	var errors = schema.check(data)
	if data.map != id or not errors.is_empty():
		push_error("%s data: %s" % [id, errors])
		return false
	var ground = schema.Ground.new()
	ground.setup(data)
	var book = schema._survey(data)
	var plots = schema._plots(book)
	var field = schema._reach(book, plots, ground)
	if [field.DECLARED, field.ROCK, field.SEED, field.REACHED] != [1, 2, 4, 8]:
		push_error("Field flags changed")
		return false
	var main_lines := {}
	var main_rises := {}
	var main_ids := {}
	var route_kinds := {}
	for route in data.routes:
		route_kinds[route.kind] = route_kinds.get(route.kind, 0) + 1
		if route.kind == "main":
			var length_m := 0.0
			var walked_up := 0.0
			var climbed_up := 0.0
			var ends := []  # first and last point. _path breaks the line at each wall
			for line in schema._path(book, plots, route.via):
				if line.is_empty():
					continue
				if not ends.is_empty():
					climbed_up += maxf(line[0].y - ends[1].y, 0.0)
				for n in range(1, line.size()):
					length_m += schema._flat(line[n - 1]).distance_to(schema._flat(line[n]))
					walked_up += maxf(line[n].y - line[n - 1].y, 0.0)
				ends = [line[0] if ends.is_empty() else ends[0], line[-1]]
			main_lines[route.id] = length_m
			main_rises[route.id] = [ends[0].y, ends[1].y, walked_up, climbed_up]
			for ref in route.via:
				main_ids[ref] = true
	# Stamp only plots (floors and wall skirts). A new flag preserves DECLARED/REACHED.
	for ref in main_ids:
		for plot in plots.get(ref, []):
			schema._stamp(field, plot, MAIN)
	var floors := {}
	for row in data.floors:
		var rows = plots[row.id][0].rows
		var length_m := 0.0
		for i in range(1, rows.size()):
			var delta := Vector2(rows[i][0] - rows[i - 1][0], rows[i][2] - rows[i - 1][2])
			length_m += delta.length()
		floors[row.id] = [row.kind, length_m, main_ids.has(row.id)]
	var arenas := {}
	for a in data.arenas:
		arenas[a.id] = a.clear
	var walls := {}
	var tall := {}
	for w in data.walls:
		walls[w.id] = w.ways.size()
		tall[w.id] = schema._tallest(w.line)
	var output := {
		"id": id, "stage": stage, "title": data.title, "cell_m": ground.cell,
		"bounds_m": [data.bounds.size.x, data.bounds.size.y],
		"size": [field.wide, field.deep], "routes": route_kinds, "main_m": main_lines,
		"main_rise_m": main_rises, "wall_rise_m": tall,
		"floors": floors, "arena_radii_m": arenas, "wall_ways": walls,
		"counts": [data.floors.size(), data.arenas.size(), data.walls.size(), data.routes.size()],
	}
	var prefix := OS.get_environment("SPACE_DIR").path_join(id)
	var raw := FileAccess.open(prefix + ".bin", FileAccess.WRITE)
	raw.store_buffer(field.state)
	raw.close()
	var summary := FileAccess.open(prefix + ".json", FileAccess.WRITE)
	summary.store_line(JSON.stringify(output))
	summary.close()
	return true
