extends SceneTree
# Move by simulated controller input in one uninterrupted run from the default new game.
var g
var p
var paths = {}
var axes = ["move_left", "move_right", "move_forward", "move_back"]
var distance = 0.
var horizontal = 0.
var peak_step = 0.
var peak_y = -INF
var previous = Vector3.ZERO
var visits = []
var ticks = 0
var max_stall = 0


func _initialize():
	call_deferred("go")


func steer(dir: Vector3):
	var rel = Basis(Vector3.UP, -p.view.yaw) * dir
	var strengths = [-rel.x, rel.x, -rel.z, rel.z]
	for i in range(4):
		if strengths[i] > 0.0001:
			Input.action_press(axes[i], strengths[i])
		else:
			Input.action_release(axes[i])


func measure():
	var delta: Vector3 = p.position - previous
	peak_step = max(peak_step, delta.length())
	peak_y = max(peak_y, p.position.y)
	horizontal += Vector2(delta.x, delta.z).length()
	distance += delta.length()
	previous = p.position
	ticks += 1
	if visits.is_empty() or g.state.map != visits.back():
		visits.append(g.state.map)
		print("ENTER ", g.state.map, " @ ", p.position, " t=", ticks, " distance=", distance)


func go_to(pos, label, eps = 0.85):
	var best = INF
	var stalled = 0
	for tick in range(5000):
		var d = Vector3(pos.x - p.position.x, 0, pos.z - p.position.z)
		if d.length() < eps:
			return true
		if d.length() < best - 0.18:
			best = d.length()
			stalled = 0
		max_stall = max(stalled, max_stall)
		if stalled > 80 or peak_step > 1.5:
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
		steer(d.normalized())
		await physics_frame
		measure()
	print("TIMEOUT ", label)
	return false


func walk():
	var route = [
		"m1_A1_A2",
		"m1_A2_L1",
		"m2_L1_B2",
		"m2_B2_B3",
		"m2_K3_B3",
		"m2_B3_B5",
		"S1",
		"-S2",
		"-m3_C2_S2",
		"m3_C1_C4",
		"-m3_C1_C4",
		"m3_C2_S2",
		"S2",
		"m1_G_A6",
		"-m1_A1_A6"
	]
	for token in route:
		var key = token.trim_prefix("-")
		var pts = Array(paths[key])
		if key == "m2_K3_B3":
			pts = pts.slice(-3)
		if key == "m3_C1_C4":
			pts = pts.slice(5)
		if token.begins_with("-"):
			pts.reverse()
		for pt in pts:
			if not await go_to(pt, token):
				return false
		print("LEG ", token, " t=", ticks, " distance=", distance, " pos=", p.position)
	return true


func go():
	g = load("res://main.tscn").instantiate()
	g.save_path = ""
	root.add_child(g)
	current_scene = g
	p = g.player
	for item in g.data.paths:
		paths[item.id] = item.pts
	for i in 12:
		await physics_frame
	var origin = p.position
	previous = origin
	measure()
	Input.action_press("run")
	var ok = await walk()
	steer(Vector3.ZERO)
	Input.action_release("run")
	for i in 20:
		await physics_frame
		measure()
	var gap = p.position.distance_to(origin)
	ok = (
		ok
		and gap < 1.5
		and visits.has("m1")
		and visits.has("m2")
		and visits.has("m3")
		and visits.back() == "m1"
		and peak_step < 1.5
	)
	print(
		"DONE ok=",
		ok,
		" visits=",
		visits,
		" metres=",
		distance,
		" xz=",
		horizontal,
		" peak_y=",
		peak_y,
		" end_gap=",
		gap,
		" peak_step=",
		peak_step,
		" frames=",
		ticks - 1,
		" max_stall=",
		max_stall,
		" state.done=",
		g.state.done
	)
	quit(0 if ok else 1)
