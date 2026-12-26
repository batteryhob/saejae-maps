extends SceneTree
# Diagnostic only. Scan three parallel lines along the opening corridors.
const RANGES := {"a": [1,3,5], "b": [1,2,3], "c": [1,2,22]}
func _initialize():
	call_deferred("_start")


func _start():
	var field := OS.get_environment("FIELD")
	if field not in RANGES or change_scene_to_file("res://maps/%s.tscn" % field) != OK:
		quit(2)
		return
	await scene_changed
	var level = current_scene
	if not level._open:
		await level.playable
	await physics_frame
	var space: PhysicsDirectSpaceState3D = level.get_world_3d().direct_space_state
	var fox: Vector3 = level.anchor(field + "_fox1")
	var samples := 0
	var exposed := 0
	var center := 0
	var report := {}
	var floors := []
	for row in level.data.floors:
		if row.kind == "pad":
			continue
		var through := false
		for i in RANGES[field]:
			if row.id == "%s_f%d" % [field, i]:
				through = true
		if not through:
			continue
		var trace = level.ground.get_script().trace(row.pts, 1.0)
		var total := 0
		var found := 0
		var heads := 0
		var nearest := INF
		var first := []
		var last := []
		for i in range(trace.size()):
			var r = trace[i]
			var p := Vector3(r[0], r[1], r[2])
			var q = trace[i - 1 if i > 0 else 1]
			var side := Vector3(r[2] - q[2], 0.0, q[0] - r[0]).normalized()
			if i == 0:
				side = -side
			for dx in [0.0, -1.5, 1.5]:
				var foot: Vector3 = p + side * dx
				foot.y = level.ground.height(foot.x, foot.z)
				if absf(foot.y - p.y) > 1.8:
					continue
				var eye := foot + Vector3.UP * 1.6
				var gap := eye.distance_to(fox + Vector3.UP * 1.4)
				nearest = minf(nearest, gap)
				if gap > 80.0:
					continue
				total += 1
				var show := false
				for dy in [1.1, 1.4, 1.75]:
					for bias in [-0.3, 0.0, 0.3]:
						var goal := fox + Vector3(bias, dy, 0.0)
						if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, goal, 1)).is_empty():
							show = true
							break
					if show:
						break
				if show:
					found += 1
					if dx == 0:
						heads += 1
					last = [i, dx, snappedf(gap, 0.1)]
					if not first:
						first = last
		samples += total
		exposed += found
		center += heads
		report[row.id] = {
			"tested": total, "open": found, "center": heads,
			"nearest": snappedf(nearest, 0.1), "first": first, "last": last
		}
		floors.append(row.id)
	var data := {
		"map": field, "tested": samples, "open": exposed, "center": center, "paths": report
	}
	print("LANES ", JSON.stringify(data))
	quit(0 if samples > 0 and floors.size() == RANGES[field].size() else 1)
