extends SceneTree
# Diagnostic shots only. Strictly exterior observer, no mutation of terrain or player.
var out := OS.get_environment("QA_OUT")
var id := OS.get_environment("QA_MAP")
var observations := {}
var cam: Camera3D
var bb := AABB()
var ratio: float


func _initialize():
	call_deferred("_start")


func view(axis: Vector3, label: String, vup := Vector3.UP) -> void:
	var d := axis.normalized()
	var target := bb.get_center()
	cam.position = target + d * (bb.size.length() + 200.0)
	cam.look_at(target, vup)
	var width := 0.0
	var height := 0.0
	for i in range(8):
		var pt := cam.to_local(bb.get_endpoint(i))
		width = maxf(width, 2.0 * absf(pt.x))
		height = maxf(height, 2.0 * absf(pt.y))
	cam.size = maxf(width / ratio, height) * 1.025
	RenderingServer.render_loop_enabled = true
	for i in range(3):
		await RenderingServer.frame_post_draw
	if root.get_camera_3d() != cam:
		push_error("QA camera overridden")
		quit(3)
		return
	var saved := root.get_texture().get_image().save_png(out + "/" + id + "-" + label + ".png")
	if saved != OK:
		push_error("Failed to save " + label)
		quit(2)
		return
	observations[label] = {
		"size": cam.size,
		"axis": str(d),
		"up": str(vup),
		"transform": str(cam.global_transform),
		"saved": saved
	}
	RenderingServer.render_loop_enabled = false


func _start():
	if (
		not out.is_absolute_path()
		or out.simplify_path().begins_with(ProjectSettings.globalize_path("res://"))
		or not id.is_valid_identifier()
		or not OS.get_environment("QA_ORTHO") == "isolated"
	):
		push_error("Use an isolated project, a local map ID and an absolute external output directory.")
		quit(2)
		return
	RenderingServer.render_loop_enabled = false
	if DirAccess.make_dir_recursive_absolute(out) != OK:
		quit(2)
		return
	if change_scene_to_file("res://maps/" + id + ".tscn") != OK:
		quit(2)
		return
	await scene_changed
	var level = current_scene
	for i in range(90):
		await physics_frame
	if not level.player or not level.snapshot().get("playable", false):
		push_error("unavailable project")
		quit(2)
		return
	var bounds: Rect2 = level.data.bounds
	var lo: float = Array(level.ground.heights).min()
	var hi: float = Array(level.ground.heights).max()
	bb = AABB(
		Vector3(bounds.position.x, lo, bounds.position.y),
		Vector3(bounds.size.x, hi - lo, bounds.size.y)
	)
	ratio = root.get_visible_rect().size.aspect()
	observations = {
		"map": id,
		"clipping_aabb": str(bb),
		"aspect": ratio,
		"change": "external orthographic observer, no HUD or distance fog, no terrain edits"
	}
	for n in level.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	cam = Camera3D.new()
	root.add_child(cam)
	cam.near = 0.25
	cam.far = 5000.0
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.current = true
	if cam.get_world_3d().environment:
		cam.environment = cam.get_world_3d().environment.duplicate()
		cam.environment.fog_enabled = false
	await view(Vector3.UP, "north", Vector3.FORWARD)
	if OS.get_environment("QA_TILT") == "yes":
		await view(Vector3(0, 1.8, 1.0), "relief")
		await view(Vector3(-0.75, 0.8, 1.0), "sides")
	# Design overlay only. A floor centreline is not a recorded walking route.
	var design := {"routes": level.data.routes, "floors": {}, "walls": {}, "links": {}, "props": {}}
	for item in level.data.floors:
		var points := []
		if item.has("pts"):
			for pt in level.ground.get_script().trace(item.pts, 1.0):
				points.append([snappedf(pt[0], 0.1), snappedf(pt[2], 0.1)])
		else:
			for pt in item.poly:
				points.append([pt[0], pt[1]])
		design.floors[item.id] = {"kind": item.kind, "points": points, "closed": item.has("poly")}
	for item in level.data.walls:
		var points := []
		for pt in item.line:
			points.append([pt[0], pt[1]])
		design.walls[item.id] = points
	for item in level.data.links:
		design.links[item.id] = [[item.from.x, item.from.z], [item.to.x, item.to.z]]
	for item in level.data.props:
		var p: Vector3 = level.anchor(item.id)
		design.props[item.id] = {"kind": item.kind, "point": [snappedf(p.x, 0.1), snappedf(p.z, 0.1)]}
	observations.design = design
	var f = FileAccess.open(out + "/" + id + "-ortho.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(observations, "\t"))
	f.close()
	print("OVER ", id, " ", bb)
	quit()
