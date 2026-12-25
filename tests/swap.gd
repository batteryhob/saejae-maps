extends SceneTree
## Confirm that three representative art substitutions change visuals alone.
## No original model, game save, or imported files are necessary.

var game
var failed := 0


func _initialize():
	call_deferred("go")


func check(ok, what):
	if not ok:
		failed += 1
	print("PASS " if ok else "FAIL ", what)


func shown(node):
	if node is MultiMeshInstance3D:
		return node.multimesh.mesh
	return node.mesh


func snapshot():
	var solids = []
	for body in game.find_children("*", "StaticBody3D", true, false):
		var parts = []
		for owner in body.get_shape_owners():
			parts.append(body.shape_owner_get_transform(owner))
			for idx in body.shape_owner_get_shape_count(owner):
				parts.append(body.shape_owner_get_shape(owner, idx).get_rid())
		solids.append([body.get_rid(), body.global_transform, body.collision_layer, parts])
	var handles = []
	for hold in game.terrain.ledges:
		handles.append([hold.id, hold.xf])
	var data = game.state
	return [
		solids,
		handles,
		data.carried,
		data.placed.duplicate(),
		data.checkpoint,
		data.found.duplicate(),
		data.done.duplicate(),
		data.fog.get_data()
	]


func go():
	game = load("res://main.tscn").instantiate()
	game.save_path = ""
	# In the handoff example, the new mesh is applied at Main.ready, before
	# the deferred blockout override. Its own paint must remain visible.
	var initial = BoxMesh.new()
	initial.size = Vector3(0.25, 0.25, 0.25)
	initial.material = StandardMaterial3D.new()
	game.ready.connect(
		func(): check(game.dressing.looks.replace("rock", [initial]), "install at ready")
	)
	root.add_child(game)
	current_scene = game
	for i in 12:
		await physics_frame
	var looks = game.dressing.looks
	var early_rocks = get_nodes_in_group("look_rock")
	var early_ok = true
	var close_count = 0
	for node in early_rocks:
		if node.visibility_range_begin == 0.0:
			close_count += 1
			if shown(node) != initial or node.material_override != null:
				early_ok = false
	check(early_ok and close_count > 0, "custom material survives initial blockout")
	looks.restore("rock")
	if not OS.get_cmdline_user_args().has("--proxies"):
		var neutral = true
		for node in early_rocks:
			var paint = node.material_override
			if not paint is ShaderMaterial or paint.get_shader_parameter("tone") == null:
				neutral = false
		check(neutral, "early replacement restores neutral near and far materials")
	var before = snapshot()
	check(not before[0].is_empty() and before[1].size() >= 59, "collision and hold baseline")
	var replacement = ArrayMesh.new()
	var cube = BoxMesh.new()
	cube.size = Vector3(0.25, 0.25, 0.25)
	replacement.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, cube.surface_get_arrays(0))
	for kind in ["pine", "rock", "house"]:
		var members = get_nodes_in_group("look_" + kind)
		check(looks.count(kind) > 0 and members.size() == looks.count(kind), kind + " slots")
		var saved = []
		for node in members:
			saved.append(
				[
					shown(node),
					node.global_transform,
					node.visibility_range_begin,
					node.visibility_range_end,
					node.material_override
				]
			)
		check(
			looks.replace(kind, [replacement], null if kind == "house" else replacement),
			kind + " replacement"
		)
		var intact = true
		for i in members.size():
			var node = members[i]
			var sample = saved[i]
			if (
				shown(node) != replacement
				or node.global_transform != sample[1]
				or node.visibility_range_begin != sample[2]
				or node.visibility_range_end != sample[3]
			):
				intact = false
		check(intact, kind + " visuals only, stable placements and LOD")
		check(snapshot() == before, kind + " bodies, anchors, discovery and progress unchanged")
		looks.restore(kind)
		for i in members.size():
			if shown(members[i]) != saved[i][0] or members[i].material_override != saved[i][4]:
				intact = false
		check(intact, kind + " restore geometry and material")
		if kind != "house":
			var near_only = looks.replace(kind, [replacement])
			var far_count = 0
			for i in members.size():
				if members[i].visibility_range_begin > 0.0:
					far_count += 1
					if (
						shown(members[i]) != saved[i][0]
						or members[i].material_override != saved[i][4]
					):
						near_only = false
			check(near_only and far_count > 0, kind + " near replacement keeps distant defaults")
			looks.restore(kind)
		check(snapshot() == before, kind + " restoration preserves physics and progress")
	print("VERDICT failed=", failed, " bodies=", before[0].size(), " grips=", before[1].size())
	quit(failed)
