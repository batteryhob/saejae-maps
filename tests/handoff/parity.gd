extends SceneTree
## 통합 장면 비교. map_entered에서 첫 이동 직전의 장면을 읽는다. 출력 경로 뒤에 맵을 적으면 그 맵만 연다.
## 실화면 렌더러가 생성한 물도 포함한다. 인스턴스 번호와 자동 이름은 매번 달라지므로 제외한다.
var streams := {}
var counts := {}
var tagged := {}
var errors := []


func _initialize():
	RenderingServer.render_loop_enabled = false
	call_deferred("_run")


func put(key: String, data: Variant):
	if not streams.has(key):
		streams[key] = HashingContext.new()
		streams[key].start(HashingContext.HASH_SHA256)
	streams[key].update(var_to_bytes(data))


func paint(geom: Mesh, at: Node):
	if geom == null:
		errors.append("missing mesh %s" % at.get_path())
		return
	counts.meshes += 1
	put("meshes", [geom.get_class(), geom.get_surface_count()])
	for i in geom.get_surface_count():
		var arrays := geom.surface_get_arrays(i)
		if arrays.size() != Mesh.ARRAY_MAX or arrays[Mesh.ARRAY_VERTEX] == null or arrays[Mesh.ARRAY_VERTEX].is_empty():
			errors.append("missing vertices")
			continue
		put("meshes", geom.surface_get_primitive_type(i) if geom is ArrayMesh else Mesh.PRIMITIVE_TRIANGLES)
		put("meshes", arrays)
		counts.surfaces += 1
		counts.vertices += arrays[Mesh.ARRAY_VERTEX].size()
		if arrays[Mesh.ARRAY_INDEX] != null:
			counts.indices += arrays[Mesh.ARRAY_INDEX].size()
	if geom.get_faces().is_empty():  # 표면이 없거나 꼭짓점만 있으면 노드가 있어도 보이지 않는다
		errors.append("missing faces %s" % at.get_path())


func shape(s: Shape3D):
	counts.shapes += 1
	put("physics", [s.get_class(), s.margin, s.custom_solver_bias])
	if s is ConcavePolygonShape3D:
		var faces = s.get_faces()
		counts.faces += int(faces.size() / 3)
		put("physics", [s.backface_collision, faces])
	elif s is ConvexPolygonShape3D:
		put("physics", s.points)
	elif s is BoxShape3D:
		put("physics", s.size)
	elif s is CapsuleShape3D or s is CylinderShape3D:
		put("physics", [s.radius, s.height])
	elif s is SphereShape3D:
		put("physics", s.radius)
	else:
		errors.append("unknown shape " + s.get_class())


func walk(n: Node):
	if n is Node3D:
		counts.nodes3d += 1
		var id = n.get_meta("id", "")
		var kind = n.get_meta("kind", "")
		var named := str(n.name)
		if named.begins_with("@"):
			named = ""
		put("transforms", [counts.nodes3d, n.get_class(), n.get_child_count(), named, id, kind,
			n.transform, n.global_transform, n.visible, n.is_visible_in_tree(), n.process_mode])
		if n.is_in_group("piece"):
			if tagged.has(id) or id == "" or kind == "":
				errors.append("invalid piece " + str(id))
			tagged[id] = kind
		if n is CollisionObject3D:
			counts.colliders += 1
			put("physics", [counts.nodes3d, n.get_class(), n.global_transform, n.collision_layer, n.collision_mask,
				n.collision_priority, n.disable_mode, n.get_shape_owners().size()])
			if n is Area3D:
				put("physics", [n.monitoring, n.monitorable])
			for owner in n.get_shape_owners():
				put("physics", [n.shape_owner_get_transform(owner), n.is_shape_owner_disabled(owner), n.shape_owner_get_shape_count(owner)])
				for idx in n.shape_owner_get_shape_count(owner):
					shape(n.shape_owner_get_shape(owner, idx))
		if n is MeshInstance3D:
			put("meshes", [counts.nodes3d, n.global_transform])
			paint(n.mesh, n)
		if n is MultiMeshInstance3D:
			var multi = n.multimesh
			put("meshes", [counts.nodes3d, n.global_transform, multi.instance_count, multi.visible_instance_count])
			counts.multimesh_instances += multi.instance_count
			for i in multi.instance_count:
				put("meshes", multi.get_instance_transform(i))
			paint(multi.mesh, n)
	for child in n.get_children():
		walk(child)


func measure(world, journey):
	streams = {}
	counts = {"meshes": 0, "vertices": 0, "indices": 0, "surfaces": 0, "colliders": 0, "shapes": 0, "faces": 0,
		"nodes3d": 0, "multimesh_instances": 0, "pieces": 0, "props": 0, "anchors": 0}
	tagged = {}
	var snapshot: Dictionary = world.snapshot()
	if not snapshot.playable:
		errors.append("not playable")
	put("snapshot", [snapshot, journey.snapshot()])
	walk(world)
	counts.pieces = tagged.size()
	counts.props = world.get_node("Props").get_child_count()
	if counts.pieces != snapshot.pieces.size()+1:
		errors.append("piece count mismatch")
	put("ids", tagged)
	for group in ["floors", "walls", "solids", "links", "arenas", "props"]:
		for row in world.data.get(group, []):
			put("ids", [group, row.id, world.anchor(row.id)])
			counts.anchors += 1
			if group == "walls":
				for relief in row.get("relief", []):
					if relief.kind not in ["cone", "fan"]:
						put("ids", ["relief", relief.id, relief.kind])
						continue
					put("ids", ["relief", relief.id, relief.kind, world.anchor(relief.id)])
					counts.anchors += 1
	var hashes = {}
	for key in streams:
		hashes[key] = streams[key].finish().hex_encode()
	var ground = world.get_node("Pieces/ground/Skin")
	var water = ground.find_child("Yeoul" if world.data.map == "d" else "SummerWater", true, false)
	var planned := ResourceLoader.exists("res://maps/%s_water.gd" % world.data.map)
	if planned != (water is MeshInstance3D):
		errors.append("water mesh mismatch " + world.data.map)
	if counts.meshes == 0 or counts.faces == 0:
		errors.append("empty world")
	return {"counts": counts, "sha256": hashes, "entry": snapshot.entry, "water_mesh": water != null}


func _run():
	var args = OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path() or FileAccess.file_exists(args[0]):
		push_error("Provide one new, absolute output path")
		quit(1)
		return
	if DisplayServer.get_name() == "headless":
		push_error("Generated water requires a display")
		quit(1)
		return
	var journey = root.get_node("Journey")
	var keys := Array(args.slice(1))
	if keys.is_empty():
		for stage in journey.STAGES:
			keys += journey.STAGES[stage]
	var report = {}
	for key in keys:
		if change_scene_to_file("res://maps/%s.tscn" % key) != OK:
			quit(2)
			return
		await journey.map_entered
		if current_scene.data.map != key:
			errors.append("wrong map " + key)
		report[key] = measure(current_scene, journey)
		print("PARITY ", key, " ", report[key].counts)
		await process_frame
	if errors:
		push_error(str(errors))
		quit(3)
		return
	var f = FileAccess.open(args[0], FileAccess.WRITE)
	if f == null:
		push_error(error_string(FileAccess.get_open_error()))
		quit(4)
		return
	f.store_line(JSON.stringify(report, "  ", true))
	f.flush()
	var result := f.get_error()
	f.close()
	quit(0 if result == OK else 4)
