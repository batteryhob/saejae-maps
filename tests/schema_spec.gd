extends SceneTree
# Independent negative tests, a climbing carry test and audit output, read-only on submitted source.
var faults := 0
var schema
var examples := 0


func _initialize():
	call_deferred("_test")


func _test():
	schema = load("res://src/schema.gd")
	var label := OS.get_environment("QA_MAP")
	var letters: Array = (
		(["a", "b", "c"] if label == "all" else [label])
	)
	var list := []
	for letter in letters:
		var path: String = (
			"res://maps/" + letter + "_data.gd"
		)
		var data: Dictionary = load(path).get_script_constant_map()["DATA"]
		list.append(data)
		var errors: PackedStringArray = schema.check(data)
		print(letter, " structure issues=", errors.size())
		for msg in errors:
			print("  ", msg)
		if not errors.is_empty():
			faults += 1
			continue
		negative_tests(data)
		guide_tests(data)
		var ground = load("res://src/geo/ground.gd").new()
		ground.setup(data)
		errors = schema.check_built(data, ground)
		if errors.size() > 0:
			faults += 1
		print(letter, " built issues=", errors.size())
		for msg in errors:
			print("  ", msg)
		if errors.is_empty():
			carry_tests(data, ground)
		for msg in schema.report(data, ground):
			print("estimate ", msg)
	if label == "all":
		var issues: PackedStringArray = schema.check_stage(list)
		for msg in issues:
			print("stage ", msg)
		faults += int(issues.size() > 0)
		if issues.is_empty():
			var missing = list.duplicate()
			missing.pop_back()
			check_stage(missing, "missing map")
			check_stage([list[0], list[0], list[0]], "duplicate map")
			var broken = list.duplicate(true)
			for prop in broken[0].props:
				if prop.kind == "portal":
					prop.to = "c"
			check_stage(broken, "unpaired")
			var extra = list.duplicate(true)
			var bonus = {}
			for prop in extra[0].props:
				if prop.kind == "stone":
					bonus = prop.duplicate(true)
			bonus.id = "a_supernumerary"
			extra[0].props.append(bonus)
			check_stage(extra, "more than four stones")
	print("SCHEMA_UNIT negative examples=", examples, " faults=", faults)
	quit(int(faults > 0))


func check_stage(rows: Array, label: String):
	examples += 1
	if schema.check_stage(rows).is_empty():
		faults += 1
		print("UNCAUGHT ", label)


# A stone may go over a wall, and by more than one way. Every way still has to connect on the ground.
func carry_tests(data: Dictionary, ground):
	var climb := climbing_carry(data)
	var errors: PackedStringArray = schema.check(climb)
	errors.append_array(schema.check_built(climb, ground))
	print(data.map, " climbing carry issues=", errors.size())
	for msg in errors:
		print("  ", msg)
	faults += int(not errors.is_empty())

	var leap: Dictionary = data.duplicate(true)
	leap.routes.append({"id": data.map + "_leap", "kind": "carry",
		"via": [props_of(leap, "stone")[0].id, leap.walls[0].id, props_of(leap, "plinth")[0].id]})
	errors = schema.check(leap)
	if not errors.is_empty():
		faults += 1
		print("REFUSED optional second carry over a wall")
		for msg in errors:
			print("  ", msg)
	examples += 1
	if schema.check_built(leap, ground).is_empty():
		faults += 1
		print("UNCAUGHT disconnected second carry")


# A main route that passed already climbs a wall on this ground.
# With the stones at its first door and the plinth at its last, the same path carries them.
func climbing_carry(data: Dictionary) -> Dictionary:
	var trial: Dictionary = data.duplicate(true)
	var main: Array = trial.routes.filter(func(row): return row.kind == "main")[0].via
	var doors := {}
	for prop in trial.props:
		if prop.id in [main[0], main[-1]]:
			doors[prop.id] = prop.pos
	var stones := props_of(trial, "stone")
	var plinth: Dictionary = props_of(trial, "plinth")[0]
	var moved: Array = stones.map(func(stone): return stone.id) + [plinth.id]
	trial["routes"] = trial.routes.filter(func(row): return not row.via.any(func(id): return id in moved))
	plinth["pos"] = doors[main[-1]]
	for stone in stones:
		stone["pos"] = doors[main[0]]
		trial.routes.append({"id": stone.id + "_climb", "kind": "carry",
			"via": [stone.id] + main.slice(1, -1) + [plinth.id]})
	return trial


func props_of(data: Dictionary, kind: String) -> Array:
	return data.props.filter(func(prop): return prop.kind == kind)


# The fox marks exactly two places of its own map, each a stone or an npc.
# A has one artisan, C one midboss marker and B no npc.
func guide_tests(data: Dictionary):
	var pair: Array = props_of(data, "fox")[0].reveals
	var foreign: String = "b_stone1" if data.map == "a" else "a_stone1"
	var tellings := [[], [pair[0]], [pair[0], pair[0]], pair + [pair[0]], [pair[0], foreign]]
	for kind in ["prayer", "plinth", "loot"]:
		for prop in props_of(data, kind):
			tellings.append([pair[0], prop.id])
	for told in tellings:
		refuse_field(data, "fox", "reveals", told)

	var crowded: Dictionary = data.duplicate(true)
	crowded.props.append({"id": data.map + "_extra", "kind": "npc", "pos": props_of(data, "prayer")[0].pos,
		"role": "artisan", "lines": ["extra"]})
	refuse(crowded, data.map + ".npc", "one npc too many")
	for npc in props_of(data, "npc"):
		var empty: Dictionary = data.duplicate(true)
		empty["props"] = empty.props.filter(func(prop): return prop.kind != "npc")
		refuse(empty, data.map + ".npc", "missing npc")
		refuse_field(data, "npc", "role", "midboss" if npc.role == "artisan" else "artisan")
		refuse_field(data, "npc", "role", "merchant")
		refuse_field(data, "npc", "lines", [])


func refuse_field(data: Dictionary, kind: String, field: String, value: Variant):
	var trial: Dictionary = data.duplicate(true)
	var prop: Dictionary = props_of(trial, kind)[0]
	prop[field] = value
	refuse(trial, "%s.%s" % [prop.id, field], "%s %s" % [field, value])


# The error has to name the broken field. Another rule failing by accident does not count.
func refuse(trial: Dictionary, where: String, label: String):
	examples += 1
	var errors: PackedStringArray = schema.check(trial)
	if not Array(errors).any(func(msg): return msg.begins_with(where + ": ")):
		faults += 1
		print("UNCAUGHT ", trial.map, " ", label, " at ", where, " ", errors)


func negative_tests(data: Dictionary):
	if data.get("ridges", []).is_empty():
		print("QA FAILURE: no authored ridges in current build of ",data.map)
		faults += 1
		return
	for problem in [
		"unknown key",
		"no default",
		"duplicate",
		"unknown reward",
		"bad floor",
		"bad wall",
		"broken arena",
		"missing routes",
		"stone without carry",
		"carry to nowhere",
		"repeated carry",
		"climbing return",
		"untyped",
		"bad coordinate"
	]:
		var trial = data.duplicate(true)
		match problem:
			"unknown key":
				trial["unexpected"] = true
			"no default":
				trial["default_entry"] = "absent"
			"duplicate":
				trial["props"].append(trial["props"][0].duplicate(true))
			"unknown reward":
				for prop in trial.props:
					if prop.kind == "fox":
						prop.reveals = ["missing_reward"]
			"bad floor":
				trial["floors"][0].kind = "unknown"
			"bad wall":
				trial["walls"][0].line = []
			"broken arena":
				trial["arenas"][0].floor = "absent"
			"missing routes":
				trial["routes"] = []
			"stone without carry":
				trial["routes"] = trial.routes.filter(func(row): return row.kind != "carry")
			"carry to nowhere":
				for row in trial.routes:
					if row.kind == "carry":
						row.via.pop_back()
			"repeated carry":
				for row in data.routes:
					if row.kind == "carry":
						var again: Dictionary = row.duplicate(true)
						again["id"] = row.id + "_again"
						trial.routes.append(again)
			"climbing return":
				for row in trial.routes:
					if row.kind == "return":
						row.via.insert(1, trial.walls[0].id)
			"untyped":
				trial["ridges"][0].pts = "incorrect"
			"bad coordinate":
				trial["ridges"][0].pts[0][0] = INF
		examples += 1
		if schema.check(trial).is_empty():
			print("UNCAUGHT ", problem)
			faults += 1
