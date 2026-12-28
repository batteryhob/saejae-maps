extends SceneTree
## Verification only. Use immutable control records, a settled character, a real yaw and a vertical pad sweep.
## No map, field of view, collision or runtime settings are patched. Origins come from the old beat table.
const FRAMES := ["g_b2-g_fox", "g_b3-g_fox1", "g_b7-g_artisan", "g_b11-g_f7", "i_b6-i_w2",
	"h_b8-h_w4_p1", "h_b10-h_w2_p1"]
var map: Node3D
var actor: CharacterBody3D
var camera: Camera3D
var space: PhysicsDirectSpaceState3D
var dest: String
var drawings := false


func _initialize():
	call_deferred("_start")


func _start():
	var args := OS.get_cmdline_user_args()
	if args.size() != 3:
		quit(2)
		return
	var field := args[0]
	dest = args[2]
	var control: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	if control.id != field or DirAccess.make_dir_recursive_absolute(dest) != OK:
		quit(2)
		return
	drawings = DisplayServer.get_name() != "headless"
	RenderingServer.render_loop_enabled = false
	if not drawings:
		root.size = Vector2i(1280,720)
	if change_scene_to_file("res://maps/" + field + ".tscn") != OK:
		quit(2)
		return
	await scene_changed
	map = current_scene
	if not map._open:
		await map.playable
	actor = map.player
	camera = map.player.camera
	space = map.get_world_3d().direct_space_state
	var data := {}
	for row: Dictionary in control.records:
		if row.desired != "see" and not row.target.ends_with("_fox1"):
			continue
		var point := Vector3(row.from[0], row.from[1], row.from[2])
		var target := Vector3(row.to[0], row.to[1], row.to[2])
		var now: Vector3 = map.anchor(row.target) + Vector3.UP
		var record := {"desired": row.desired, "anchor_change_m": now.distance_to(target), "from": row.from, "to": row.to,
			"old_point_eye": _ray(point + Vector3.UP * 1.6,target), "views":[]}
		for offset: float in ([0.0,12.0,-12.0] if row.label in FRAMES else [0.0]):
			var heading := atan2(point.x - target.x, point.z - target.z) + deg_to_rad(offset)
			var v := await _observe(point, target, now, heading, row.label, offset)
			record.views.append(v)
		data[row.label] = record
	var report := FileAccess.open(dest.path_join(field+"-camera.json"), FileAccess.WRITE)
	report.store_string(JSON.stringify(data,"  ",true)+"\n")
	report.close()
	print("ON_SITE ",field," ",data.size())
	quit()


func _observe(point: Vector3, target: Vector3, now: Vector3, yaw: float, key: String, offset: float) -> Dictionary:
	actor.call("place", Transform3D(Basis(Vector3.UP,yaw),point))
	for t in 72:
		await physics_frame
	if camera != root.get_camera_3d() or root.size != Vector2i(1280,720):
		push_error("Camera or resolution changed")
		quit(2)
		return {}
	var foot := actor.global_position
	var row := {"offset":offset, "floor":actor.is_on_floor(), "foot":_vec(foot),
		"drift_m":foot.distance_to(point), "eye":_ray(foot + Vector3.UP*1.6,target),
		"default":_image(target), "current_default":_image(now)}
	if key.ends_with("_fox1"):
		row.tail = _tail(key.split("-")[1])
	var high := target.y - point.y > 10
	var draw := drawings and key in FRAMES and (offset == 0 or offset == 12)
	var name := key + ("" if offset == 0 else "-side")
	if draw and not high:
		_photo(name)
	if high or key in FRAMES or not row.default.visible:
		var tick := -1
		var chain := 0
		var longest := 0
		_axis(-1.0)
		for n in range(1,47):
			await physics_frame
			var sample := _image(target)
			if sample.visible:
				if tick == -1:
					tick = n
				chain += 1
				longest = maxi(chain,longest)
			else:
				chain = 0
			if n == 28 and high and not key.begins_with("i_b6"):
				row["lifted"] = sample
				if draw:
					_photo(name)
		_axis(0.0)
		await physics_frame
		row["up_tick"] = tick
		row["longest"] = longest
		row["top"] = _image(target)
		row["current_top"] = _image(now)
		if draw and high and key.begins_with("i_b6"):
			_photo(name)
	return row


func _axis(value: float):
	var item := InputEventJoypadMotion.new()
	item.device = 0
	item.axis = JOY_AXIS_RIGHT_Y
	item.axis_value = value
	Input.parse_input_event(item)
	Input.flush_buffered_events()


func _image(target: Vector3) -> Dictionary:
	var info := _ray(camera.global_position,target)
	var view := camera.is_position_in_frustum(target)
	var pixel := camera.unproject_position(target)
	info.merge({"camera":_vec(camera.global_position), "yaw":rad_to_deg(camera.global_rotation.y),
		"pitch":rad_to_deg(camera.global_rotation.x),"in_frame":view,"xy":[pixel.x,pixel.y],
		"visible":view and info.clear})
	return info


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1))
	if hit.is_empty():
		return {"clear":true, "gap":0.0}
	var n: Node = hit.collider
	while n != null and not n.has_meta("id"):
		n = n.get_parent()
	var gap := b.distance_to(hit.position)
	return {"clear":gap<=3.0, "gap":gap, "hit":str(n.get_meta("id")) if n else ""}


func _photo(label: String):
	RenderingServer.force_draw(false,0.0)
	if root.get_texture().get_image().save_png(dest.path_join(label+".png")) != OK:
		push_error("Could not save " + label)
		quit(2)


func _vec(point: Vector3) -> Array:
	return [point.x,point.y,point.z]


## Same 21 sample locations as qa-travel/tail_sight.gd, with the player settled at a beat.
func _tail(id: String) -> Dictionary:
	var fox: Node3D = map.piece(id)
	var tail: Node3D = fox.get_node("Skin").get("tail")
	var framed := 0
	var clear := 0
	var samples := 0
	for part: MeshInstance3D in tail.get_children():
		var box := part.get_aabb()
		for axis in [Vector3.ZERO, Vector3.UP, Vector3.DOWN, Vector3.LEFT,
				Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var p := part.to_global(box.get_center() + box.size * axis * 0.5)
			samples += 1
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(camera.global_position,p,1)).is_empty():
				clear += 1
				if camera.is_position_in_frustum(p):
					framed += 1
	return {"samples":samples, "clear":clear, "framed":framed, "state":fox.call("state")}
