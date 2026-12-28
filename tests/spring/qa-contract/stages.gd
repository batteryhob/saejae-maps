extends SceneTree
# Stage-local integrity and cross-stage isolation. No production scripts are modified.

var schema
var failures := 0
var checks := 0

func _initialize():
	call_deferred("_test")


func expect(condition: bool, tag: String):
	checks += 1
	if not condition:
		print("FAIL ", tag)
		failures += 1


func group(ids: String) -> Array:
	var result := []
	for id in ids:
		var script = load("res://maps/%s_data.gd" % id)
		var data: Dictionary = script.get_script_constant_map()["DATA"]
		result.append(data)
		var issues = schema.check(data)
		for issue in issues:
			print(issue)
		expect(issues.is_empty(), id + " structure")
	return result


func wrong(rows: Array, tag: String):
	expect(not schema.check_stage(rows).is_empty(), tag)


func invalid_field(field: Dictionary, label: String):
	expect(not schema.check(field).is_empty(), field.map + " " + label)


# A bad next point must produce the existing map error without a script error in the turn calculation.
func broken_coordinates(cohort: Array):
	for spec in [["ridges", "pts", 2], ["floors", "poly", 1], ["walls", "line", 1]]:
		var group_name: String = spec[0]
		var key: String = spec[1]
		var index: int = cohort[0][group_name].find_custom(func(row): return row.get(key, []).size() > 4)
		if index < 0:
			expect(false, "missing coordinate fixture " + key)
			continue
		var size: int = cohort[0][group_name][index][key].size()
		for i in [floori(size / 2.0), size - 1]:
			var text: Array = cohort[0][group_name][index][key][i].duplicate()
			text[spec[2]] = "x"
			for invalid in [null, [0], text]:
				var trial := cohort.duplicate(true)
				trial[0][group_name][index][key][i] = invalid
				var issues: PackedStringArray = schema.check(trial[0])
				expect(not issues.is_empty() and schema.check_stage(trial) == issues, "%s[%s]" % [key, i])


func _test():
	schema = load("res://src/schema.gd")
	var first := group("abc")
	broken_coordinates(first)
	var second := group("def")
	var third := group("ghi")
	for cohort in [first, second, third]:
		var issues = schema.check_stage(cohort)
		for issue in issues:
			print(issue)
		expect(issues.is_empty(), cohort[0].map + " complete")
		wrong(cohort.slice(1), "missing")
		wrong([cohort[0], cohort[0], cohort[2]], "duplicate")
		var one_way = cohort.duplicate(true)
		for prop in one_way[1].props:
			if prop.kind == "portal":
				prop.to = cohort[1].map
		wrong(one_way, "asymmetric")
		for field in cohort:
			var alien: Dictionary = field.duplicate(true)
			for prop in alien.props:
				if prop.kind in ["fire", "kickrock", "splash"]:
					prop.kind = "kickrock" if prop.kind == "fire" else "fire"
			invalid_field(alien, "foreign kick prop")
			var split: Dictionary = field.duplicate(true)
			for prop in split.props:
				if prop.kind == "portal":
					prop.to = "a" if field.map in "def" else "d"
					break
			invalid_field(split, "foreign neighbor")
			var stolen: Dictionary = field.duplicate(true)
			for prop in stolen.props:
				if prop.kind == "fox":
					prop.reveals = [prop.reveals[0], prop.reveals[0]]
			invalid_field(stolen, "repeat fox pin")
			if field.map in "cfi":
				var bypass: Dictionary = field.duplicate(true)
				for prop in bypass.props:
					if prop.kind == "gate":
						prop.requires = ["skirt"] if field.map == "c" else ["fire", "climb"]
				invalid_field(bypass, "foreign gate")
	wrong([first[0], second[1], third[2]], "mixed nine")
	for field in third:
		var changed: Dictionary = field.duplicate(true)
		for prop in changed.props:
			if prop.id == field.map + "_trace":
				prop.item = "herb"
		invalid_field(changed, "missing trace")
	wrong(first + second, "mixed six")
	wrong([first[0], second[1], second[2]], "mixed three")
	var absent := second.duplicate(true)
	var count := 0
	var roles := []
	var stones := 0
	for field in absent:
		for prop in field.props:
			if prop.get("item") == "skirt":
				count += 1
				expect(prop.id == field.map + "_skirt" and prop.kind == "loot", "quest id")
				prop.item = "herb"
			if prop.kind == "npc":
				roles.append(prop.role)
			if prop.kind == "stone":
				stones += 1
	expect(count == 1, "one quest pickup")
	roles.sort()
	expect(roles == ["artisan", "midboss"] and stones == 4, "content")
	wrong(absent, "missing quest pickup")
	var doubled := second.duplicate(true)
	for field in doubled:
		for prop in field.props:
			if prop.kind == "npc":
				prop.role = "artisan"
	wrong(doubled, "no midboss")
	print("STAGE_INTEGRITY ", checks, " failures=", failures)
	quit(int(failures > 0))
