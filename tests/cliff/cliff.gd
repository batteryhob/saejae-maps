extends "transit.gd"
## Passive view + geometry sample. The shared input driver owns the entire traversal.

var next_image := ""
var wall_id := ""
var surveyed := {}
var last_map := ""
var point := Vector2.ZERO
var section_m := 0.0
var hero_count := {}


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		root.set_deferred("size", Vector2i(1280, 720))
	super()


func _next_boundary() -> void:
	await process_frame


func _note(event: String, data: Variant) -> void:
	super(event, data)
	if event == "climb":
		var action: Dictionary = config.steps[step].steps[data.step]
		if data.step_tick == int(action.ticks) and action.has("frame_id"):
			next_image = action.frame_id


func _dispatch(c: Dictionary) -> void:
	await super(c)
	if not failure and c.has("frame_id"):
		wall_id = c.wall
		_observe(c.frame_id)
		wall_id = ""


func _climb(c: Dictionary) -> void:
	wall_id = c.wall
	await super(c)
	if not failure:
		_observe(wall_id + "_top")
	wall_id = ""


func _pulse(actions: Dictionary, allow_cross := false) -> void:
	await super(actions, allow_cross)
	if failure or not last_frame.has("pos") or journey.traveling:
		return
	if not scene_id in surveyed:
		_survey()
	if last_frame.state == "ground":
		_section()
	else:
		last_map = ""
	if wall_id and last_frame.state in ["climb", "mantle"]:
		_watch_player()
	if next_image:
		_observe(next_image)
		next_image = ""


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	return world.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(a, b, 1)
	)


func _survey() -> void:
	surveyed[scene_id] = true
	var shape := CapsuleShape3D.new()
	shape.height = actor.HEIGHT
	shape.radius = actor.RADIUS
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.collision_mask = 1
	clearance.shape = shape
	var space := world.get_world_3d().direct_space_state
	for wall in world.data.walls:
		var tall := 0.0
		for p in wall.line:
			tall = maxf(tall, p[3] - p[2])
		var perches := {}
		for r in wall.relief:
			if not r.kind in ["cone", "fan"]:
				continue
			var loc: Vector3 = world.anchor(r.id)
			var hit := _ray(loc + 0.4 * Vector3.UP, loc - 0.4 * Vector3.UP)
			var row := {"kind": r.kind, "stand": _xyz(loc), "support": false, "clear": false}
			if hit:
				row.gap = hit.position.y - loc.y
				row.slope_deg = rad_to_deg(Vector3.UP.angle_to(hit.normal))
				row.support = absf(row.gap) <= 0.1 and row.slope_deg <= 40.1
				clearance.transform = Transform3D(Basis.IDENTITY, hit.position + Vector3.UP * (0.5 * shape.height + 0.09))
				row.clear = space.intersect_shape(clearance, 1).is_empty()
			perches[r.id] = row
		_note("wall_geometry", {"id": wall.id, "max_profile_m": tall, "perches": perches})


func _section() -> void:
	var p := _xz(actor.global_position)
	if scene_id != last_map:
		point = p
		last_map = scene_id
		section_m = 0.0
		return
	var diff := p - point
	point = p
	section_m += diff.length()
	if section_m < 5.0 or diff.is_zero_approx():
		return
	section_m -= 5.0
	var right := Vector2(-diff.y, diff.x).normalized()
	var y: float = world.ground.height(p.x, p.y)
	var section := []
	for sign_x in [-1, 1]:
		var rise := 0.0
		for i in range(1, 61):
			var q: Vector2 = p + right * i * sign_x
			rise = maxf(rise, world.ground.height(q.x, q.y) - y)
		section.append(rise)
	_note("section", {"pos": _xyz(actor.global_position), "sides_m": section, "right": [right.x, right.y]})


func _watch_player() -> void:
	var cam := root.get_camera_3d()
	var chest: Vector3 = actor.global_position + Vector3.UP * actor.CHEST
	if not hero_count.has(wall_id):
		hero_count[wall_id] = {"ticks": 0, "outside": 0, "blocked": 0, "max_delta_m": 0.0,
			"min_distance_m": INF}
	var row: Dictionary = hero_count[wall_id]
	row.ticks += 1
	row.min_distance_m = minf(row.min_distance_m, cam.global_position.distance_to(chest))
	if not cam.is_position_in_frustum(chest):
		row.outside += 1
	if _ray(cam.global_position, chest):
		row.blocked += 1
	if row.has("prev") and row.prev_tick == tick - 1:
		row.max_delta_m = maxf(row.max_delta_m, cam.global_position.distance_to(row.prev))
	row.prev = cam.global_position
	row.prev_tick = tick


func _observe(label: String) -> void:
	if not label.is_valid_identifier() or root.size != Vector2i(1280, 720):
		_fail("bad capture label or viewport for " + label)
		return
	var cam := root.get_camera_3d()
	var base := actor.global_position
	var in_view := {}
	var spans := {}
	for wall in world.data.walls:
		if wall.id != wall_id:
			continue
		var geo = world.walls[wall.id]
		for r in wall.relief:
			if not r.kind in ["cone", "fan"] or r.y <= base.y:
				continue
			var count := 0
			var lo := Vector2(root.size)
			var hi := Vector2.ZERO
			for dx in [-0.6, -0.3, 0.0, 0.3, 0.6]:
				for depth in [0.1, 0.3, 0.5]:
					var target: Vector3 = geo.point(r.u + dx*r.half, r.y - depth*r.root)
					if not cam.is_position_in_frustum(target):
						continue
					var hit := _ray(cam.global_position, target + cam.global_position.direction_to(target) * 0.1)
					if hit and target.distance_to(hit.position) < 0.05:
						count += 1
						var pixel := cam.unproject_position(target)
						lo = lo.min(pixel)
						hi = hi.max(pixel)
			if count:
				in_view[r.id] = count
				spans[r.id] = [roundi(lo.x), roundi(lo.y), roundi(hi.x), roundi(hi.y)]
	var rec := {"name": label, "player": _xyz(base), "state": last_frame.state,
		"camera": _xyz(cam.global_position), "pitch_deg": rad_to_deg(asin(-cam.global_basis.z.y)),
		"requested_pitch_deg": last_frame.cam_pitch, "yaw_deg": last_frame.cam_yaw,
		"fov": cam.fov, "wall": wall_id, "visible": in_view, "sample_rect_px": spans}
	if label.ends_with("_top") and hero_count.has(wall_id):
		var tally: Dictionary = hero_count[wall_id].duplicate()
		tally.erase("prev")
		tally.erase("prev_tick")
		rec["chest"] = tally
	_note("observation", rec)
	if DisplayServer.get_name() != "headless":
		RenderingServer.force_draw(false, 0.0)
		var img := root.get_texture().get_image()
		if not img or img.is_empty() or img.save_png(out.path_join(label + ".png")) != OK:
			_fail("failed to capture " + label)
