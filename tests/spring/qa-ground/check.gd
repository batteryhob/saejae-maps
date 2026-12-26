extends SceneTree

func _initialize():
	call_deferred("go")


func go():
	var field = OS.get_environment("FIELD")
	var report = FileAccess.open(OS.get_environment("REPORT"), FileAccess.WRITE)
	var data = load("res://maps/" + field + "_data.gd").get_script_constant_map()["DATA"]
	var schema = load("res://src/schema.gd")
	var errs = schema.check(data)
	var summary = {
		"id": field, "map": data.get("map"), "stage": OS.get_environment("STAGE"),
		"schema": errs, "ok": false, "segments": [], "built": null
	}
	if data.get("map") == field and errs.is_empty():
		var g = load("res://src/geo/ground.gd").new()
		g.setup(data)
		var issues = schema.check_built(data, g)
		summary.built = issues
		summary.ok = issues.is_empty()
		summary.walls = {}
		for row in data.walls:
			summary.walls[row.id] = row.ways.size()
		summary.links = []
		summary.props = {}
		summary.main_ends = []
		for row in data.links:
			summary.links.append(row.id)
		for row in data.props:
			summary.props[row.id] = row.kind
		summary.ground = [g.size.x, g.size.y]
		summary.bounds = str(data.bounds)
		summary.routes = {}
		for route in data.routes:
			summary.routes[route.id] = route.via
			if route.kind == "main" and route.via[-1] not in summary.main_ends:
				summary.main_ends.append(route.via[-1])
		for row in data.floors:
			var metrics = {"id": row.id, "kind": row.kind, "max_grade": 0.0, "max_grid_grade": 0.0, "length": 0.0}
			if row.has("pts"):
				var pts = g.get_script().trace(row.pts, 1.0)
				var last = null
				var last_y = 0.0
				for q in pts:
					var v = Vector3(q[0], q[1], q[2])
					var y = g.height(v.x, v.z)
					if last != null:
						var d = v - last
						var x = Vector2(d.x, d.z).length()
						metrics.length += d.length()
						var slope = rad_to_deg(atan2(abs(d.y), x))
						var grade = rad_to_deg(atan2(abs(y-last_y), x))
						if slope > metrics.max_grade:
							metrics.max_grade = slope
							metrics.authored_at = str(v)
						if grade > metrics.max_grid_grade:
							metrics.max_grid_grade = grade
							metrics.grid_at = str(v)
					last = v
					last_y = y
			summary.segments.append(metrics)
		if summary.ok:
			summary.diagnostics = schema.report(data, g)
	report.store_line(JSON.stringify(summary))
	report.close()
	print("QA_DONE ", field, " ok=", summary.ok, " schema=", errs, " built=", summary.built)
	quit(0 if summary.ok else 1)
