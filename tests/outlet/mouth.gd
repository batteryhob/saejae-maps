extends SceneTree
## 열린 맵의 실제 충돌에서 바위와 땅을 세로로 훑고, 몸이 들어갈 수 있는 자리를 묻는다. mouth.py가 부른다.
## 물리 공간에 묻기만 한다. 플레이어를 옮기지 않고 맵도 바꾸지 않는다.

const HIGH := 90.0
const LOW := -60.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	var path := OS.get_environment("MOUTH")
	var job: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	change_scene_to_file("res://maps/" + str(job.map) + ".tscn")
	await process_frame
	while not current_scene:
		await process_frame
	var world := current_scene
	if not world._open:
		await world.playable
	for k in 4:
		await physics_frame
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var out := FileAccess.open(path + ".out", FileAccess.WRITE)
	_columns(world, space, job.columns, out)
	_bodies(space, job.bodies, out, world.player.collision_mask)
	out.close()
	print("MOUTH_DONE")
	quit()


## 자리마다 맨땅과, 위를 보는 바위 면(tops), 아래를 보는 바위 면(unders). 뒷면은 세지 않는다.
func _columns(world: Node3D, space: PhysicsDirectSpaceState3D, box: Array, out: FileAccess) -> void:
	var step := float(box[4])
	var wide := roundi((box[2] - box[0]) / step) + 1
	var tall := roundi((box[3] - box[1]) / step) + 1
	var ground := []
	var tops := []
	var unders := []
	for k in tall:
		for i in wide:
			var x := float(box[0]) + i * step + 0.0013  # 바위의 모서리와 꼭짓점을 비켜 잰다
			var z := float(box[1]) + k * step + 0.0017
			ground.append(snappedf(world.ground.height(x, z), 0.0001))
			tops.append(_faces(space, x, z, HIGH, LOW))
			unders.append(_faces(space, x, z, LOW, HIGH))
	out.store_line(JSON.stringify({"columns": box, "wide": wide, "tall": tall, "ground": ground, "tops": tops, "unders": unders}))


func _faces(space: PhysicsDirectSpaceState3D, x: float, z: float, from: float, to: float) -> Array:
	var found := []
	var way := signf(to - from)
	var y := from
	for n in 40:
		var ask := PhysicsRayQueryParameters3D.create(Vector3(x, y, z), Vector3(x, to, z), 1)
		ask.hit_back_faces = false
		var hit := space.intersect_ray(ask)
		if hit.is_empty():
			break
		if hit.collider.get_meta("kind", "") == "boulder":
			found.append([snappedf(hit.position.y, 0.0001), hit.collider.get_meta("id")])
		y = hit.position.y + way * 0.002
	return found


## 캐릭터가 땅과 바위, 하류 이탈 경계에 닿지 않는 발 자리. y가 가장 바깥, 그 안이 z, x다. 자리마다 0(닿음)이나 1(빔)
func _bodies(space: PhysicsDirectSpaceState3D, job: Dictionary, out: FileAccess, body_mask: int) -> void:
	var box: Array = job.box
	var step := float(job.step)
	for size: Array in job.sizes:
		var capsule := CapsuleShape3D.new()
		capsule.radius = float(size[0])
		capsule.height = float(size[1])
		var ask := PhysicsShapeQueryParameters3D.new()
		ask.shape = capsule
		ask.collision_mask = body_mask
		var counts := [roundi((box[3] - box[0]) / step) + 1, roundi((box[4] - box[1]) / step) + 1, roundi((box[5] - box[2]) / step) + 1]
		var free := PackedByteArray()
		for n in counts[1]:
			for k in counts[2]:
				for i in counts[0]:
					ask.transform.origin = Vector3(box[0] + i * step, box[1] + n * step + capsule.height * 0.5, box[2] + k * step)
					free.append(48 + int(space.intersect_shape(ask, 1).is_empty()))
		out.store_line(JSON.stringify({"body": size, "box": box, "step": step, "counts": counts, "free": free.get_string_from_ascii()}))
