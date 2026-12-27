extends SceneTree
# Diagnostic, externally placed camera. No player traversal. Keep the terrain,
# static props and projection but hide HUD and player to isolate geometry.
const Probe = preload("probe.gd")


func _initialize():
	call_deferred("_start")


func _start():
	var file = OS.get_environment("VISION_CONFIG")
	var args = JSON.parse_string(FileAccess.get_file_as_string(file))
	var field: String = args.field
	if change_scene_to_file("res://maps/" + field + ".tscn") != OK:
		push_error("Cannot load fixed reference "+field)
		quit(2)
		return
	await scene_changed
	var level = current_scene
	if not level._open:
		await level.playable
	for i in 235:
		await process_frame
	level.get_node("Hud").visible = false
	level.player.visible = false
	var camera := Camera3D.new()
	level.add_child(camera)
	camera.make_current()
	var canopy := []
	var blockout: Script = load("res://src/view/blockout.gd")
	var crown_shader: String = blockout.get_script_constant_map().get("CROWN","")
	for mesh: MeshInstance3D in level.get_node("Pieces").find_children("*", "MeshInstance3D", true, false):
		if mesh.material_override is ShaderMaterial and mesh.is_visible_in_tree():
			var shader: Shader = mesh.material_override.shader
			if shader and crown_shader != "" and shader.code == crown_shader:
				canopy.append(mesh)
	var report := []
	for row: Dictionary in args.views:
		if row.full:
			continue
		var axes: Array = row.basis
		camera.global_transform = Transform3D(Basis(Probe.from_array(axes[0]), Probe.from_array(axes[1]),
			Probe.from_array(axes[2])), Probe.from_array(row.origin))
		camera.fov = row.fov
		camera.near = row.near
		camera.far = row.far
		camera.force_update_transform()
		await process_frame
		await process_frame
		if root.get_camera_3d() != camera or not Probe.render_view(root, args.out.path_join(row.label+".png")):
			push_error("Invalid diagnostic frame")
			quit(2)
			return
		var data = Probe.observe(level,camera,args.targets)
		data["label"] = row.label
		data["field"] = field
		data["crown_meshes"] = canopy.size()
		if args.ablate and canopy.size() > 0:
			for mesh in canopy:
				mesh.hide()
			await process_frame
			if not Probe.render_view(root, args.out.path_join(row.label+"-bare.png")):
				push_error("Diagnostic bare crown frame unavailable")
				quit(2)
				return
			for mesh in canopy:
				mesh.show()
			await process_frame
		report.append(data)
	var f := FileAccess.open(args.out.path_join("fixed.json"), FileAccess.WRITE)
	f.store_line(JSON.stringify(report))
	f.close()
	quit()
