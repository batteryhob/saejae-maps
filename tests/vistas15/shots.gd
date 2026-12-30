extends SceneTree
## Capture the actual gameplay camera. Arguments are a JSON shot list, an empty directory and map letters.
## Each row specifies a label, feet X/Z, view yaw and pitch, with optional unlock or return state.

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3:
		quit(2)
		return
	var cases: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var folder := args[1]
	DirAccess.make_dir_recursive_absolute(folder)
	var errors := 0
	for key in args[2]:
		if not cases.has(key) or change_scene_to_file("res://maps/%s.tscn" % key) != OK:
			quit(2)
			return
		await scene_changed
		var stage = current_scene
		if not stage.snapshot().playable:
			await stage.playable
		for n in 230:
			await process_frame
		var rows := []
		for row in cases[key]:
			var result = await capture(stage, key, row, folder)
			if not result.ok:
				errors += 1
			rows.append(result)
			print("CAM ", key, " ", JSON.stringify(result))
		var file := FileAccess.open(folder.path_join(key + ".json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(rows, "  ", false, true) + "\n")
		file.close()
	quit(1 if errors else 0)


func capture(stage, key: String, row: Array, folder: String) -> Dictionary:
	var player = stage.player
	var feet := Vector3(row[1], stage.ground.height(row[1], row[2]), row[2])
	var facing := deg_to_rad(float(row[3]))
	var at := Transform3D(Basis(Vector3.UP, facing), feet)
	var mode: String = row[5] if row.size() > 5 else ""
	if mode == "return":
		at = stage._arrival("BOSS")
	player.place(at)
	player.camera.pitch = deg_to_rad(float(row[4]))
	if mode == "unlock":
		var items: Array = ["f_skirt"] if key == "f" else ["g_trace", "h_trace", "i_trace"]
		for item in items:
			root.get_node("Journey").mark("taken", item)
	for n in (170 if mode == "unlock" else 45):
		await process_frame
	var cam: Camera3D = player.camera
	var snapped: Vector3 = player.global_position
	var ok: bool = player.is_on_floor() and root.get_camera_3d() == cam and Vector2(snapped.x, snapped.z).distance_to(Vector2(at.origin.x, at.origin.z)) < 0.6
	var label := key + "-" + str(row[0])
	if DisplayServer.get_name() != "headless":
		RenderingServer.force_draw(false, 1.0 / 60.0)
		var filename := folder.path_join(label + ".png")
		ok = root.get_texture().get_image().save_png(filename) == OK and ok
	var result := {"tag": label, "ok": ok, "on_floor": player.is_on_floor(),
		"feet": snapped.snappedf(0.01), "eye": cam.global_position.snappedf(0.01),
		"yaw": snappedf(rad_to_deg(player.camera.yaw), 0.01),
		"pitch": snappedf(rad_to_deg(player.camera.pitch), 0.01), "fov": cam.fov}
	var gate = stage.get_node_or_null("Props/BOSS")
	if gate:
		result["gate"] = gate.state()
		var leaf = gate.get_node_or_null("Skin/Doors/Left")
		if leaf:
			result["left"] = snappedf(leaf.rotation_degrees.y, 0.01)
	return result
