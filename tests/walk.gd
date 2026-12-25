extends SceneTree
# QA driver: approach each wish from its own pickup site, take, walk all the way without jump, interact.
var g
var p
var t
var failed = 0
var paths = {}
var run_actions = ["move_left", "move_right", "move_forward", "move_back"]
var distance = 0.


func _initialize():
	call_deferred("go")


func step(n = 1):
	for i in n:
		await physics_frame


func steer(dir: Vector3):
	var rel = Basis(Vector3.UP, -p.view.yaw) * dir
	var strengths = [-rel.x, rel.x, -rel.z, rel.z]
	for i in range(4):
		if strengths[i] > 0.0001:
			Input.action_press(run_actions[i], strengths[i])
		else:
			Input.action_release(run_actions[i])


func press(action):
	Input.action_press(action)
	await step(2)
	Input.action_release(action)
	await step(12)


func go_to(pos, label, eps = 0.85):
	var best = INF
	var stalled = 0
	var before = p.position
	for tick in range(5000):
		var d = Vector3(pos.x - p.position.x, 0, pos.z - p.position.z)
		if d.length() < eps:
			return true
		if d.length() < best - 0.18:
			best = d.length()
			stalled = 0
		if stalled > 80 or before.distance_to(p.position) > 1.5:
			print(
				"BLOCK ",
				label,
				" at ",
				p.position,
				" to ",
				pos,
				" mode ",
				p.mode,
				" ",
				(
					p.get_last_slide_collision().get_collider().name
					if p.get_last_slide_collision() != null
					else ""
				)
			)
			steer(Vector3.ZERO)
			return false
		stalled += 1
		distance += before.distance_to(p.position)
		before = p.position
		steer(d.normalized())
		await physics_frame
	print("TIMEOUT ", label)
	return false


func attempt(id, route):
	var at = g._spots[id].at + Vector3.BACK * 0.9
	at.y = t.height(at.x, at.z)
	p.spawn(Transform3D(Basis(Vector3.UP, PI), at))
	await step(24)
	await press("interact")
	print("PICK ", id, " from ", p.position, " got ", g.state.carried)
	if g.state.carried != id:
		return false
	var tic = Engine.get_physics_frames()
	distance = 0
	for name in route:
		for pt in paths[name]:
			if not await go_to(pt, name):
				return false
	if not await go_to(g._altar.at, "G", 2.5):
		return false
	steer(Vector3.ZERO)
	await step(12)
	await press("interact")
	print(
		"CARRY ",
		id,
		" steps=",
		Engine.get_physics_frames() - tic,
		" metres=",
		distance,
		" stacked=",
		g.state.placed
	)
	return g.state.placed.has(id)


func go():
	g = load("res://main.tscn").instantiate()
	g.save_path = "user://qa_walk_%s_%s.save" % [OS.get_process_id(), Time.get_ticks_usec()]
	root.add_child(g)
	current_scene = g
	t = g.terrain
	p = g.player
	for item in g.data.paths:
		paths[item.id] = item.pts
	await step(10)
	var routes = {
		"A3": ["m1_A3_A7", "m1_A7_G"],
		"B5": ["S1"],
		"B4": ["m2_B4_B3", "m2_B3_B5", "S1"],
		"C8": ["C9", "S2"]
	}
	for id in routes:
		if not await attempt(id, routes[id]):
			print("FAILED ", id)
			failed += 1
			g.load_game()
		await step(20)
	g.load_game()
	await step(10)
	print("VERDICT failed=", failed, " restored=", g.state.placed)
	if g.state.placed.size() != 4:
		failed += 1
	DirAccess.remove_absolute(g.save_path)
	quit(failed)
