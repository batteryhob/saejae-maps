extends SceneTree
# In seal/verify mode, instantiate off-tree so _ready never builds terrain or reads a save.
func _check_scene(id: String, data: Script) -> bool:
	var scene = load("res://maps/" + id + ".tscn")
	if not scene is PackedScene:
		push_error(id + " missing scene")
		return false
	var node = scene.instantiate()
	if node == null:
		push_error(id + " failed to instantiate")
		return false
	var root_script = node.get_script()
	var ok := true
	if not node is Node3D or root_script == null or root_script.resource_path != "res://src/map_root.gd":
		push_error(id + " root mismatch")
		ok = false
	elif node.get("data_script") != data:
		push_error(id + " data mismatch")
		ok = false
	node.free()
	return ok


func _initialize():
	var rows := []
	var paths := OS.get_cmdline_user_args()
	var bind := paths.has("--bind")
	for path in paths:
		if path == "--bind":
			continue
		var script = load("res://" + path)
		if script == null:
			quit(2)
			return
		var m: Dictionary = script.get_script_constant_map()["DATA"]
		if bind and not _check_scene(m.map, script):
			quit(2)
			return
		var props := {}
		for item in m.props:
			if item.id in props:
				push_error("Duplicate " + item.id)
				quit(2)
				return
			if item.kind != "npc" and item.has("role"):
				push_error("Unexpected role on " + item.id)
				quit(2)
				return
			props[item.id] = item.get("role", "npc") if item.kind == "npc" else item.kind
		var field := {"id":m.map, "name": m.title, "path":path, "portals":{},
				"stones":[], "foxes":[], "prayers":[], "plinths":[], "targets":[],
				"owned":[], "special":[], "npcs":{}, "walls":m.walls.size(), "arenas":m.arenas.size(), "routes":m.routes.size(),
				"beats":m.beats.size(), "grounds":[], "kicks":[], "items":{}, "gates":{}}
		for arena in m.arenas:
			field.grounds.append(arena.id)
		for item in m.props:
			if item.kind in ["start", "gate"]:
				field.special.append(item.id)
			elif item.kind != "portal":
				field.owned.append(item.id)
			# Anything bound to an arena is a kick prop, except the training targets.
			if item.has("arena") and item.kind != "dummy":
				field.kicks.append([item.id, item.kind, item.arena])
			match item.kind:
				"loot": field.items[item.id] = item.item
				"gate": field.gates[item.id] = item.requires
				"npc": field.npcs[item.id] = props[item.id]
				"stone": field.stones.append(item.id)
				"prayer": field.prayers.append(item.id)
				"plinth": field.plinths.append(item.id)
				"portal": field.portals[item.id] = item.to
				"fox":
					field.foxes.append(item.id)
					for key in item.reveals:
						field.targets.append([key, props.get(key, "missing")])
		rows.append(field)
	print("STAGE_DATA " + JSON.stringify(rows))
	quit()
