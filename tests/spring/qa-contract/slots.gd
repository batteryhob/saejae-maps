extends SceneTree
# A separate temporary profile is mandatory. This probes state ownership, not gameplay.
var j
var checks := 0
var failures := 0
var fields := {}


func _initialize():
	call_deferred("_test")


func expect(ok: bool, label: String):
	checks += 1
	if not ok:
		print("FAIL ", label)
		failures += 1


func first_prop(key: String, kind: String) -> String:
	for row in fields[key].props:
		if row.kind == kind:
			return row.id
	return ""


func _test():
	if OS.get_environment("SAEJAE_SCRATCH") != OS.get_user_data_dir():
		print("Temporary profile required")
		quit(2)
		return
	j = root.get_node("Journey")
	var skirt := ""
	for letter in "abcdefghi":
		fields[letter] = load("res://maps/" + letter + "_data.gd").get_script_constant_map()["DATA"]
		for row in fields[letter].props:
			if row.get("item") == "skirt":
				skirt = row.id
	expect(j.stage == 2, "CLI stage")
	expect(skirt != "", "skirt exists")
	var saved := {}
	for key in ["a", "d", "g", "b", "e", "h", "c", "f", "i"]:
		var other: String = "d" if key in "abc" else "a"
		var stage := 1 if key in "abc" else (2 if key in "def" else 3)
		var path := "user://s%d.json" % stage
		j.begin(key)
		j.arrive(fields[key].default_entry)
		expect(j.stage == stage, key + " stage")
		expect(j.carried() == "" and j.stacked() == 0, key + " no stale stones")
		expect(not j.marked("taken", skirt), key + " no stale quest")
		expect(j.revealed(key).is_empty(), key + " no stale fog")
		j.lift(first_prop(key, "stone"))
		j.reveal(key, PackedInt32Array([10, 391]))
		j.mark("found", first_prop(key, "fox"))
		if stage == 2:
			j.mark("taken", skirt)
		elif stage == 3:
			j.mark("taken", key + "_trace")
		j.pray(first_prop(key, "prayer"))
		expect(j.has_save(), key + " saved")
		var text := FileAccess.get_file_as_string(path)
		var data = JSON.parse_string(text)
		if not data is Dictionary:
			print("FAIL ", path)
			quit(1)
			return
		expect(data.map == key and data.prayer == first_prop(key, "prayer"), key + " location")
		expect(data.stones.get(first_prop(key, "stone"), {}).get("at") == "carried", key + " stone")
		expect(data.marks.taken.has(skirt) == (stage == 2), key + " quest")
		expect(data.marks.taken.has(key + "_trace") == (stage == 3), key + " clue")
		expect(data.fog[key].size() == 2 and not data.fog.has(other), key + " fog")
		expect(not FileAccess.file_exists(path + ".tmp"), key + " committed")
		for foreign in saved:
			if foreign == stage:
				continue
			var other_path := "user://s%d.json" % foreign
			expect(saved[foreign] == FileAccess.get_file_as_string(other_path), key + " other save unchanged")
			_write(path, saved[foreign])
			expect(not j.has_save(), key + " cross-stage save rejected")
			_write(path, text)
			expect(j.has_save(), key + " restored")
		saved[stage] = text
		var corrupt: Dictionary = data.duplicate(true)
		corrupt.stones = {first_prop(other, "stone"): {"at": "carried"}}
		_write(path, JSON.stringify(corrupt))
		expect(not j.has_save(), key + " rejects foreign stone")
		corrupt = data.duplicate(true)
		corrupt.marks.extra = []
		_write(path, JSON.stringify(corrupt))
		expect(not j.has_save(), key + " rejects extra marks key")
		_write(path, text)
		DirAccess.rename_absolute(path, path + ".tmp")
		expect(not j.has_save(), key + " ignores uncommitted temp")
		DirAccess.rename_absolute(path + ".tmp", path)
		expect(j.has_save(), key + " reads committed save")
	print("STAGE_SLOTS ", checks, " failures=", failures)
	quit(int(failures > 0))


func _write(path: String, text: String):
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
