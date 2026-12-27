extends SceneTree
## 막아 둔 자리를 사람이 마구 달리고 뛰고 굴러서 넘을 수 있는지 본다. leap.py가 부른다.
## 시도마다 시작 자리에만 몸을 놓고, 그 뒤는 게임의 입력 동작만 쓴다. 땅과 큰 바위의 윗면도 위에서 레이로 훑는다.

var world: Node3D
var actor: CharacterBody3D
var held := {}


func _initialize() -> void:
	_run.call_deferred()


func _tick(actions: Dictionary) -> void:
	for a in held:
		if not actions.has(a):
			Input.action_release(a)
	for a in actions:
		Input.action_press(a, actions[a])
	held = actions
	await process_frame


func _stick(yaw: float) -> Dictionary:
	var way := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var basis := root.get_camera_3d().global_basis
	var ahead := -basis.z
	var f := Vector2(ahead.x, ahead.z).normalized()
	var goal := Vector2(way.x, way.z)
	var x := f.cross(goal)
	var y := f.dot(goal)
	var out := {"run": 1.0}
	if absf(x) > 0.001:
		out["move_right" if x > 0.0 else "move_left"] = absf(x)
	if absf(y) > 0.001:
		out["move_forward" if y > 0.0 else "move_back"] = absf(y)
	return out


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	root.size = Vector2i(1280, 720)
	var job: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("LEAP")))
	var out := FileAccess.open(OS.get_environment("LEAP") + ".out", FileAccess.WRITE)
	change_scene_to_file("res://maps/" + str(job.map) + ".tscn")
	await process_frame
	while not current_scene:
		await process_frame
	world = current_scene
	if not world._open:
		await world.playable
	actor = world.player
	if job.has("scan"):
		_scan(job.scan, out)
	var past := Vector2(job.past[0], job.past[1])
	var rng := RandomNumberGenerator.new()
	for n in int(job.trials):
		rng.seed = hash([int(job.seed), n])
		var from: Array = job.starts[n % job.starts.size()]
		var at := Vector3(from[0] + rng.randf_range(-0.4, 0.4), 0.0, from[1] + rng.randf_range(-0.4, 0.4))
		at.y = world.ground.height(at.x, at.z) + 0.05
		var aim := deg_to_rad(float(job.aim))
		await _tick({})
		actor.place(Transform3D(Basis(Vector3.UP, aim), at))
		for k in 6:
			await _tick({})
		var row := await _try(rng, aim, deg_to_rad(float(job.spread)), int(job.ticks), past, float(job.past[2]))
		row.merge({"trial": n, "from": [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)]})
		out.store_line(JSON.stringify(row))
	await _tick({})
	out.close()
	print("LEAP_DONE")
	quit()


## 한 번의 시도. 셋 가운데 하나는 한 방향으로만, 나머지는 방향을 바꿔 가며 달린다. 땅에 닿을 때마다 짧게 달리다 다시 뛴다.
func _try(rng: RandomNumberGenerator, aim: float, spread: float, ticks: int, past: Vector2, line: float) -> Dictionary:
	var fixed := rng.randf() < 0.34
	var way := aim + rng.randf_range(-spread, spread)
	var turn := 0
	var wait := rng.randi_range(2, 24)
	var press := 0
	var best := -INF
	var top := -INF
	var trail := []
	for t in ticks:
		if not fixed and t >= turn:
			way = aim + rng.randf_range(-spread, spread)
			turn = t + rng.randi_range(10, 45)
		var actions := _stick(way)
		if actor.is_on_floor():
			wait -= 1
		if wait <= 0 and press == 0:
			if rng.randf() < 0.08:
				actions["dodge"] = 1.0
			else:
				press = 3
			wait = rng.randi_range(1, 20)
		if press > 0:
			actions["jump"] = 1.0
			press -= 1
		await _tick(actions)
		var p := actor.global_position
		best = maxf(best, past.dot(Vector2(p.x, p.z)))
		top = maxf(top, p.y)
		if t % 6 == 0:
			trail.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01), actor.is_on_floor()])
		if best > line:
			return {"passed": true, "ticks": t, "best": best, "top": top, "end": [p.x, p.y, p.z], "trail": trail}
	var end := actor.global_position
	return {"passed": false, "ticks": ticks, "best": best, "top": top, "end": [end.x, end.y, end.z]}


func _scan(box: Array, out: FileAccess) -> void:
	var space := world.get_world_3d().direct_space_state
	var step := float(box[4])
	var wide := int((box[2] - box[0]) / step) + 1
	var tall := int((box[3] - box[1]) / step) + 1
	var ys := []
	for k in tall:
		for i in wide:
			var x := float(box[0]) + i * step
			var z := float(box[1]) + k * step
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 400.0, z), Vector3(x, -60.0, z), 1))
			ys.append(snappedf(hit.position.y, 0.001) if not hit.is_empty() else null)
	out.store_line(JSON.stringify({"scan": box, "wide": wide, "tall": tall, "ys": ys}))
