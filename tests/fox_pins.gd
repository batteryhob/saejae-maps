extends SceneTree
# Isolated discovery ordering. check.py separately walks to the fox with gamepad events.
var field := OS.get_environment("FOX_TEST_FIELD")
var errors := 0
var messages := []


func _initialize():
	call_deferred("_run")


func _check(test, reason):
	if not test:
		errors += 1
		push_error("%s: %s" % [field, reason])


func _ids(pins):
	var ids := []
	for p in pins:
		ids.append(p.id)
	ids.sort()
	return ids


func _run():
	var other: String = {"a": "a_artisan", "b": "b_stone2", "c": "c_midboss"}.get(field, "")
	if other == "" or change_scene_to_file("res://maps/" + field + ".tscn") != OK:
		quit(2)
		return
	await scene_changed
	var world = current_scene
	await world.playable
	for _frame in 35:
		await process_frame
	var journey = root.get_node("Journey")
	var fox = world.piece(field + "_fox1")
	var stone = world.piece(field + "_stone1")
	var second = world.piece(other)
	if not (fox and stone and second):
		push_error("Missing fox or target in " + field)
		quit(2)
		return
	if field == "a":
		# Visit the artisan first. The discovery must not duplicate the known icon.
		world.player.place(Transform3D(Basis.IDENTITY, second.global_position))
		for _frame in 35:
			await process_frame
		second.interact()
		_check(other in _ids(world.pins()), "known artisan missing")
	else:
		# B holds a stone, C already stacked it. The original spot stays unmarked.
		stone.interact()
		if field == "c":
			world.piece("c_plinth").interact()
		_check(stone.state() == ("carried" if field == "b" else "stacked"), "fixture state")
		_check(other not in _ids(world.pins()), "second pin already visible")

	var before = journey.snapshot()
	var expected = _ids(world.pins())
	_check(stone.id not in expected, "initial stone pin")
	expected.append(stone.id if field == "a" else other)
	expected.sort()
	journey.notice.connect(func(message): messages.append(message))
	fox.interact()
	fox.interact()
	await process_frame
	await process_frame
	_check(messages.size() == 1, "duplicate or missing notification")
	_check(fox.state() == "found" and fox.prompt().is_empty(), "fox discovery state")
	_check(_ids(world.pins()) == expected, "incorrect markers after prior collection or visit")
	_check(_ids(world.get_node("Hud")._atlas._pins) == expected, "stale atlas")
	var after = journey.snapshot()
	_check(before.stones == after.stones, "inventory changed")
	_check(before.fog == after.fog, "terrain uncovered")
	if field == "b":
		# Stack the carried one, then verify the other marker follows the stone state.
		var plinth = world.piece("b_plinth")
		plinth.interact()
		second.interact()
		_check(second.state() == "carried" and other not in _ids(world.pins()), "pin in hand")
		world.drop_carried()
		await process_frame
		_check(second.state() == "rest" and _ids(world.pins()) == expected, "pin on ground")
		for marker in world.pins():
			if marker.id == other:
				_check(marker.pos.is_equal_approx(second.global_position), "wrong drop marker")
		second.interact()
		plinth.interact()
		await process_frame
		await process_frame
		_check(journey.stacked() == 2, "wrong stone stack")
		for id in [stone.id, other]:
			_check(id not in _ids(world.get_node("Hud")._atlas._pins), "pin on plinth")
	print("prior ", field, " ", before.carried, " stacked=", before.stacked, " errors=", errors)
	quit(1 if errors else 0)
