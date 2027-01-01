extends SceneTree
## Capture the actual gameplay camera. Arguments are a JSON shot list, an empty directory and map letters.
## An optional last argument selects game (strict integration), review (9617af8 preview) or reference.
## Each row specifies a label, feet X/Z, view yaw and pitch, then an optional initial Y (stacked floors) or gate action.

const ORIGINAL_SITES := "abcdefghi"  # 9617af8 preview cameras only
const GATE_ITEMS := {"f": ["f_skirt"], "i": ["g_trace", "h_trace", "i_trace"], "l": ["l_help", "j_story"]}

var mode := "game"
var models: Dictionary
var sites: Dictionary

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
	if mode == "game":
		sites = JSON.parse_string(FileAccess.get_file_as_string("res://jeongja/sites.json"))
	var folder := args[1]
	DirAccess.make_dir_recursive_absolute(folder)
	var errors := 0
	for key in args[2]:
		if mode == "review" and key not in ORIGINAL_SITES:
			push_error("No 9617af8 pavilion preview for map " + key)
			quit(2)
			return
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
	# At an overhang the terrain height may be the plunge pool far below the path.
	var elevated := row.size() > 5 and (row[5] is float or row[5] is int)
	if elevated:
		feet.y = row[5]
	var facing := deg_to_rad(float(row[3]))
	var at := Transform3D(Basis(Vector3.UP, facing), feet)
	var action: String = row[5] if row.size() > 5 and not elevated else ""
	if action == "return":
		at = stage._arrival("BOSS")
	player.place(at)
	player.camera.pitch = deg_to_rad(float(row[4]))
	if action == "unlock" and key == "c":
		root.get_node("Journey").mark("lesson", "climb")
	elif action == "unlock":
		for item in GATE_ITEMS[key]:
			root.get_node("Journey").mark("taken", item)
	for n in (170 if action == "unlock" or key == "o" else 45):
		await process_frame
	var cam: Camera3D = player.camera
	var snapped: Vector3 = player.global_position
	var ok: bool = player.is_on_floor() and root.get_camera_3d() == cam and Vector2(snapped.x, snapped.z).distance_to(Vector2(at.origin.x, at.origin.z)) < 0.6
	if elevated:
		ok = ok and absf(snapped.y - feet.y) < 0.8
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
		if key == "c" and mode == "game":
			var sheet: MeshInstance3D = gate.get_node("Skin/Veils").get_child(0)
			result["mist"] = sheet.material_override.get_shader_parameter("opening")
		var leaf = gate.get_node_or_null("Skin/Doors/Left")
		if leaf:
			result["left"] = snappedf(leaf.rotation_degrees.y, 0.01)
	return result

# This confirms scene membership and visibility flags. Inspect the PNG for occlusion.
func has_mesh(node: Node) -> bool:
	if not node:
		return false
	if node is MeshInstance3D and node.mesh and node.is_visible_in_tree() and node.name not in [&"Meok", &"GroundWear"]:
		return true
	for child in node.get_children():
		if has_mesh(child):
			return true
	return false


func installed(stage, key: String) -> Dictionary:
	var houses: Array[Node] = []
	for child in stage.get_children():
		if child.scene_file_path in ["res://jeongja/jeongja.tscn", "res://jeongja/jeongja_d.tscn"]:
			houses.append(child)
	var seen := {}
	var body: Node = stage.piece("annex")
	if mode == "review":
		seen["pavilion"] = houses.size() == 1 and has_mesh(houses[0])
	elif ResourceLoader.exists("res://pieces/%s/annex.tscn" % key):
		seen["pavilion"] = sites.has(key) and ResourceLoader.exists("res://art/%s/annex.tscn" % key) \
			and body is StaticBody3D and body.get("key") == key and houses.size() == 1 \
			and houses[0].get("body") == body and has_mesh(houses[0])
	else:
		seen["pavilion_absent"] = not ResourceLoader.exists("res://art/%s/annex.tscn" % key) \
			and body == null and houses.is_empty()
	seen["grotto"] = has_mesh(stage.get_node_or_null("Pieces/%s_cave/Skin/Mountainside" % key))
	seen["plinth"] = has_mesh(stage.get_node_or_null("Props/%s_plinth/Skin/Seonang" % key))
	for row in stage.data.props:
		if row.kind == "stone":
			seen[row.id] = has_mesh(stage.get_node_or_null("Pieces/ground/Skin/Shrines/" + row.id))
	if mode == "game" and key == "k":
		for link in ["k_l1", "k_l2"]:
			for part in ["Deck", "Posts", "Ropes", "Sill", "Piers"]:
				seen[link + "/" + part] = has_mesh(stage.get_node_or_null("Pieces/%s/Skin/Span/%s" % [link, part]))
	if key in ["b", "f"] or (mode == "game" and key == "a"):
		var bridge: Node = stage.piece(key + "_l1").get_node_or_null("Skin")
		seen["bridge"] = bridge != null and has_mesh(bridge.get_node_or_null("Masonry"))
		if mode == "game" and bridge:
			var count := 0
			for stone: MeshInstance3D in bridge.find_children("Stone", "MeshInstance3D", true, false):
				if has_mesh(stone) and stone.get_parent().scene_file_path == "res://seokdeung/lantern.glb":
					count += 1
			seen["bridge_lamps"] = count
			seen["bridge_lamps_present"] = count == 4
			# 건물별 재질이 실제 골짜기의 눈 정보를 받는지 GL에서 읽는다. 머리 없는 렌더러에는 읽을 이미지가 없다.
			if DisplayServer.get_name() != "headless":
				var frost: float = preload("res://art/shared/season/grove.gd").FROST[key]
				for part: String in ["Masonry/Arch", "Masonry/Deck"] + (["Toes/Stones"] if key != "a" else []):
					var mesh := bridge.get_node_or_null(part) as MeshInstance3D
					var coat := mesh.get_surface_override_material(0) as ShaderMaterial if mesh else null
					var vale := coat.get_shader_parameter("vale") as Texture2D if coat else null
					var field := vale.get_image() if vale else null
					seen["climate/" + part] = field != null and absf(field.get_pixel(0, 0).b - frost) < 0.001
	if key == "c" and mode == "game":
		seen["ilju"] = has_mesh(stage.get_node_or_null("Props/BOSS/Skin/Tower/Posts")) \
			and has_mesh(stage.get_node_or_null("Props/BOSS/Skin/Tower/Giwa"))
	if key in GATE_ITEMS or (key == "o" and mode == "game"):
		var skin: Node = stage.get_node_or_null("Props/BOSS/Skin")
		for part in ["Tower", "Doors/Left", "Doors/Right"]:
			seen[part] = has_mesh(stage.get_node_or_null("Props/BOSS/Skin/" + part))
		var lamps := 0
		if skin:
			for stone: MeshInstance3D in skin.find_children("Stone", "MeshInstance3D", true, false):
				if stone.mesh and stone.is_visible_in_tree() and stone.mesh.get_surface_count() > 0:
					seen[str(skin.get_path_to(stone.get_parent()))] = true
					lamps += 1
		if mode == "game":
			seen["gate"] = skin != null and skin.scene_file_path == "res://art/%s/BOSS.tscn" % key
			seen["signboard"] = has_mesh(skin.get_node_or_null("Tower/Signboard")) if skin else false
			seen["lantern_count"] = lamps
			seen["lanterns"] = lamps == 6
		elif lamps != 2:
			seen["lanterns"] = false
	return seen
