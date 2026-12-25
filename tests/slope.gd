extends SceneTree
# Radial probes from the foot of the west and south faces towards the upper shelf.
# This tests straight-line movement without jumping. It is not a proof over all paths.
const LINES = [
	Vector4(-97, -362, -58, -362),
	Vector4(-99, -322, -66, -322),
	Vector4(-100, -285, -70, -285),
	Vector4(-103, -250, -72, -250),
	Vector4(-106, -216, -70, -214),
	Vector4(-100, -182, -61, -180),
	Vector4(-85, -146, -44, -150),
	Vector4(-63, -110, -16, -116),
	Vector4(-38, -84, -16, -116),
	Vector4(-8, -70, 13, -106),
	Vector4(22, -70, 13, -106),
	Vector4(52, -84, 42, -114),
	Vector4(84, -98, 70, -132),
	Vector4(112, -112, 98, -142),
]


func _initialize():
	call_deferred("probe")


func probe():
	var g = load("res://main.tscn").instantiate()
	g.save_path = ""
	root.add_child(g)
	current_scene = g
	var player = g.player
	for i in 12:
		await physics_frame
	var reached = 0
	for line in LINES:
		var start = Vector3(line.x, g.terrain.height(line.x, line.y), line.y)
		var dest = Vector3(line.z, g.terrain.height(line.z, line.w), line.w)
		var axis = Vector3(line.z - line.x, 0, line.w - line.y)
		player.spawn(Transform3D(Basis.looking_at(axis, Vector3.UP, true), start))
		for tick in 8:
			await physics_frame
		Input.action_press("run")
		Input.action_press("move_forward")
		var best = 0.0
		var stalled = 0
		var peak = start.y
		var crossed = false
		for tick in 1000:
			await physics_frame
			var progress = (player.position - start).dot(axis.normalized())
			peak = max(peak, player.position.y)
			if progress > axis.length() - 0.9 and player.position.y > dest.y - 1.8:
				crossed = true
				reached += 1
				break
			if progress > best + 0.1:
				stalled = 0
				best = progress
			stalled += 1
			if stalled > 120:
				break
		Input.action_release("run")
		Input.action_release("move_forward")
		print(
			"REACHED " if crossed else "STOP ",
			start,
			" to ",
			dest,
			" peak ",
			peak,
			" at ",
			player.position,
			" progress ",
			best
		)
	print("VERDICT direct crossings ", reached, "/", LINES.size())
	quit(1 if reached else 0)
