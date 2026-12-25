extends SceneTree


# Confirm whether the sharpest short slope on the main path breaks player grounding.
func _initialize():
	call_deferred("go")


func go():
	var game = load("res://main.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	current_scene = game
	var actor = game.player
	for tick in 10:
		await physics_frame
	var endpoints = []
	for path in game.data.paths:
		if path.id == "m1_A2_L1":
			for index in [-2, -1]:
				var p = path.pts[index]
				p.y = game.terrain.height(p.x, p.z)
				endpoints.append(p)
	if endpoints.size() != 2:
		quit(2)
		return
	var cleared = 0
	for run in [false, true]:
		for i in 2:
			var start = endpoints[i]
			var end = endpoints[1 - i]
			var axis = end - start
			axis.y = 0
			actor.spawn(Transform3D(Basis.looking_at(axis, Vector3.UP, true), start))
			for tick in 24:
				await physics_frame
			if run:
				Input.action_press("run")
			Input.action_press("move_forward")
			var air_ticks = 0
			var longest = 0
			var gap = 0
			var passed = false
			var deviation = 0.0
			for tick in 800:
				await physics_frame
				var offset = actor.position - start
				offset.y = 0
				deviation = maxf(deviation, (offset - offset.project(axis)).length())
				if actor.is_on_floor():
					gap = 0
				else:
					air_ticks += 1
					gap += 1
					longest = maxi(longest, gap)
				if offset.dot(axis.normalized()) > axis.length() - 0.5:
					passed = deviation < 2.5
					if passed:
						cleared += 1
					break
			Input.action_release("move_forward")
			Input.action_release("run")
			print(
				"passed=",
				passed,
				" run=",
				run,
				" reverse=",
				i,
				" airborne=",
				air_ticks,
				" longest=",
				longest,
				" deviation=",
				deviation
			)
	print("VERDICT footing ", cleared, "/4")
	quit(0 if cleared == 4 else 1)
