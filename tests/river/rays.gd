extends SceneTree
## 레이의 목록을 게임의 충돌면에 쏘아 처음 맞은 자리와 면의 이름을 적는다. rays.py가 부른다. 몸은 빼고 쏜다.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	var job: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("RAYS")))
	change_scene_to_file("res://maps/" + str(job.map) + ".tscn")
	await process_frame
	while not current_scene:
		await process_frame
	var world: Node3D = current_scene
	if not world._open:
		await world.playable
	var space := world.get_world_3d().direct_space_state
	var out := FileAccess.open(OS.get_environment("RAYS") + ".out", FileAccess.WRITE)
	for r: Array in job.rays:
		var ask := PhysicsRayQueryParameters3D.create(Vector3(r[0], r[1], r[2]), Vector3(r[3], r[4], r[5]), int(job.mask))
		ask.exclude = [world.player.get_rid()]
		var hit := space.intersect_ray(ask)
		if hit.is_empty():
			out.store_line("null")
			continue
		var p: Vector3 = hit.position
		var n: Vector3 = hit.normal
		out.store_line(JSON.stringify([snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001), snappedf(n.y, 0.001), str(world.get_path_to(hit.collider))]))
	out.close()
	print("RAYS_DONE")
	quit()
