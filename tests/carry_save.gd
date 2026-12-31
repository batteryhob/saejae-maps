extends SceneTree
# Pure decoding only. Does not read or write the user's save.


func _initialize():
	var journey = load("res://src/journey.gd")
	var save = {"v": 1, "map": "b", "prayer": "b_prayer", "fog": {"a": [], "b": [], "c": []}, "stones": {},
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
	var ids := 0
	for stage in journey.STAGES:
		var count := _registered(journey, stage)
		if count == 0:
			quit(1)
			return
		ids += count
	print("stone decode PASS ", tests.size(), ", missing marks refused ", save.marks.size(), ", extra marks key refused, registered ids kept ", ids)
	quit()


# Every id the current maps can record survives decoding. One missing map, or one id or map the game no longer has, refuses the save.
# Returns the number of ids kept, 0 on failure.
func _registered(journey, stage) -> int:
	var kinds = {"loot": "taken", "fox": "found", "npc": "met", "hint": "hinted"}
	var full = {"v": 1, "map": "", "prayer": "", "fog": {}, "stones": {},
		"marks": {"lesson": ["climb"], "taken": [], "found": [], "met": [], "hinted": []}}
	for map in journey.STAGES[stage]:
		full.fog[map] = [10, 391]
		for row in load("res://maps/%s_data.gd" % map).get_script_constant_map()["DATA"].props:
			if kinds.has(row.kind):
				full.marks[kinds[row.kind]].append(row.id)
			elif row.kind == "prayer":
				full.map = map
				full.prayer = row.id
	var decoded = journey._unpack(JSON.stringify(full), stage)
	var count := 0
	for key in full.marks:
		if decoded.is_empty() or decoded.marks[key].keys() != full.marks[key]:
			push_error("stage %d lost a registered id in marks.%s" % [stage, key])
			return 0
		count += full.marks[key].size()
	var legacy = full.duplicate(true)
	var hints = {1:["a_hint4", "a_hint5", "a_hint6"], 2:["d_hint1"], 3:["g_hint2"], 4:["j_hint2"], 5:["m_hint1"]}
	legacy.marks.hinted.append_array(hints[stage])
	if stage == 1:
		legacy.marks.lesson.append("fire")
	if journey._unpack(JSON.stringify(legacy), stage).is_empty():
		push_error("stage %d refused an existing save" % stage)
		return 0
	var map = journey.STAGES[stage][0]
	var broken = {}
	if stage > 1:
		legacy.marks.lesson.append("fire")
		broken["foreign lesson"] = legacy
	for key in full.marks:
		for id in [map + "_removed", "zz_" + key, "zz", ""] + (["climb", full.marks.found[0]] if key in ["taken", "met", "hinted"] else []):
			var left = full.duplicate(true)
			left.marks[key].append(id)
			broken["marks.%s with '%s'" % [key, id]] = left
	for gone in journey.STAGES[stage]:
		var cut = full.duplicate(true)
		cut.fog.erase(gone)
		broken["fog without " + gone] = cut
	for id in ["zz", map + "_removed", "../main", ""]:
		var left = full.duplicate(true)
		left.fog[id] = [1]
		broken["fog with '%s'" % id] = left
	for title in broken:
		if not journey._unpack(JSON.stringify(broken[title]), stage).is_empty():
			push_error("stage %d accepted %s" % [stage, title])
			return 0
	return count
