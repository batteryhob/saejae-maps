extends SceneTree
# 재생에서 얻은 카메라 자세마다 화면을 4화소 간격의 광선으로 훑어, 어느 바닥과 벽이 화면에서 얼마나 넓은지 센다.
# 캐릭터와 HUD는 세지 않는다. 화면을 찍지 않으므로 창 없이 돈다.

const STEP := 4
const FLAT := 0.766  # 걸을 수 있는 기울기 40°
const FAR := 900.0


func _initialize() -> void:
	call_deferred("_start")


func _start() -> void:
	var args: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("VISION_CONFIG")))
	if change_scene_to_file("res://maps/%s.tscn" % args.field) != OK:
		quit(2)
		return
	await scene_changed
	var level: Node = current_scene
	if not level._open:
		await level.playable
	for i in 60:
		await process_frame
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	var floors := {}
	var report := {}
	for row: Dictionary in args.views:
		var b: Array = row.basis
		var turn := Basis(_v(b[0]), _v(b[1]), _v(b[2]))
		var tall := tan(deg_to_rad(float(row.fov)) * 0.5)
		ray.from = _v(row.origin)
		var tally := {}
		for y in range(STEP / 2, 720, STEP):
			for x in range(STEP / 2, 1280, STEP):
				var view := Vector3((x / 640.0 - 1.0) * tall * 16.0 / 9.0, (1.0 - y / 360.0) * tall, -1.0)
				ray.to = ray.from + turn * view.normalized() * FAR
				var hit := space.intersect_ray(ray)
				if hit.is_empty():
					continue
				var id := _owner(hit.collider)
				if id == "ground":
					if hit.normal.y < FLAT:
						continue
					# 바닥 이름을 찾는 일이 느려 0.5 m 칸마다 한 번만 묻는다
					var cell := Vector2i((Vector2(hit.position.x, hit.position.z) * 2.0).floor())
					if not floors.has(cell):
						floors[cell] = level.ground.floor_at(hit.position.x, hit.position.z)
					id = floors[cell]
				if id == "":
					continue
				if not tally.has(id):
					tally[id] = [0, 0, 0]
				tally[id][0] += 1
				tally[id][1] += x
				tally[id][2] += y
		var out := {}
		for id: String in tally:
			var t: Array = tally[id]
			out[id] = {"pixels": t[0] * STEP * STEP, "at": [t[1] / t[0], t[2] / t[0]]}
		report[row.label] = out
	var f := FileAccess.open(args.out, FileAccess.WRITE)
	f.store_line(JSON.stringify(report))
	f.close()
	quit()


static func _owner(node: Node) -> String:
	while node:
		if node.has_meta("id"):
			return str(node.get_meta("id"))
		node = node.get_parent()
	return ""


static func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
