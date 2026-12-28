extends SceneTree
## Adapted from the map handoff tests/spring/qa-eye/sight.gd and
## tests/reaudit/camera_sweep.gd. Run externally so the project stays clean.
## The observer checks physical sight and framing, not pixels behind leaves.

const DT := 1.0 / 60.0
const STEPS := 46
var level
var cam: Camera3D
var world: PhysicsDirectSpaceState3D

func _initialize():
	_start.call_deferred()

func _start():
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		quit(2)
		return
	var id := args[0]
	if change_scene_to_file("res://maps/" + id + ".tscn") != OK:
		quit(2)
		return
	await scene_changed
	level = current_scene
	if not level.snapshot().get("playable", false):
		await level.playable
	for i in 90:
		await physics_frame
	if not level.player or not level.snapshot().get("playable", false):
		push_error("Missing playable map " + id)
		quit(2)
		return
	world = level.get_world_3d().direct_space_state
	cam = load("res://src/player/camera.gd").new()
	root.add_child(cam)
	cam.current = true
	var records := []
	var mismatches := 0
	for beat in level.data.beats:
		for role in ["see", "hide"]:
			for target in beat[role]:
				var row := observe(beat, role, target)
				records.append(row)
				if not row.matched:
					mismatches += 1
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	if not f:
		push_error("Cannot write camera report")
		quit(2)
		return
	f.store_string(JSON.stringify({
		"observer_only": true, "id": id, "records": records, "mismatches": mismatches
	}, "\t"))
	f.close()
	print("SIGHT ", id, " total=", records.size(), " mismatches=", mismatches)
	# Let the comparison tool identify any regressed targets by name.
	quit()

func vec(v: Vector3):
	return [v.x, v.y, v.z]

func ray_info(p: Vector3, q: Vector3) -> Dictionary:
	var r := world.intersect_ray(PhysicsRayQueryParameters3D.create(p, q, 1))
	var d := p.distance_to(q)
	if r.is_empty():
		return {"clear": true, "gap": 0.0, "d": d}
	var n: Node = r.collider
	var tag := ""
	while n:
		if n.has_meta(&"id"):
			tag = n.get_meta(&"id")
			break
		n = n.get_parent()
	var gap := q.distance_to(r.position)
	return {"clear": gap <= 3.0, "d": d, "gap": gap, "collider": tag, "pos": vec(r.position)}

func observe(beat: Dictionary, role: String, target: String) -> Dictionary:
	var p: Vector3 = beat.pos
	var q: Vector3 = level.anchor(target) + Vector3.UP
	var chest := p + Vector3.UP * 1.25
	var r := ray_info(p + Vector3.UP * 1.6, q)
	var heading := atan2(p.x - q.x, p.z - q.z)
	cam.snap(heading, chest)
	var img := ray_info(cam.global_position, q)
	var in_frame := cam.is_position_in_frustum(q)
	var row := {
		"label": beat.id + "-" + target, "desired": role,
		"from": vec(p), "to": vec(q), "contract": r,
		"matched": (role == "see") == r.clear, "observer": img,
		"yaw": rad_to_deg(heading), "camera_pos": vec(cam.global_position),
		"in_frame": in_frame
	}
	if role == "see" and not (in_frame and img.clear):
		row["vertical"] = vertical(chest, heading, q)
	return row

func vertical(chest: Vector3, yaw: float, q: Vector3) -> Dictionary:
	var result := {}
	for action: StringName in [&"look_up", &"look_down"]:
		cam.snap(yaw, chest)
		var first := -1
		var longest := 0
		var chain := 0
		var pitch := 0.0
		Input.action_press(action)
		for tick: int in range(1, STEPS + 1):
			cam.look(DT)
			cam.follow(DT, chest, Vector3.ZERO, false)
			if cam.is_position_in_frustum(q) and ray_info(cam.global_position, q).clear:
				chain += 1
				longest = maxi(chain, longest)
				if first < 0:
					first = tick
					pitch = rad_to_deg(cam.pitch)
			else:
				chain = 0
		Input.action_release(action)
		result[action] = {
			"first_tick": first, "first_pitch_deg": pitch if first >= 0 else null,
			"longest": longest
		}
	return result
