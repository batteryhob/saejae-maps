extends SceneTree
# Diagnostic only. Replicate docs/contracts.md section 4 with physical rays.
# A second, separate observer instantiates the game's real camera at the beat facing
# the target, collision-retracted, stationary. No player or map state changes.
# This is not a recording of an incoming player or a substitute for one.
var out := OS.get_environment("QA_OUT")
var id := OS.get_environment("QA_MAP")
var level
var cam: Camera3D
var world: PhysicsDirectSpaceState3D
var records := []
var mismatches := 0


func _initialize():
	call_deferred("_start")


func trace(p: Vector3, q: Vector3):
	return world.intersect_ray(PhysicsRayQueryParameters3D.create(p, q, 1))


func vec(v: Vector3):
	return [v.x, v.y, v.z]


func ray_info(p: Vector3, q: Vector3) -> Dictionary:
	var r: Dictionary = trace(p, q)
	var d := p.distance_to(q)
	if r.is_empty():
		return {"clear": true, "gap": 0.0, "d": d}
	var n: Node = r.collider
	var tag: String = ""
	while n:
		if n.has_meta(&"id"):
			tag = n.get_meta(&"id")
			break
		n = n.get_parent()
	var gap := q.distance_to(r.position)
	return {"clear": gap <= 3.0, "d": d, "gap": gap, "collider": tag, "pos": vec(r.position)}


func observe(beat: Dictionary, role: String, target: String):
	var p: Vector3 = beat.pos
	var q: Vector3 = level.anchor(target) + Vector3.UP
	var r: Dictionary = ray_info(p + Vector3.UP * 1.6, q)
	var expected: bool = role == "see"
	var heading: float = atan2(p.x - q.x, p.z - q.z)
	cam.snap(heading, p + Vector3.UP * 1.25)
	var img := ray_info(cam.global_position, q)
	var in_frame := cam.is_position_in_frustum(q)
	var label: String = beat.id + "-" + target
	var ok: bool = expected == r.clear
	var hit: Dictionary = trace(p + Vector3.UP * 1.6, p - Vector3.UP * 4.0)
	var row: Dictionary = {
		"label": label,
		"beat": beat.id,
		"why": beat.why,
		"target": target,
		"from": vec(p),
		"to": vec(q),
		"desired": role,
		"contract": r,
		"matched": ok,
		"observer": img,
		"yaw": rad_to_deg(heading),
		"camera_pos": vec(cam.global_position),
		"in_frame": in_frame,
		"floor_offset": null if hit.is_empty() else hit.position.y - p.y
	}
	if not ok:
		mismatches += 1
	print(
		"SIGHT ",
		label,
		" ",
		role,
		" eye clear=",
		r.clear,
		" obscured_by=",
		r.get("collider", ""),
		" margin=",
		snappedf(r.gap, 0.01),
		" observer_in_frame=",
		in_frame,
		" observer_clear=",
		img.clear
	)
	records.append(row)


func _start():
	if out.is_empty() or not id in ["a", "b", "c","d","e","f"]:
		quit(2)
		return
	RenderingServer.render_loop_enabled = false
	root.set_deferred("size", Vector2i(1280,720))
	DirAccess.make_dir_recursive_absolute(out)
	if change_scene_to_file("res://maps/" + id + ".tscn") != OK:
		quit(2)
		return
	await scene_changed
	level = current_scene
	for i in range(90):
		await physics_frame
	if not level.player or not level.snapshot().get("playable", false):
		push_error("unavailable project")
		quit(2)
		return
	if level.data.map != id or get_root().get_node("Journey").stage != int(OS.get_environment("STAGE")):
		push_error("Unexpected map or stage")
		quit(3)
		return
	world = level.get_world_3d().direct_space_state
	cam = load("res://src/player/camera.gd").new()
	root.add_child(cam)
	cam.current = true
	for beat in level.data.beats:
		for role in ["see", "hide"]:
			for target in beat[role]:
				await observe(beat, role, target)
	var f = FileAccess.open(out + "/" + id + "-sight.json", FileAccess.WRITE)
	f.store_string(
		JSON.stringify(
			{"observer_only": true, "id": id, "records": records, "mismatches": mismatches}, "\t"
		)
	)
	f.close()
	print("SIGHT total=", records.size(), " mismatches=", mismatches)
	quit(1 if mismatches > 0 else 0)
