extends SceneTree
# Isolated contract probe. A synthetic row tests the real gate and loot before playthrough.
var reached := 0
var notes := []
var failures := 0
var checks := 0


func _initialize():
	call_deferred("_test")


func expect(ok: bool, what: String):
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", what)


func _test():
	var j = root.get_node("Journey")
	j.boss_reached.connect(func(): reached += 1)
	j.notice.connect(func(line): notes.append(line))
	var field := Node3D.new()
	root.add_child(field)
	var gate = load("res://src/props/gate.gd").new()
	var skirt = load("res://src/props/loot.gd").new()
	field.add_child(gate)
	field.add_child(skirt)
	gate.setup(field, {"id": "BOSS", "kind": "gate", "w": 5.0, "requires": ["skirt"]})
	skirt.setup(field, {"id": "f_skirt", "kind": "loot", "item": "skirt"})
	j.begin("f")
	j.arrive("EF")
	expect(j.stage == 2, "S2")
	expect(not j.choose_stage(1), "no title switch during play")
	expect(skirt.state() == "there" and "치마" in skirt.prompt(), "initial loot")
	gate.presence(true)
	expect(reached == 0 and notes.is_empty(), "on threshold not armed")
	j.mark("lesson","fire")
	j.mark("lesson","climb")
	j.mark("taken","f_gotgam")
	gate.presence(false)
	gate.presence(true)
	expect(reached == 0 and gate.state() == "shut" and notes.size() == 1 and "치마" in notes[0], "locked")
	skirt.interact()
	skirt.interact()
	expect(skirt.state() == "taken" and skirt.prompt().is_empty(), "removed")
	expect(notes.size() == 2 and "치마" in notes[1] and j.marked("taken", "f_skirt"), "once")
	expect(gate.state() == "open" and j.stacked() == 0 and j.carried() == "", "no stones needed")
	gate.presence(false)
	gate.presence(true)
	gate.presence(true)
	expect(reached == 1, "one invitation")
	j.begin("c")
	j.arrive("BC")
	expect(not j.marked("taken", "f_skirt") and j.stage == 1, "no leak")
	gate.row.requires = ["climb", "fire"]
	expect(gate.state() == "shut", "S1 locked")
	j.mark("lesson", "climb")
	expect(gate.state() == "shut", "S1 only climb")
	j.mark("lesson", "fire")
	expect(gate.state() == "open", "S1 both")
	j.begin("i")
	j.arrive("HI")
	gate.row.requires = ["trace_g", "trace_h", "trace_i"]
	expect(j.stage == 3 and gate.state() == "shut", "S3 locked")
	var pickups := []
	for id in ["i", "g", "h"]:
		var trace = load("res://src/props/loot.gd").new()
		field.add_child(trace)
		trace.setup(field, {"id": id + "_trace", "kind": "loot", "item": "trace_" + id})
		pickups.append(trace)
	for mask in 8:
		# Each subset starts with an empty slot. In-stage travel intentionally keeps prior clues.
		j.begin("c")
		j.arrive("BC")
		j.begin("i")
		j.arrive("HI")
		for n in 3:
			if mask & (1 << n):
				var count := notes.size()
				pickups[n].interact()
				pickups[n].interact()
				expect(notes.size() == count + 1 and pickups[n].state() == "taken", "unique clue")
		gate.presence(false)
		var before := reached
		gate.presence(true)
		gate.presence(true)
		expect(reached == before + int(mask == 7), "clue subset %d" % mask)
		expect((gate.state() == "open") == (mask == 7), "gate state")
		if mask != 7:
			for n in 3:
				var place: String = ["용추물목", "물안개골", "층층폭포"][n]
				expect((place in notes.back()) == ((mask & (1 << n)) == 0), "missing clue notice")
	print("STAGE_QUEST ", checks, " failures=", failures)
	quit(int(failures > 0))
