extends SceneTree
# Tests of gameplay hooks on the actual scene. Isolated interactions use test spawns; not a full traversal replay.
var game
var p
var t
var failed = 0
var count = 0
var kinds = {}
var boss = false


func check(result, msg):
	if not result:
		failed += 1
	count += 1
	print("PASS " if result else "FAIL ", msg)


func _initialize():
	call_deferred("begin")


func step(n = 1):
	for i in n:
		await physics_frame


func press(action, n = 1):
	Input.action_press(action)
	await step(n)
	Input.action_release(action)
	await step(4)


func put(at: Vector3, direction = Vector3.FORWARD):
	var xf = Transform3D(
		Basis.looking_at(Vector3(direction.x, 0, direction.z).normalized(), Vector3.UP, true),
		at + Vector3.UP * 0.08
	)
	p.spawn(xf)
	await step(20)
	print("PUT ", at, " GOT ", p.global_position, " ", p.mode)


func near_item(spot):
	var at = spot.at + Vector3(0, 0, 1.35)
	at.y = t.height(at.x, at.z)
	await put(at)


func begin():
	game = load("res://main.tscn").instantiate()
	game.save_path = "user://qa_actions_%s_%s.save" % [OS.get_process_id(), Time.get_ticks_usec()]
	root.add_child(game)
	current_scene = game
	await step(10)
	p = game.player
	t = game.terrain
	game.boss_requested.connect(func(): boss = true)
	print("SPAWN ", p.global_position)
	for s in game._list:
		if not kinds.has(s.kind):
			kinds[s.kind] = []
		kinds[s.kind].append(s)
		print(s.kind, " ", s.id, " ", s.at)
	check(game.state.placed.is_empty() and not game._gate_open(), "fresh")
	var rev = game.state.fog_rev
	await press("map")
	check(p.locked, "map blocks movement")
	await press("map")
	check(not p.locked, "close map")
	for s in kinds.fox:
		await near_item(s)
		await press("interact")
		var okay = game.state.done.has(s.id)
		for id in s.raw.reveals:
			if not game.state.found.has(id):
				okay = false
		check(okay, "fox " + s.id)
	check(game.state.fog_rev > rev, "fog updated")
	for s in kinds.fire:
		game.state.done.erase("stun")
		var target = game.points.target(s.id)
		var dir = Vector3(target.x - s.at.x, 0, target.z - s.at.z).normalized()
		var at = s.at - dir * 1.65
		at.y = t.height(at.x, at.z)
		await put(at, dir)
		await press("kick")
		await step(80)
		check(game.state.done.has("stun"), "fire " + s.id)
	var gate = kinds.boss[0]
	await near_item(gate)
	await press("interact")
	check(not boss, "untaught climb prevents boss")
	p.topped.emit("K1")
	await press("interact")
	check(boss and game.state.placed.is_empty(), "zero-wish boss signal after tutorial hooks")
	var altar = game._altar
	var i = 0
	for s in kinds.wish:
		await near_item(s)
		await press("interact")
		check(game.state.carried == s.id, "pickup " + s.id)
		if i == 0:
			await press("attack")
			check(game.state.carried == "" and game.state.dropped.has(s.id), "draw and drop")
			await step(30)
			await press("interact")
			check(game.state.carried == s.id, "recover")
			await near_item(kinds.wish[1])
			await press("interact")
			check(game.state.carried == s.id, "reject second wish")
		await near_item(altar)
		await press("interact")
		i += 1
		check(game.state.placed.size() == i and game.state.carried == "", "place " + str(i))
	game.load_game()
	await step(15)
	check(game.state.placed.size() == 4 and game.state.checkpoint == altar.id, "reload all")
	print("VERDICT ", count, " checks ", failed, " failed")
	DirAccess.remove_absolute(game.save_path)
	quit(failed)
