extends SceneTree
## Repeatable visual inspection stations. Requires the graphical Godot binary.
## See docs/qa.md. A station warp is not evidence that the route is walkable.
const PLAYER_STATIONS = """
spawn start
play 0 A01 83 288 98 264 - 0.02
play 0 A02 15 245 -10 195 - 0.05
play 0 A05 125 158 116 149 - -0.07
play 0 G -25 6 -27 -7 - 0.00
play 0 B01 -195 -115 -215 -195 - 0.05
play 0 B02 -215 -195 -160 -208 - 0.10
play 0 B03 -210 -309 -170 -390 - -0.07
play 0 C01 218 -36 260 -155 - 0.01
play 0 C04 170 -350 20 -325 - 0.06
play 0 C07 37 -330 20 -323 - 0.12
play 0 C08 125 -146 108 270 - -0.31
hang 1 K4 K4/0
hang 0 K2 K2/0
sky slant 760 370 690 920 -10 60 -105 survey
"""
const AERIAL_STATIONS = """
sky overhead 1040 -15 1350 -100 -15 0 -100 survey
sky A-top 510 45 980 167 45 0 167 survey
sky B-top 560 -190 960 -273 -190 0 -273 survey
sky C-top 610 136 970 -306 136 0 -306 survey
"""
var game
var actor
var surface
var hud
var save_dir = "user://review_%s_%s" % [OS.get_process_id(), Time.get_ticks_usec()]
var cases = AERIAL_STATIONS if OS.get_cmdline_user_args().has("aerial") else PLAYER_STATIONS
var frames = 0


func _initialize():
	if (
		DisplayServer.get_name() == "headless"
		or DirAccess.make_dir_recursive_absolute(save_dir) != OK
	):
		push_error("Use graphical Godot with a writable data directory.")
		quit(1)
		return
	print("Capture folder ", ProjectSettings.globalize_path(save_dir))
	RenderingServer.render_loop_enabled = false
	call_deferred("capture")


func save_frame(label):
	await process_frame
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false
	print(
		"PRIMS ",
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		" DRAWS ",
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	)
	var buffer = root.get_texture().get_image()
	var path = save_dir.path_join(label + ".png")
	var err = buffer.save_png(path)
	if err != OK:
		push_error("Failed to save " + path)
		quit(1)
		return
	print(
		"SAVED ",
		err,
		" ",
		path,
		" ACTOR ",
		actor.global_position,
		" CAMERA ",
		root.get_camera_3d().global_transform
	)
	frames += 1


func capture():
	var scene = load("res://main.tscn")
	game = scene.instantiate()
	game.save_path = ""
	root.add_child(game)
	current_scene = game
	actor = game.get_node("Player")
	surface = game.get_node("Terrain")
	hud = game.get_node("HUD")
	for i in range(38):
		await physics_frame
	for line in cases.split("\n", false):
		if line.begins_with("#"):
			continue
		var item = line.split(" ", false)
		if item[0] == "spawn":
			# The first draw can retain the startup clear colour on GL.
			RenderingServer.render_loop_enabled = true
			for i in 2:
				await RenderingServer.frame_post_draw
			RenderingServer.render_loop_enabled = false
			await save_frame(item[1])
			if OS.get_cmdline_user_args().has("start"):
				break
		elif item[0] == "play":
			hud.visible = item[1] == "1"
			var p = Vector3(float(item[3]), 0, float(item[4]))
			p.y = surface.height(p.x, p.z) + 0.15
			var to = Vector3(float(item[5]), p.y, float(item[6]))
			var xf = Transform3D(Basis.looking_at((to - p).normalized(), Vector3.UP, true), p)
			actor.spawn(xf)
			if item.size() > 8:
				actor.view.pitch = float(item[8])
			if item.size() > 7 and item[7] != "-":
				Input.action_press(item[7])
			RenderingServer.render_loop_enabled = false
			for i in range(45):
				await physics_frame
			await save_frame(item[2])
			if item.size() > 7 and item[7] != "-":
				Input.action_release(item[7])
		elif item[0] == "hang":
			hud.visible = item[1] == "1"
			for e in surface.ledges:
				if e.id != item[3]:
					continue
				var start
				for h in actor._holds:
					if not h.top and h.lip.distance_to(e.xf.origin) < 0.035:
						start = h
				var pos = start.lip + start.out * 1.55
				pos.y = surface.height(pos.x, pos.z)
				actor.spawn(Transform3D(Basis(Vector3.UP, atan2(-start.out.x, -start.out.z)), pos))
				# Let the previous station's arrival card and tutorial callouts finish.
				for i in range(540 if hud.visible else 40):
					await physics_frame
				Input.action_press("gaze")
				for i in range(32):
					await physics_frame
				Input.action_release("gaze")
				for i in range(12):
					await physics_frame
				Input.action_press("jump")
				for i in range(2):
					await physics_frame
				Input.action_release("jump")
				for i in range(54):
					await physics_frame
				if actor.mode != "climb":
					push_error("Missed the first grip at " + e.id)
					quit(1)
					return
				print("HOLD ", e.id, " ", actor.mode)
				await save_frame(item[2] + "-rest")
				Input.action_press("gaze")
				for i in range(42):
					await physics_frame
				await save_frame(item[2] + "-look")
				Input.action_release("gaze")
		elif item[0] == "sky":
			hud.visible = false
			var observer = Camera3D.new()
			root.add_child(observer)
			observer.projection = Camera3D.PROJECTION_ORTHOGONAL
			observer.keep_aspect = Camera3D.KEEP_HEIGHT
			observer.size = float(item[2])
			observer.far = 5000
			observer.global_position = Vector3(float(item[3]), float(item[4]), float(item[5]))
			var target = Vector3(float(item[6]), float(item[7]), float(item[8]))
			var up = (
				Vector3.FORWARD
				if target.x == observer.position.x and target.z == observer.position.z
				else Vector3.UP
			)
			observer.look_at(target, up)
			observer.current = true
			if item.size() > 9 and item[9] == "survey":
				# Use the same heightfield detail that a player sees at their feet.
				# Distant tiles omit samples across narrow paths at this altitude.
				for tile in surface.find_children("*", "MeshInstance3D", false, false):
					if tile.visibility_range_begin > 0.0:
						tile.hide()
					elif tile.visibility_range_end > 0.0:
						tile.visibility_range_end = 0.0
				var w = game.get_world_3d().environment
				if w:
					observer.environment = w.duplicate()
					observer.environment.fog_enabled = false
			await save_frame(item[1])
			observer.queue_free()
			await process_frame
	print("COMPLETE ", frames)
	quit()
