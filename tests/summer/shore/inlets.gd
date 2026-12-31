extends SceneTree
# Cross-check the downstream heights and the widths at the start of each drop.
const Ground = preload("res://src/geo/ground.gd")
const Wall = preload("res://src/geo/wall.gd")
const Water = preload("res://src/geo/water.gd")


func xyz(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	for k in ["g","h","i"]:
		var data: Dictionary = load("res://maps/%s_data.gd" % k).DATA
		var ground := Ground.new()
		ground.setup(data)
		var walls := {}
		for row in data.walls:
			var wall := Wall.new()
			wall.setup(row)
			walls[row.id] = wall
		var water := Water.new()
		water.setup(data, ground, walls, load("res://maps/%s_water.gd" % k).PLAN)
		var survey := {"falls":[], "reaches":{}}
		for fall in water.falls():
			survey.falls.append({"id":fall.id, "from":fall.from, "top":xyz(fall.top)})
		for river in water.rivers():
			for id in river.reaches:
				var rows := []
				for s in water.sections(id):
					rows.append({"run":s.run, "surface":s.surface, "center":xyz(s.center),
						"left":xyz(s.left), "right":xyz(s.right)})
				survey.reaches[id] = rows
		var file := FileAccess.open(out.path_join("survey-%s.json" % k), FileAccess.WRITE)
		file.store_string(JSON.stringify(survey, "", true, true))
		file.close()
	quit()
