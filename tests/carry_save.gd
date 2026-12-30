extends SceneTree
# Pure decoding only. Does not read or write the user's save.


func _initialize():
	var journey = load("res://src/journey.gd")
	var save = {"v": 1, "map": "b", "prayer": "b_prayer", "fog": {}, "stones": {},
		"marks": {"lesson": [], "taken": [], "found": [], "met": [], "hinted": []}}
	var tests = [
		[{}, true],
		[{"a_stone1": {"at": "ground", "map": "b", "pos": [4.0, 36.5, -246.0]}}, true],
		[{"a_stone1": {"at": "carried"}, "c_stone1": {"at": "plinth"}}, true],
		[{"a_stone1": {"at": "carried"}, "b_stone2": {"at": "carried"}}, false],
		[{"b_stone9": {"at": "carried"}}, false],
		[{"b_stone2": {"at": "waist"}}, false]
	]
	for i in tests.size():
		save.stones = tests[i][0]
		var decoded = journey._unpack(JSON.stringify(save))
		if (not decoded.is_empty()) != tests[i][1]:
			push_error("stone decode case %d failed" % i)
			quit(1)
			return
		if tests[i][1]:
			for id in save.stones:
				if decoded.stones[id].at != save.stones[id].at:
					quit(1)
					return
	save.stones = {}
	for key in save.marks:
		var cut = save.duplicate(true)
		cut.marks.erase(key)
		if not journey._unpack(JSON.stringify(cut)).is_empty():
			push_error("accepted a save without marks." + key)
			quit(1)
			return
	var wide = save.duplicate(true)
	wide.marks["extra"] = []
	if not journey._unpack(JSON.stringify(wide)).is_empty():
		push_error("accepted a save with an extra marks key")
		quit(1)
		return
	print("stone decode PASS ", tests.size(), ", missing marks refused ", save.marks.size(), ", extra marks key refused")
	quit()
