extends "transit.gd"
## Passive greybox QA. Check the three moving ellipsoids' centers and axis
## extremes against world collision from the active game camera at each tick.
## Clear samples are possible sightlines. Player, reeds and fog can still
## obscure them on screen. "clear" ignores framing, "framed" requires it.

var fields := {}
var tail: Node3D
var probes := PackedVector3Array()
var query := PhysicsRayQueryParameters3D.new()


func _initialize() -> void:
	# Headless Godot starts with a square viewport even with --resolution.
	if DisplayServer.get_name() == "headless":
		root.set_deferred("size", Vector2i(1280, 720))
	super()


func _setup_tail(fox: Node3D) -> void:
	tail = fox.get_node("Skin").get("tail")
	if not tail or tail.get_child_count() != 3:
		_fail("expected blockout fox tail")
		return
	probes.clear()
	for part: MeshInstance3D in tail.get_children():
		var box := part.get_aabb()
		for axis in [Vector3.ZERO, Vector3.UP, Vector3.DOWN, Vector3.LEFT,
				Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			probes.append(part.transform * (box.get_center() + box.size * axis * 0.5))
	query.collision_mask = 1


func _pulse(actions: Dictionary, allow_cross := false) -> void:
	await super(actions, allow_cross)
	if not config.get("tail", false) or failure or paused or not last_frame.has("pos") or journey.get("traveling"):
		return
	var foxes: Array = world.call("props_of", "fox")
	if foxes.size() != 1:
		_fail("expected one fox")
		return
	var fox: Node3D = foxes[0]
	if fox.call("state") != "hidden":
		return
	if not is_instance_valid(tail):
		_setup_tail(fox)
		if failure:
			return
	var cam := root.get_camera_3d()
	if not cam or not tail.is_visible_in_tree():
		_fail("missing camera or hidden-state tail")
		return
	var space := cam.get_world_3d().direct_space_state
	if not fields.has(scene_id):
		fields[scene_id] = {"aspect": root.get_visible_rect().size.aspect(),
			"ticks": 0, "nearest_m": INF, "clear": 0, "framed": 0, "focus": 0}
	var result: Dictionary = fields[scene_id]
	result.ticks += 1
	var distance := actor.global_position.distance_to(fox.global_position)
	result.nearest_m = minf(distance, result.nearest_m)
	query.from = cam.global_position
	var clear := false
	var framed := false
	for point in probes:
		query.to = tail.to_global(point)
		if space.intersect_ray(query).is_empty():
			clear = true
			if cam.is_position_in_frustum(query.to):
				framed = true
				break
	for key in ["clear", "framed", "focus"]:
		if key == "clear" and not clear or key == "framed" and not framed:
			continue
		if key == "focus" and last_frame.focus != str(fox.name):
			continue
		if result[key] == 0:
			result["first_" + key] = {"tick": tick, "step": step, "distance_m": distance,
				"player": last_frame.pos, "camera": _xyz(cam.global_position)}
		result[key] += 1


func _finish() -> void:
	if not config.get("tail", false):
		super()
		return
	var file := FileAccess.open(out.path_join("tail.json"), FileAccess.WRITE)
	if file:
		file.store_line(JSON.stringify(fields, "  "))
		file.close()
	else:
		_fail("cannot write tail.json")
	super()
