extends SceneTree
## Enter from the adjoining path or shelf, walk to the deck and back without teleporting.
## Arguments: deck headings JSON, output folder, map letters, optional GL reference folder.
## When given references, also check each building against the recorded camera rays.
## A 3D display captures the player view as well as running the same movement test.
const Probe = preload("buildings_sight.gd")
const Body = preload("res://jeongja/body.gd")
# Trail centres, landings and broad pads in the corresponding maps/*_data.gd.
const ENTRY := {
	"a": [-147.8,20.2], "b": [-19.4,-287.3], "c": [22.0,-453.0],
	"d": [-15.6,-163.1], "e": [32.4,-116.4], "f": [66,-103],
	"g": [59,-128], "h": [81,-133], "i": [-53.5,-73.9],
	"j": [-30,-122], "k": [-7,-212], "l": [-68.85,-6],
	"m": [108,-72], "n": [22.5,36.8], "o": [102.6,9.4],
}


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [3,4]:
		quit(2)
		return
	var headings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var folder := args[1]
	DirAccess.make_dir_recursive_absolute(folder)
	var errors := 0
	var refs := Probe.load_references(args[3]) if args.size() == 4 else {}
	if args.size() == 4 and refs.is_empty():
		quit(2)
		return
	var sites: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Body.SITES))
	for key in args[2]:
		if key not in ENTRY or change_scene_to_file("res://maps/%s.tscn" % key) != OK:
			quit(2)
			return
		await scene_changed
		var stage = current_scene
		if not stage.snapshot().playable:
			await stage.playable
		await physics_frame
		if not refs.is_empty():
			var sight := Probe.inspect(stage, refs)
			var output := FileAccess.open(folder.path_join(key + "-sight.json"), FileAccess.WRITE)
			output.store_line(JSON.stringify(sight))
			output.close()
			print("SIGHT ", key, " ", sight.pairs, " missing=", sight.missing, " review=", sight.candidates)
			if not sight.missing.is_empty():
				errors += 1
		var body := stage.piece("annex") as Body
		if key not in sites and not body:
			print("DECK ", key, " absent")
			continue
		if not body or key not in headings or key not in sites or body.key != key or not body.has_node("Skin"):
			push_error("Missing pavilion " + key)
			quit(3)
			return
		var player: CharacterBody3D = stage.player
		var start := Vector3(ENTRY[key][0], 0, ENTRY[key][1])
		start.y = stage.ground.height(start.x, start.z)
		var deck := body.global_position + Vector3.UP * Body.FLOOR * body.size
		var apron := body.global_position + body.global_basis.z * 4.65
		var way := (deck - start).slide(Vector3.UP).normalized()
		player.place(Transform3D(Basis.looking_at(way), start))
		player.camera.pitch = 0.0
		for i in 100:
			await physics_frame
		var stats := {"key":key, "ticks":0, "wall":0, "air":0, "start":player.global_position,
				"site":body.global_position, "heading":headings[key], "reached":0}
		var ok := player.is_on_floor() and player.global_position.distance_to(start) < 0.65
		if DisplayServer.get_name() != "headless":
			ok = shoot(folder, key + "-path") and ok
		for point: Vector3 in [apron, deck, apron, start]:
			if not await walk(player, point, stats):
				ok = false
				break
			stats.reached += 1
			if stats.reached == 2:
				stats.deck = player.global_position
				ok = absf(player.global_position.y - deck.y) < 0.06 and ok
				player.camera.yaw = deg_to_rad(float(headings[key]))
				player.camera.pitch = deg_to_rad(-9.0)
				for i in 40:
					await physics_frame
				stats.camera = player.camera.global_position
				ok = (root.get_camera_3d() == player.camera and player.is_on_floor()) and ok
				if DisplayServer.get_name() != "headless":
					ok = shoot(folder, key + "-view") and ok
					# Optional second view. Walk toward the rail in the same camera direction.
					var toward := Vector3.FORWARD.rotated(Vector3.UP, player.camera.yaw)
					if not await walk(player, deck + toward * 1.39, stats):
						ok = false
					player.camera.yaw = deg_to_rad(float(headings[key]))
					player.camera.pitch = deg_to_rad(-13.0)
					for i in 40:
						await physics_frame
					stats.rail = player.global_position
					stats.rail_camera = player.camera.global_position
					ok = shoot(folder, key + "-rail") and ok
					if not await walk(player, deck, stats):
						ok = false
		stats.finish = player.global_position
		stats.ok = ok and stats.wall == 0 and stats.air == 0 and stats.reached == 4
		if not stats.ok:
			errors += 1
		print("DECK ", JSON.stringify(stats))
		var file := FileAccess.open(folder.path_join(key + ".json"), FileAccess.WRITE)
		file.store_line(JSON.stringify(stats, "  "))
		file.close()
	quit(1 if errors else 0)


func shoot(folder: String, label: String) -> bool:
	RenderingServer.force_draw(false, 1.0/60)
	return root.get_texture().get_image().save_png(folder.path_join(label + ".png")) == OK


func walk(player: CharacterBody3D, point: Vector3, stats: Dictionary) -> bool:
	var count := ceili((point - player.global_position).slide(Vector3.UP).length() * 22) + 35
	for i in count:
		var offset := (point - player.global_position).slide(Vector3.UP)
		if offset.length() <= 0.26:
			break
		player.camera.yaw = atan2(-offset.x, -offset.z)
		Input.action_press("move_forward")
		await physics_frame
		stats.ticks += 1
		stats.wall += int(player.is_on_wall())
		stats.air += int(not player.is_on_floor())
	Input.action_release("move_forward")
	for i in 12:
		await physics_frame
	return (point - player.global_position).slide(Vector3.UP).length() < 0.38
