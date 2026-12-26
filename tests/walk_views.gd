extends "transit.gd"
## Capture a real gameplay view only after an input step marked "shot".
## No changes to camera, movement, game clock or saved state.

func _next_boundary() -> void:
	await process_frame


func _dispatch(c: Dictionary) -> void:
	await super(c)
	if failure or not c.has("shot"):
		return
	var label: String = c.shot
	var only := OS.get_environment("QA_SHOTS")
	if only and label not in only.split(","):
		return
	var cam := root.get_camera_3d()
	if not cam or not last_frame.has("pos") or not label.is_valid_identifier():
		_fail("invalid capture " + label)
		return
	RenderingServer.force_draw(false, 0.0)
	var img := root.get_texture().get_image()
	if img == null or img.is_empty() or img.save_png(out.path_join(label + ".png")) != OK:
		_fail("capture failed " + label)
		return
	_note("shot", {"name": label, "distance_m": travel_m, "frame": last_frame,
		"camera": _xyz(cam.global_position), "fov": cam.fov})
