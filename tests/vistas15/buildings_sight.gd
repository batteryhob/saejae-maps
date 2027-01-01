extends SceneTree
## Geometry triage only. Does not move the camera or replace the GL pixel tests.
## godot --headless --path GAME --script /abs/buildings_sight.gd -- CHECKS OUT [abcdefghijklmno]
## Or call load_references(CHECKS) once and inspect(stage, refs) after playable, before moving props.

const MAPS := "abcdefghijklmno"
const COUNT := 349


static func load_references(checks: String) -> Dictionary:
	var refs := {}
	var pairs := {}
	for name in ["gl-weather.json", "gl-coal.json"]:
		var data = JSON.parse_string(FileAccess.get_file_as_string(checks.path_join(name)))
		if not data is Dictionary or not data.get("targets") is Array:
			push_error("Missing or invalid " + name)
			return {}
		for row: Dictionary in data.targets:
			var key: String = row.map
			if (key in "jkl") != (name == "gl-coal.json"):
				continue
			if pairs.has(row.pair) or not row.pair.begins_with(key + "_") or not row.has("first"):
				push_error("Duplicate or invalid pair " + row.pair)
				return {}
			pairs[row.pair] = true
			if not refs.has(key):
				refs[key] = []
			refs[key].append(row)
	if pairs.size() != COUNT or refs.size() != MAPS.length():
		push_error("Incomplete reference set")
		return {}
	return refs


static func inspect(stage, refs: Dictionary) -> Dictionary:
	var key: String = stage.data.map
	if not stage.snapshot().playable or not refs.has(key):
		push_error("Need a playable map and reference set for " + key)
		return {}
	var roots := {}
	var cave := stage.get_node_or_null("Pieces/%s_cave/Skin" % key) as Node
	var plinth := stage.get_node_or_null("Props/%s_plinth/Skin" % key) as Node
	roots["cave"] = cave if cave and cave.has_node("Mountainside") else null
	roots["plinth"] = plinth if plinth and plinth.has_node("Seonang") else null
	if key == "c":
		roots["gate"] = stage.get_node_or_null("Props/BOSS/Skin/Tower")
	if key in "filo":
		var gate := stage.get_node_or_null("Props/BOSS/Skin") as Node
		roots["gate"] = gate if gate and gate.has_node("Tower") else null
	for link: Dictionary in stage.data.links:
		if ResourceLoader.exists("res://art/%s/%s.tscn" % [key, link.id]):
			var model := "Span" if link.id in ["k_l1", "k_l2"] else "Masonry"
			roots[link.id] = stage.get_node_or_null("Pieces/%s/Skin/%s" % [link.id, model])
	if ResourceLoader.exists("res://pieces/%s/annex.tscn" % key):
		roots["pavilion"] = null
		for child in stage.get_children():
			if child.scene_file_path in ["res://jeongja/jeongja.tscn", "res://jeongja/jeongja_d.tscn"]:
				roots["pavilion"] = child.get_node_or_null("Structure")
	for prop: Dictionary in stage.data.props:
		if prop.kind == "stone":
			roots[prop.id] = stage.get_node_or_null("Props/%s/Skin" % prop.id)
			roots["shrine/" + prop.id] = stage.get_node_or_null("Pieces/ground/Skin/Shrines/" + prop.id)
	var shapes := []
	var counts := {}
	var missing := []
	for id: String in roots:
		var before := shapes.size()
		if roots[id]:
			_collect(roots[id], id, shapes)
		counts[id] = shapes.size() - before
		if not counts[id]:
			missing.append(id)
	var cache := {}
	var rows := []
	var candidates := []
	for row: Dictionary in refs[key]:
		var aim: String = row.pair.get_slice("-", 1)
		var frames := {}
		for frame in ["first", "best"]:
			if row.has(frame):
				frames[frame] = _probe(row[frame], aim, shapes, cache)
				if not frames[frame].is_empty() and row.pair not in candidates:
					candidates.append(row.pair)
		rows.append({"pair":row.pair, "target":aim, "hits":frames})
	return {"map":key, "source":"gl-coal.json" if key in "jkl" else "gl-weather.json",
		"draws":counts, "missing":missing, "pairs":rows.size(), "candidates":candidates, "rows":rows}


# Keep building surfaces separate from outlines, candle effects, painted soil and plants.
static func _collect(node: Node, id: String, shapes: Array) -> void:
	if node.name in [&"Meok", &"Fringe", &"Candles", &"GroundWear"] or node.name.begins_with("Flame"):
		return
	if node is MeshInstance3D and node.mesh and node.is_visible_in_tree():
		_add(shapes, id, node, node.mesh, node.global_transform)
	if node is MultiMeshInstance3D and node.name == &"Pads" and node.is_visible_in_tree():
		var pads: MultiMesh = node.multimesh
		for i in pads.instance_count:
			_add(shapes, id, node, pads.mesh, node.global_transform * pads.get_instance_transform(i))
	for child in node.get_children():
		_collect(child, id, shapes)


static func _add(shapes: Array, id: String, node: Node, mesh: Mesh, world: Transform3D) -> void:
	shapes.append({"id":id, "node":str(node.get_path()), "mesh":mesh, "local":world.affine_inverse(),
		"bounds":(world * mesh.get_aabb()).grow(0.001)})


static func _role(id: String, aim: String) -> String:
	if id == aim or (id == "gate" and aim == "BOSS"):
		return "target"
	if id == "cave" and aim.ends_with("_cave") or id == "plinth" and aim.ends_with("_plinth"):
		return "target"
	if id == "shrine/" + aim or (id == "cave" and aim.ends_with("_prayer")):
		return "target_surround"
	return "other"


# Ray 0 is the recorded mark. 1..8 sample a disk at 75% of the recorded radius.
# Keep all crossed buildings, including a target's own housing, rather than only the nearest.
static func _probe(frame: Dictionary, aim: String, shapes: Array, cache: Dictionary) -> Dictionary:
	var a: Array = frame.camera
	var b: Array = frame.mark
	var eye := Vector3(a[0], a[1], a[2])
	var mark := Vector3(b[0], b[1], b[2])
	var axis := eye.direction_to(mark)
	var side := axis.cross(Vector3.UP if absf(axis.y) < 0.99 else Vector3.RIGHT).normalized()
	var hits := {}
	for i in 9:
		var end := mark
		if i:
			end += side.rotated(axis, (i-1)*TAU/8.0) * (0.75 * frame.mark_r_m)
		for shape: Dictionary in shapes:
			if shape.bounds.intersects_segment(eye, end) == null:
				continue
			var mesh: Mesh = shape.mesh
			if not cache.has(mesh):
				var triangles := TriangleMesh.new()
				if not triangles.create_from_faces(mesh.get_faces()):
					push_error("Invalid building triangles " + shape.node)
					continue
				cache[mesh] = triangles
			var local: Transform3D = shape.local
			var shell: TriangleMesh = cache[mesh]
			var hit := shell.intersect_segment(local * eye, local * end)
			if hit.is_empty():
				continue
			var id: String = shape.id
			if not hits.has(id):
				hits[id] = {"role":_role(id, aim), "rays":[], "near_m":INF}
			var group: Dictionary = hits[id]
			if i not in group.rays:
				group.rays.append(i)
			var distance := eye.distance_to(local.affine_inverse() * hit.position)
			if distance < group.near_m:
				group.near_m = distance
				group.nearest = shape.node
	return hits


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or args.size() > 3 or DirAccess.make_dir_recursive_absolute(args[1]) != OK:
		quit(2)
		return
	var refs := load_references(args[0])
	var keys := args[2] if args.size() == 3 else MAPS
	if refs.is_empty() or keys.is_empty():
		quit(2)
		return
	var incomplete := false
	for key in keys:
		if not refs.has(key) or change_scene_to_file("res://maps/%s.tscn" % key) != OK:
			quit(2)
			return
		await scene_changed
		var stage = current_scene
		if not stage.snapshot().playable:
			await stage.playable
		await physics_frame
		var result := inspect(stage, refs)
		var file := FileAccess.open(args[1].path_join(key + ".json"), FileAccess.WRITE)
		if result.is_empty() or not file:
			quit(3)
			return
		file.store_line(JSON.stringify(result))
		file.close()
		print("SIGHT ", key, " pairs ", result.pairs, " missing ", result.missing, " review ", result.candidates)
		incomplete = incomplete or not result.missing.is_empty()
	quit(1 if incomplete else 0)
