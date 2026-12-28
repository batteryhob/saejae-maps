extends SceneTree
## Capture the actual inputs to MultiMesh. The dummy rendering server returns
## identity transforms on readback. D's streamed tiles are expanded below.
var assets := {}
var rows := []
var out: FileAccess

func _initialize():
	# Never certify a test-only early ledger inherited from a shell session.
	for key in ["D_ECO", "D_SHELTER", "D_RANGES"]:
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
	var combined := args.size() == 3 and not contacts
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
	if contacts or combined:
		var layer = skin.get_node("Dressing" if id == "d" else "SeasonStudy")
		if not check_moves(layer.layout):
			quit(6)
			return
		var writer = load(get_script().resource_path.get_base_dir().path_join("contact.gd"))
		if writer.bake(args[2], stage, assets, rows, adults(id,layer)) != OK:
			push_error("Could not save final ground contacts " + id)
			quit(4)
			return
		if id=="d" and combined:
			save_valley(args[2],stage.data.bounds)
		if contacts:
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

# Every approved destination must apply to exactly one streamed root at
# all three tiers. Verify binary inputs before blessing a new contact map.
func check_moves(layout) -> bool:
	var seen:={}
	for row in rows:
		if row[4] or row[5] or row[6]:continue
		var pose:Transform3D=row[2]
		var tier:=int(row[0].get_slice("_",1))
		seen[pose.origin]=seen.get(pose.origin,0)|(1<<tier)
	for dest:Vector3 in layout.moves.values():
		if seen.get(dest,0)!=7:
			push_error("Missing LOD for grove target "+str(dest))
			return false
	print("RELOCATED ",layout.moves.size()," verified at all three LODs")
	return true

# D stores water direction in the first two channels and canopy/root wash
# in the last two. Preserve the authored flow, reproject the fitted poses.
func save_valley(path:String, bounds:Rect2):
	var source:Image=load("res://art/d/site/wash.res")
	var dims:=FileAccess.open(path+".bounds",FileAccess.WRITE)
	var pixels:=source.get_size()
	if pixels!=Vector2i((bounds.size*2.).round()):
		push_error("D water field dimensions differ from the map bounds")
	dims.store_string(JSON.stringify([pixels.x,pixels.y,bounds.position.x,bounds.position.y]))
	dims.close()
	var full:=FileAccess.open(path+".flow",FileAccess.WRITE)
	full.store_buffer(source.get_data())
	full.close()
	var stamps:=PackedFloat32Array()
	for row in rows:
		if row[5] or row[6]:continue
		var key:String=row[0]
		var pose:Transform3D=row[2]
		if not row[4] and key.get_slice("_",1)!="0":continue
		var k:=0 if row[4] else (1 if key.begins_with("birch_") else 2)
		stamps.append_array(PackedFloat32Array([pose.origin.x,pose.origin.z,pose.basis.x.length(),k]))
	var f:=FileAccess.open(path+".stamps",FileAccess.WRITE)
	f.store_buffer(stamps.to_byte_array())
	f.close()

func adults(id:String,layer) -> Dictionary:
	var keys:={}
	var entries:Array
	if id=="d":
		# Read unaltered adult ledger, excluding companions and authored props.
		var ledger=JSON.parse_string(FileAccess.get_file_as_string("res://art/d/site/ledger.json"))
		for tile in ledger.values():
			for row in tile:
				if row[0] not in layer.STONES:entries.append(row)
	else:
		entries=JSON.parse_string(FileAccess.get_file_as_string("res://art/%s/siting.json"%id)).trees
	for row in entries:
		var root:=Vector2(row[1],row[2])
		var final:Vector2=layer.layout.foot(root)
		if keys.has(final):
			push_error("Duplicate adult tree at "+str(final))
		keys[final]=true
	return keys
