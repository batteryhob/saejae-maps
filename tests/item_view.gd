extends "transit.gd"
## Same physics tick. No movement, light, exposure or camera change between draws.
var target := OS.get_environment("QA_ITEM")
var labels := OS.get_environment("QA_TAGS").split(",")

func _next_boundary() -> void:
	await process_frame


func _dispatch(c: Dictionary) -> void:
	await super(c)
	if failure or c.get("shot", "") not in labels:
		return
	var piece: Node3D = world.call("piece", target)
	var cam := root.get_camera_3d()
	var label: String = c.shot
	if not piece or not cam or not label.is_valid_identifier():
		_fail("missing viewpoint or item")
		return
	var skin := piece.get_node_or_null("Skin") as Node3D
	if not skin or not skin.is_visible_in_tree():
		_fail("absent or previously collected item")
		return
	var vp := root.get_visible_rect()
	var box := Rect2(cam.unproject_position(piece.global_position), Vector2.ZERO)
	for mesh in skin.find_children("*", "MeshInstance3D", true, false):
		if not mesh.is_visible_in_tree():
			continue
		var b: AABB = mesh.get_aabb()
		for k in 8:
			box = box.expand(cam.unproject_position(mesh.to_global(b.get_endpoint(k))))
	var middle := piece.global_position + Vector3.UP * float(OS.get_environment("QA_CENTRE"))
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, middle, 1)
	var blocked := not world.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	var data := {
		"name": label, "tick": tick, "map": scene_id, "camera": _xyz(cam.global_position),
		"player": last_frame.pos, "yaw": last_frame.cam_yaw, "pitch": last_frame.cam_pitch,
		"item": _xyz(piece.global_position), "distance_m": cam.global_position.distance_to(middle),
		"frustum": cam.is_position_in_frustum(middle), "blocked": blocked,
		"projected_xywh": [box.position.x, box.position.y, box.size.x, box.size.y],
		"inside": not cam.is_position_behind(middle) and vp.encloses(box)
	}
	for mode in ["shown", "hidden", "restored"]:
		skin.visible = mode != "hidden"
		RenderingServer.force_draw(false, 0.0)
		var img := root.get_texture().get_image()
		if not img or img.get_size() != Vector2i(1280,720) or img.save_png(out.path_join(label + "-" + mode + ".png")) != OK:
			skin.visible = true
			_fail("capture failed at " + label)
			return
	_note("item_view", data)
