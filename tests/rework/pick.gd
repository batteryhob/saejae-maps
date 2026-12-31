extends SceneTree
# 고정 자세의 화면에서 고른 화소가 월드의 어디인지, 지정한 물체가 화면 어디에 놓이고 무엇에 가리는지 적는다. 창 없이 돈다.


func _initialize() -> void:
	call_deferred("_start")


func _start() -> void:
	var args: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("VISION_CONFIG")))
	var field: String = args.field
	if change_scene_to_file("res://maps/%s.tscn" % field) != OK:
		quit(2)
		return
	await scene_changed
	var level: Node = current_scene
	if not level._open:
		await level.playable
	for i in 60:
		await process_frame
	var camera := Camera3D.new()
	level.add_child(camera)
	camera.make_current()
	var space := camera.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	for row: Dictionary in args.views:
		var b: Array = row.basis
		camera.global_transform = Transform3D(Basis(_v(b[0]), _v(b[1]), _v(b[2])), _v(row.origin))
		camera.fov = row.fov
		camera.force_update_transform()
		await process_frame
		var tall := tan(deg_to_rad(float(row.fov)) * 0.5)
		ray.from = camera.global_position
		for p: Array in args.picks:
			var view := Vector3((float(p[0]) / 640.0 - 1.0) * tall * 16.0 / 9.0, (1.0 - float(p[1]) / 360.0) * tall, -1.0)
			ray.to = ray.from + camera.global_basis * view.normalized() * 900.0
			var hit := space.intersect_ray(ray)
			print("PICK %s (%d, %d) %s" % [row.label, p[0], p[1], "하늘" if hit.is_empty() else _said(level, ray.from, hit)])
		for id: String in args.see:
			var at: Vector3 = level.anchor(id) + Vector3.UP
			ray.to = at
			var hit := space.intersect_ray(ray)
			var side := camera.global_basis.inverse() * (at - ray.from)
			var px := Vector2(640.0 + side.x / -side.z * 360.0 / tall, 360.0 - side.y / -side.z * 360.0 / tall) if side.z < 0.0 else Vector2.INF
			var inside := side.z < 0.0 and px.x >= 0.0 and px.x <= 1280.0 and px.y >= 0.0 and px.y <= 720.0
			print("SEE %s %s %.0f m %s %s" % [row.label, id, ray.from.distance_to(at),
				"화소 (%d, %d)" % [px.x, px.y] if inside else "화면 밖", "보임" if hit.is_empty() else "가림 " + _said(level, ray.from, hit)])
	quit()


static func _said(level: Node, eye: Vector3, hit: Dictionary) -> String:
	var at: Vector3 = hit.position
	var node: Node = hit.collider
	var id := ""
	while node and id == "":
		id = str(node.get_meta("id")) if node.has_meta("id") else ""
		node = node.get_parent()
	return "(%.1f, %.1f, %.1f) %.0f m %s %s 기울기 %.0f°" % [at.x, at.y, at.z, eye.distance_to(at), id, level.ground.floor_at(at.x, at.z),
		rad_to_deg(acos(clampf(hit.normal.y, -1.0, 1.0)))]


static func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
