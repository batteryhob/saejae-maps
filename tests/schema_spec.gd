extends SceneTree
# Independent negative tests and audit output, read-only on submitted source.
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
		var ground = load("res://src/geo/ground.gd").new()
		ground.setup(data)
		errors = schema.check_built(data, ground)
		if errors.size() > 0:
			faults += 1
		print(letter, " built issues=", errors.size())
		for msg in errors:
			print("  ", msg)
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
			"untyped":
				trial["ridges"][0].pts = "incorrect"
			"bad coordinate":
				trial["ridges"][0].pts[0][0] = INF
		examples += 1
		if schema.check(trial).is_empty():
			print("UNCAUGHT ", problem)
			faults += 1
