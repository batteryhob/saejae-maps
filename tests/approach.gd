extends SceneTree
## 관문행 입력 기록의 지상 위치에서 상호작용 지점까지 땅이 가리는지 잰다.
## 플레이어와 카메라는 옮기지 않는다. 시야각과 실제 화면 크기는 별도 검수 대상이다.
const HEIGHT := {"npc": 1.0, "stone": 0.2, "fox": 1.4, "plinth": 0.6, "prayer": 1.3}


func _initialize():
	call_deferred("_start")


func _start():
	var field := OS.get_environment("FIELD")
	var log := FileAccess.open(OS.get_environment("QA_FRAMES"), FileAccess.READ)
	if not log or field not in ["a", "b", "c"]:
		push_error("Set FIELD and QA_FRAMES to a field and its frames.jsonl.")
		quit(2)
		return
	if change_scene_to_file("res://maps/%s.tscn" % field) != OK:
		quit(2)
		return
	await scene_changed
	var level = current_scene
	if not level._open:
		await level.playable
	await physics_frame
	var space: PhysicsDirectSpaceState3D = level.get_world_3d().direct_space_state
	var data := {}
	var targets := {}
	for row in level.data.props:
		if row.kind in HEIGHT:
			targets[row.id] = level.anchor(row.id) + Vector3.UP * HEIGHT[row.kind]
			data[row.id] = {"clear": 0, "nearest_m": INF, "tested": 0}
	var last = null
	var units := 0.0
	var prev := 0.0
	var samples := 0
	while not log.eof_reached():
		var line := log.get_line()
		if line.is_empty():
			continue
		var frame = JSON.parse_string(line)
		if not frame is Dictionary:
			push_error("Malformed frame")
			quit(2)
			return
		if frame.get("map", "") != field or not "pos" in frame:
			continue
		var p := Vector3(frame.pos[0], frame.pos[1], frame.pos[2])
		if last != null:
			units += p.distance_to(last)
		last = p
		if units - prev < 1.0 or frame.state != "ground":
			continue
		var eye := p + Vector3.UP * 1.6
		samples += 1
		prev = units
		for key in targets:
			var goal: Vector3 = targets[key]
			var d := eye.distance_to(goal)
			var result = data[key]
			result.nearest_m = minf(result.nearest_m, d)
			if d <= 80.0:
				result.tested += 1
				var ray := PhysicsRayQueryParameters3D.create(eye, goal, 1)
				if space.intersect_ray(ray).is_empty():
					result.clear += 1
	if not samples:
		push_error("No ground samples for field " + field)
		quit(1)
		return
	print("APPROACH ", JSON.stringify({"map": field, "samples": samples, "targets": data}))
	quit()
