extends SceneTree
## 점마다 열린 맵의 실제 지면을 묻는다. probe.py가 부른다. 플레이어를 옮기지 않고 맵도 바꾸지 않는다.
##
## 한 줄에 한 점씩 [h, y, nx, ny, nz, floor, over]를 적는다.
##   h      ground.height(x, z)
##   y, n   위에서 쏜 레이가 지면 조각에 맞은 높이와 그 삼각형의 법선. 바위와 벽은 건너뛴다. 못 맞히면 null
##   floor  ground.floor_at(x, z)
##   over   지면보다 먼저 맞은 조각의 id

const HIGH := 600.0
const LOW := -200.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	var path := OS.get_environment("PROBE")
	var job: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	change_scene_to_file("res://maps/" + str(job.map) + ".tscn")
	await process_frame
	while not current_scene:
		await process_frame
	var world: Node3D = current_scene
	if not world._open:
		await world.playable
	for k in 4:
		await physics_frame
	var space := world.get_world_3d().direct_space_state
	var out := FileAccess.open(path + ".out", FileAccess.WRITE)
	for p: Array in job.points:
		var x := float(p[0])
		var z := float(p[1])
		var row := [world.ground.height(x, z), null, 0.0, 0.0, 0.0, world.ground.floor_at(x, z), []]
		var ask := PhysicsRayQueryParameters3D.create(Vector3(x, HIGH, z), Vector3(x, LOW, z), 1)
		ask.exclude = [world.player.get_rid()]
		for n in 40:
			var hit := space.intersect_ray(ask)
			if hit.is_empty():
				break
			var id: String = hit.collider.get_parent().get_meta("id", "")
			if id == "ground":
				row[1] = hit.position.y
				row[2] = hit.normal.x
				row[3] = hit.normal.y
				row[4] = hit.normal.z
				break
			row[6].append(id)
			ask.exclude = ask.exclude + [hit.rid]
		out.store_line(JSON.stringify(row, "", true, true))
	out.close()
	print("PROBE_DONE")
	quit()
