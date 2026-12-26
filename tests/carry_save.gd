extends SceneTree
# Pure decoding only. Does not read or write the user's save.


func _initialize():
	var journey = load("res://src/journey.gd")
	var save = {"v": 1, "map": "b", "prayer": "b_prayer", "fog": {}, "marks": {}, "stones": {}}
	for key in journey.MARKS:
		save.marks[key] = []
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
	print("stone decode PASS ", tests.size())
	quit()
