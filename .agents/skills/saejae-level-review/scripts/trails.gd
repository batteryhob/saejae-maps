extends SceneTree
## Export the designed trail centre lines, in map order, with no art or camera state.
func _initialize() -> void:
	var out := {}
	for id in "abcdefghijklmno":
		var data: Dictionary = load("res://maps/%s_data.gd" % id).DATA
		var trails := {}
		for row in data.floors:
			if row.kind != "trail":
				continue
			var points := []
			for p in row.pts:
				points.append([p[0], p[2]])
			assert(not trails.has(row.id))
			trails[row.id] = points
		out[id] = trails
	var file := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_line(JSON.stringify(out))
	file.close()
	quit()
