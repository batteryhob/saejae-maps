extends SceneTree
## Stationary viewpoints, never an input replay. The camera, character, world collision
## and arm retraction are the game's. Place the actor once per view and let it settle.
var level
var field := OS.get_environment("FIELD")
var dest := OS.get_environment("DEST")
var render := DisplayServer.get_name() != "headless"
var results := []


func _initialize():
	call_deferred("_start")


func _fail(message: String):
	push_error(message)
	quit(2)


func _start():
	var cases = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("CASES")))
	if field not in OS.get_environment("EYE_MAPS").split(",") or not cases is Array or cases.is_empty() or not dest.is_absolute_path():
		_fail("Set FIELD, absolute DEST and CASES (list of views).")
		return
	if DirAccess.make_dir_recursive_absolute(dest) != OK:
		_fail("Cannot create " + dest)
		return
	RenderingServer.render_loop_enabled = false
	if not render:
		root.size = Vector2i(1280, 720)
	if change_scene_to_file("res://maps/" + field + ".tscn") != OK:
		_fail("Cannot open map")
		return
	await scene_changed
	level = current_scene
	if not level._open:
		await level.playable
	# Disable only automatic portal transitions. Let the title fade before the first shot.
	for portal in level.props_of("portal"):
		portal.collision_layer = 0
	for i in 235:
		await process_frame
	var seen := {}
	for row in cases:
		if not row is Dictionary or not row.has_all(["id", "x", "z", "yaw_deg"]) or not str(row.id).is_valid_filename() or seen.has(row.id):
			_fail("Expected unique id and x, z, yaw_deg")
			return
		seen[row.id] = true
		if not await _observe(row):
			_fail("View failed: " + str(row.id))
			return
	var file := FileAccess.open(dest.path_join(field + "-views.json"), FileAccess.WRITE)
	if not file:
		_fail("Cannot save result")
		return
	file.store_line(JSON.stringify(results, "  ", false, false))
	file.close()
	quit()


func _observe(row: Dictionary) -> bool:
	var start := Vector3(row.x, row.get("y", level.ground.height(row.x, row.z)), row.z)
	var player = level.player
	player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(row.yaw_deg)), start))
	var cam = player.camera
	cam.pitch = clampf(deg_to_rad(row.get("pitch_deg", -8.0)), cam.PITCH_DOWN, cam.PITCH_UP)
	for i in 72:
		await process_frame
	if cam != root.get_camera_3d():
		return false
	var foot: Vector3 = player.global_position
	var record := {
		"id": row.id, "field": field, "requested": _xyz(start), "player": _xyz(foot),
		"drift_m": foot.distance_to(start), "on_floor": player.is_on_floor(),
		"aspect": root.get_visible_rect().size.aspect(), "camera": _xyz(cam.global_position), "yaw_deg": rad_to_deg(cam.yaw),
		"pitch_deg": rad_to_deg(cam.global_rotation.x), "fov": cam.fov, "targets": []
	}
	for spec in row.get("targets", []):
		var target := _measure(cam, spec)
		if target.is_empty():
			return false
		record.targets.append(target)
	if render and row.get("shot", true):
		RenderingServer.force_draw(false, 0.0)
		var img := root.get_texture().get_image()
		if not img or img.is_empty() or img.save_png(dest.path_join(row.id + ".png")) != OK:
			return false
	print("VIEW ", JSON.stringify(record))
	results.append(record)
	return true


func _xyz(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _measure(cam: Camera3D, spec) -> Dictionary:
	if spec is String:
		spec = {"id": spec}
	if spec is Array:
		spec = {"xyz": spec}
	var q: Vector3
	if spec.has("xyz"):
		var coords: Array = spec.xyz
		if coords.size() != 3:
			return {}
		q = Vector3(coords[0], coords[1], coords[2])
	elif spec.has("id") and level._lists.get(spec.id, "") in ["props", "walls", "relief", "floors", "arenas", "solids", "links"]:
		q = level.anchor(spec.id)
	else:
		push_error("Unsupported target: " + str(spec))
		return {}
	q.y += spec.get("dy", 0.0 if spec.has("xyz") else 1.0)
	var eye := cam.global_position
	var query := PhysicsRayQueryParameters3D.create(eye, q, 1)
	var hit: Dictionary = level.get_world_3d().direct_space_state.intersect_ray(query)
	var d := eye.distance_to(q)
	var record := {
		"id": spec.get("id", str(q)), "xyz": _xyz(q), "distance_m": d,
		"in_frame": cam.is_position_in_frustum(q), "clear": hit.is_empty(),
		"gap_m": 0.0 if hit.is_empty() else q.distance_to(hit.position)
	}
	if not cam.is_position_behind(q):
		var uv := cam.unproject_position(q) / cam.get_viewport().get_visible_rect().size
		record.uv = [uv.x, uv.y]
	if not hit.is_empty():
		record.hit = _xyz(hit.position)
		var node: Node = hit.collider
		while node:
			if node.has_meta("id"):
				record.collider = node.get_meta("id")
				break
			node = node.get_parent()
	return record
