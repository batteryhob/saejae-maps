extends SceneTree
## Capture the actual gameplay camera. Arguments are a JSON shot list, an empty directory and map letters.
## An optional last argument selects game (strict integration), review (9617af8 preview) or reference.
## Each row specifies a label, feet X/Z, view yaw and pitch, with optional unlock or return state.

var mode := "game"
var models: Dictionary

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 4:
		mode = args[3]
	if args.size() not in [3, 4] or mode not in ["reference", "review", "game"]:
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
		if mode == "review":
			# The source art branch used a separate preview for the pavilion.
			# Add only its placement, preserving the game camera. Never do this in game mode.
			var scene := load("res://jeongja/placement.tscn") as PackedScene
			var site := scene.instantiate()
			stage.add_child(site)
			if not site.get("house"):
				await site.installed
		for n in 230:
			await process_frame
		if mode != "reference":
			models = installed(stage, key)
		var rows := []
		for row in cases[key]:
			if mode == "review" and row[0] != "pavilion":
				continue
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
	var action: String = row[5] if row.size() > 5 else ""
	if action == "return":
		at = stage._arrival("BOSS")
	player.place(at)
	player.camera.pitch = deg_to_rad(float(row[4]))
	if action == "unlock":
		var items: Array = ["f_skirt"] if key == "f" else ["g_trace", "h_trace", "i_trace"]
		for item in items:
			root.get_node("Journey").mark("taken", item)
	for n in (170 if action == "unlock" else 45):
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
	if mode != "reference":
		result["assets"] = models
		result["ok"] = ok and not models.values().has(false)
	var gate = stage.get_node_or_null("Props/BOSS")
	if gate:
		result["gate"] = gate.state()
		var leaf = gate.get_node_or_null("Skin/Doors/Left")
		if leaf:
			result["left"] = snappedf(leaf.rotation_degrees.y, 0.01)
	return result

# This confirms scene membership and visibility flags. Inspect the PNG for occlusion.
func has_mesh(node: Node) -> bool:
	if not node:
		return false
	if node is MeshInstance3D and node.mesh and node.is_visible_in_tree() and node.name != "Meok":
		return true
	for child in node.get_children():
		if has_mesh(child):
			return true
	return false


func installed(stage, key: String) -> Dictionary:
	var pavilions := 0
	for child in stage.get_children():
		if child.scene_file_path in ["res://jeongja/jeongja.tscn", "res://jeongja/jeongja_d.tscn"] and has_mesh(child):
			pavilions += 1
	var seen := {"pavilion": pavilions == 1, "grotto": has_mesh(stage.piece(key + "_cave").get_node_or_null("Skin/Mountainside")),
		"plinth": has_mesh(stage.piece(key + "_plinth").get_node_or_null("Skin/Seonang"))}
	for row in stage.data.props:
		if row.kind == "stone":
			seen[row.id] = has_mesh(stage.get_node_or_null("Pieces/ground/Skin/Shrines/" + row.id))
	if key in ["b", "f"]:
		seen["bridge"] = has_mesh(stage.piece(key + "_l1").get_node_or_null("Skin/Masonry"))
	if key in ["f", "i"]:
		for part in ["Tower", "Doors/Left", "Doors/Right", "Seokdeung/Left", "Seokdeung/Right"]:
			seen[part] = has_mesh(stage.get_node_or_null("Props/BOSS/Skin/" + part))
	return seen
