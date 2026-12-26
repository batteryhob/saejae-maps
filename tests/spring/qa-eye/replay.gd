extends "transit.gd"
# External QA. No scene changes except entry, no placement, no camera edits.
var snap_ticks := OS.get_environment("EYE_TICKS").split(",",false)
var last_shot := -1

func _next_boundary() -> void:
	await process_frame

func _arrive(map_id: String, entry: String, old_count: int) -> void:
	await super(map_id, entry, old_count)
	if failure:
		return
	if scene_id not in config.fields or config.stage == 2 and journey.get("stage") != 2:
		_fail("Wrong stage at arrival")

func _pulse(actions: Dictionary, allow_cross := false) -> void:
	await super(actions, allow_cross)
	if failure or str(tick) not in snap_ticks:
		return
	_capture("tick_%08d" % tick)

func _dispatch(c: Dictionary) -> void:
	await super(c)
	if failure:
		return
	var label: String = c.get("shot", c.get("sample",""))
	if label:
		_capture(label)

func _capture(label: String) -> void:
	var cam := root.get_camera_3d()
	if not label.is_valid_filename() or not cam or not last_frame.has("pos") or not is_instance_valid(actor) or cam != actor.get("camera") or root.size != Vector2i(1280,720):
		_fail("invalid capture " + label)
		return
	if last_shot != tick:
		RenderingServer.force_draw(false,0.0)
		last_shot = tick
	var img := root.get_texture().get_image()
	if img == null or img.is_empty() or img.save_png(out.path_join(label + ".png")) != OK:
		_fail("save failure " + label)
		return
	_note("shot",{"name":label,"distance_m":travel_m,"frame":last_frame,"camera":_xyz(cam.global_position),
		"camera_path": str(cam.get_path()), "yaw_deg":rad_to_deg(cam.global_rotation.y),
		"pitch_deg":rad_to_deg(cam.global_rotation.x),"fov":cam.fov,"size":[img.get_width(),img.get_height()]})
	if OS.get_environment("SAEJAE_TAIL_PIXELS") == "1" and label.begins_with("tick_"):
		_tail_compare(label, img)


# Same physics frame. Only the diagnostic child's visible flag changes during
# two extra draws. Count whole-frame changes, including any cast shadow.
func _tail_compare(label: String, reference: Image) -> void:
	var foxes: Array = world.call("props_of", "fox")
	if foxes.size() != 1 or foxes[0].call("state") != "hidden":
		_fail("Expected exactly one hidden fox at " + label)
		return
	var piece: Node3D = foxes[0].get_node("Skin").get("tail")
	if not piece or not piece.is_visible_in_tree():
		_fail("No visible tail mesh")
		return
	for mode in ["without", "repeat"]:
		piece.visible = mode == "repeat"
		RenderingServer.force_draw(false, 0.0)
		var other := root.get_texture().get_image()
		piece.visible = true
		if not other or other.get_size() != reference.get_size():
			_fail("Tail comparison missing")
			return
		var changed := 0
		var rect := Rect2i()
		if reference.get_data() != other.get_data():
			for y in range(reference.get_height()):
				for x in range(reference.get_width()):
					if reference.get_pixel(x, y) != other.get_pixel(x, y):
						var patch := Rect2i(x, y, 1, 1)
						rect = patch if changed == 0 else rect.merge(patch)
						changed += 1
		print("TAIL_DIFF ", tick, " ", mode, " ", changed, " ", rect)
		if mode == "repeat" and changed != 0:
			_fail("Repeat draw changed")
