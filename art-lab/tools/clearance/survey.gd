extends SceneTree
## Capture the actual inputs to MultiMesh. The dummy rendering server returns
## identity transforms on readback. D's streamed tiles are expanded below.
var assets := {}
var rows := []
var out: FileAccess

func _initialize():
	# Never certify a test-only early ledger inherited from a shell session.
	for key in ["D_ECO", "D_CORD", "D_SHELTER", "D_RANGES"]:
		OS.set_environment(key, "on")
	OS.set_environment("D_STYLE", "light")
	_run.call_deferred()

func survey_instance(key: String, mesh: Mesh, pose: Transform3D, data: Color, stone: bool,
		crest := false, locked := false):
	# A contact bake needs only a pose and the mesh bounds. Skip the
	# collision snapshots and keep the original solver format untouched.
	if not out:
		if not assets.has(mesh):
			assets[mesh] = assets.size()
	elif not assets.has(mesh):
		assets[mesh] = assets.size()
		out.store_32(int(stone))
		out.store_32(mesh.get_surface_count())
		for i in mesh.get_surface_count():
			var a := mesh.surface_get_arrays(i)
			var vertices: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var mat := mesh.surface_get_material(i) as ShaderMaterial
			var shader := mat.shader.resource_path if mat and mat.shader else ""
			out.store_pascal_string(shader)
			out.store_32(vertices.size())
			out.store_buffer(vertices.to_byte_array())
			out.store_32(idx.size())
			out.store_buffer(idx.to_byte_array())
			if not stone:
				var colors: PackedColorArray = a[Mesh.ARRAY_COLOR]
				out.store_buffer(colors.to_byte_array())
				if shader.ends_with("/snow/leaves.gdshader"):
					var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
					out.store_buffer(uv.to_byte_array())
	rows.append([key, assets[mesh], pose, data, stone, crest, locked])

func _ledger(layer):
	# A complete pass over each display distance, independent of player motion.
	var batch := Node3D.new()
	batch.set_meta(&"survey", true)
	for lod in 3:
		var tables := {}
		for key in layer.ledger:
			var id = key.split(",")
			layer.plant_rows(tables, Vector2i(int(id[0]), int(id[1])), lod)
		if lod > 0:
			for key in tables.keys():
				if key.get_slice("_",0) in layer.STONES:
					tables.erase(key)
		layer.commit(batch, tables)
	batch.free()
	var grotto = layer.shelter.get_node("JointedStone")
	survey_instance("grotto", grotto.mesh, grotto.global_transform, Color.BLACK, true, false, true)

func _run():
	var args := OS.get_cmdline_user_args()
	var id := args[0]
	var contacts := args.size() == 3 and args[1] == "--contact"
	if not contacts:
		out = FileAccess.open(args[1], FileAccess.WRITE)
		if not out:
			push_error("Cannot write placement survey " + args[1])
			quit(1)
			return
		out.store_32(0)
	if change_scene_to_file("res://maps/%s.tscn" % id) != OK:
		quit(2)
		return
	await scene_changed
	var stage = current_scene
	if not stage.snapshot().playable:await stage.playable
	for tick in 5:await physics_frame
	var skin = stage.piece("ground").get_node("Skin")
	if stage.data.map != id or not (skin.has_node("Dressing") or skin.has_node("SeasonStudy")):
		push_error("Missing or unexpected placement host for " + id)
		quit(3)
		return
	if skin.has_node("Dressing"):_ledger(skin.get_node("Dressing"))
	if contacts:
		var writer = load(get_script().resource_path.get_base_dir().path_join("contact.gd"))
		if writer.bake(args[2], stage, assets, rows) != OK:
			push_error("Could not save final ground contacts " + id)
			quit(4)
			return
		quit()
		return
	for part in stage.get_node("Pieces").get_children():
		var kind = part.get_meta("kind","")
		if kind not in ["wall","boulder","cave","pine"]:continue
		var surface = part.get_node_or_null("Skin")
		if not surface or not surface.is_visible_in_tree():continue
		for node in surface.find_children("*","MeshInstance3D",true,false):
			if node.mesh and node.is_visible_in_tree():
				survey_instance(str(kind), node.mesh, node.global_transform, Color.BLACK,
					kind!="pine", false, true)
	for node in stage.get_node("Sky").get_children():
		if node is MeshInstance3D and node.mesh and node.visible:
			survey_instance("horizon", node.mesh, node.global_transform, Color.BLACK, true, false, true)
	var g = stage.ground
	out.store_buffer(PackedFloat32Array([g.origin.x,g.origin.y,g.cell]).to_byte_array())
	out.store_32(g.size.x)
	out.store_32(g.size.y)
	out.store_buffer(g.heights.to_byte_array())
	out.store_32(rows.size())
	for row in rows:
		var t: Transform3D = row[2]
		var c: Color = row[3]
		var locked: bool = row[6]
		out.store_pascal_string(row[0])
		out.store_32(row[1])
		out.store_32(int(row[4]) + 2*int(row[5]) + 4*int(locked))
		out.store_buffer(PackedVector3Array([t.origin,t.basis.x,t.basis.y,t.basis.z]).to_byte_array())
		out.store_buffer(PackedFloat32Array([c.r,c.g,c.b,c.a]).to_byte_array())
	out.seek(0)
	out.store_32(assets.size())
	out.close()
	print("CLEARANCE ", id, " ", rows.size(), " ", assets.size())
	quit()
