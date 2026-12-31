extends SceneTree
## Inspect the actual layer-1 terrain from the middle of a proposed pavilion deck.
## godot --headless --path PLAIN --script /absolute/path/panorama.gd -- SITES.json OUT [abcdefghijklmno]
## Use an art-free copy without pavilion bodies. Compare the selected headings with the full game camera.
## Yaw 0 looks north (-Z), +90 west. No-hit rays are not evidence of distant terrain.

const ACTOR := preload("res://src/player/player.gd")
const DECK := 0.76  # jeongja/body.gd FLOOR, in local metres before scaling
const STEP := 2
const FAN := 60  # a central sector of the 16:9 player view
const PITCH_MIN := -32
const PITCH_MAX := 20
const MID := 60.0  # depth bands from tests/viewpoints/vista.gd
const FAR := 140.0
const MAPS := "abcdefghijklmno"


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or args.size() > 3 or FileAccess.file_exists("res://jeongja/body.gd"):
		push_error("Use an art-free project and pass SITES.json OUT [maps].")
		quit(2)
		return
	var sites = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var keys := args[2] if args.size() == 3 else MAPS
	if not sites is Dictionary or keys.is_empty() or DirAccess.make_dir_recursive_absolute(args[1]) != OK:
		push_error("Invalid sites, map list or output directory")
		quit(2)
		return
	for key in keys:
		var pose: Array = sites.get(key, {}).get("pose", [])
		if key not in MAPS or pose.size() != 5 or pose[4] <= 0.0:
			push_error("No valid pose for " + key)
			quit(2)
			return
		if change_scene_to_file("res://maps/%s.tscn" % key) != OK:
			quit(3)
			return
		await scene_changed
		var stage = current_scene
		if not stage.snapshot().playable:
			await stage.playable
		await physics_frame
		var eye := Vector3(pose[0], pose[1] + DECK * pose[4] + ACTOR.EYE, pose[2])
		var bounds: Rect2 = stage.data.bounds
		if not bounds.has_point(Vector2(eye.x, eye.z)):
			push_error("Site outside " + key)
			quit(3)
			return
		var space: PhysicsDirectSpaceState3D = stage.get_world_3d().direct_space_state
		var columns := sweep(space, eye, bounds.size.length() * 2.0)
		var best := best_fan(columns)
		var result := {
			"map": key, "pose": pose, "eye": [eye.x, eye.y, eye.z],
			"ground_m": stage.ground.height(eye.x, eye.z),
			"step_deg": STEP, "pitch_min_deg": PITCH_MIN, "pitch_max_deg": PITCH_MAX,
			"open_horizon_deg": span(columns, "open"), "visible_60m_deg": span(columns, "mid"),
			"visible_140m_deg": span(columns, "far"), "valley_deg": span(columns, "valley"),
			"best": best, "columns": columns,
		}
		var file := FileAccess.open(args[1].path_join(key + ".json"), FileAccess.WRITE)
		if not file:
			quit(4)
			return
		file.store_line(JSON.stringify(result))
		file.close()
		print("PANORAMA ", key, " yaw ", best.yaw_deg, " horizon/mid/far/valley ",
				[result.open_horizon_deg, result.visible_60m_deg, result.visible_140m_deg, result.valley_deg],
				" depth/up/down ", [best.depth_m, best.rise_m, best.drop_m], " mid+ % ", best.terrain_60m_pct)
	quit()


func sweep(space: PhysicsDirectSpaceState3D, eye: Vector3, reach: float) -> Array:
	var columns := []
	var ray := PhysicsRayQueryParameters3D.create(eye, Vector3.ZERO, 1)
	for yaw in range(0, 360, STEP):
		var flat := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(yaw))
		var row := {"yaw": wrapi(yaw, -180, 180), "open": 0, "mid": 0, "far": 0,
			"valley": 0, "sky": 0, "depth": 0.0, "rise": 0.0, "drop": 0.0}
		for pitch in range(PITCH_MIN, PITCH_MAX + 1, STEP):
			var angle := deg_to_rad(pitch)
			ray.to = eye + (flat * cos(angle) + Vector3.UP * sin(angle)) * reach
			var hit := space.intersect_ray(ray)
			if hit.is_empty():
				row.sky += 1
				if pitch == 0:
					row.open = 1
				continue
			var offset: Vector3 = hit.position - eye
			var depth := Vector2(offset.x, offset.z).length()
			row.depth = maxf(row.depth, depth)
			row.rise = maxf(row.rise, offset.y)
			row.drop = maxf(row.drop, -offset.y)
			if depth >= MID:
				row.mid += 1
				if pitch == 0:
					row.open = 1
				if pitch <= -STEP:
					row.valley += 1
				if depth >= FAR:
					row.far += 1
		columns.append(row)
	return columns


# Longest uninterrupted sector. Wrap at north and count each heading only once.
func span(columns: Array, field: String) -> int:
	var longest := 0
	var width := 0
	for i in columns.size() * 2:
		width = width + STEP if columns[i % columns.size()][field] > 0 else 0
		longest = maxi(longest, width)
	return mini(longest, 360)


# Pick a capture direction by actual hits beyond 60 m. Break ties with hits beyond 140 m.
func best_fan(columns: Array) -> Dictionary:
	var best := {}
	var count := roundi(float(FAN) / STEP)
	var samples := count * (1 + roundi(float(PITCH_MAX - PITCH_MIN) / STEP))
	for start in columns.size():
		var mid := 0
		var far := 0
		var rise := 0.0
		var drop := 0.0
		var depth := 0.0
		for i in count:
			var row: Dictionary = columns[(start + i) % columns.size()]
			mid += row.mid
			far += row.far
			rise = maxf(rise, row.rise)
			drop = maxf(drop, row.drop)
			depth = maxf(depth, row.depth)
		if best.is_empty() or mid > best.mid or (mid == best.mid and far > best.far):
			best = {"yaw_deg": wrapi(start * STEP + roundi((FAN - STEP) * 0.5), -180, 180),
				"fan_deg": FAN, "mid": mid, "far": far, "samples": samples,
				"terrain_60m_pct": snappedf(100.0 * mid / samples, 0.1),
				"depth_m": snappedf(depth, 0.1), "rise_m": snappedf(rise, 0.1), "drop_m": snappedf(drop, 0.1)}
	return best
