extends "tail_sight.gd"
var seen := 0

func _next_boundary() -> void:
	await process_frame

func _pulse(actions: Dictionary, allow_cross := false) -> void:
	await super(actions, allow_cross)
	if failure or not fields.has(scene_id) or fields[scene_id].framed == seen:
		return
	seen = fields[scene_id].framed
	var cam := root.get_camera_3d()
	var bounds := Rect2(cam.unproject_position(tail.global_position), Vector2.ZERO)
	for p in probes:
		bounds = bounds.expand(cam.unproject_position(tail.to_global(p)))
	print("EXPOSED ", seen, " tick ", tick, " box ", bounds)
	if seen not in [1,9,17,20,int(OS.get_environment("LAST_FRAMED"))]:
		return
	var f := out.path_join("%s-%02d-%04d" % [scene_id,seen,tick])
	# The first draw is untouched. A second draw of this same physics frame, without
	# the tail, checks which pixels it contributed. Restore before the next tick.
	for mode in ["game","without","repeat"]:
		tail.visible = mode != "without"
		RenderingServer.force_draw(false,0.0)
		var img := root.get_texture().get_image()
		if not img or img.is_empty() or img.save_png(f+"-"+mode+".png") != OK:
			_fail("capture failed")
			return
