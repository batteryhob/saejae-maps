extends SceneTree
## Inspect the fitted bridge models with the same light and camera scale, outside the terrain.
## The two images per bridge are not gameplay captures. Use shots.gd for gameplay.
func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	root.get_node("Veil").hide()
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#d8e1e4")
	camera.environment = env
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.rotation_degrees = Vector3(-39, -32, 0)
	for key in ["a", "b", "f"]:
		var link: Dictionary = load("res://maps/%s_data.gd" % key).DATA.links[0]
		var bridge = load("res://art/%s/%s_l1.tscn" % [key, key]).instantiate()
		root.add_child(bridge)
		bridge._fit(link)
		var across: Vector3 = (link.to - link.from).cross(Vector3.UP).normalized()
		var ahead: Vector3 = (link.to - link.from).slide(Vector3.UP).normalized()
		for close in [false, true]:
			var center: Vector3 = (link.from + link.to) * 0.5
			if close:
				camera.size = 3.9
				center += Vector3.DOWN * 1.5
				if key == "a":
					center -= ahead * 1.6
					center += Vector3.UP * 0.85
			else:
				camera.size = 6.7 if key == "a" else 10.1
				center += Vector3.DOWN * (1.25 if key == "a" else 4.65)
			camera.position = center + 40.0 * (across - Vector3.UP * 0.18 + ahead * 0.12)
			camera.look_at(center)
			for i in 3:
				await process_frame
			RenderingServer.force_draw(false, 1.0 / 60.0)
			var label := "detail" if close else "span"
			if root.get_texture().get_image().save_png(folder.path_join(key + "-" + label + ".png")) != OK:
				quit(1)
				return
		bridge.free()
	quit()
