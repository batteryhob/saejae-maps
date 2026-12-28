extends SceneTree
## Inspect the transforms before upload. The dummy renderer does not retain
## MultiMesh data. Skip the automatic 5x5 window and enumerate the whole map.
var out: FileAccess
var catalog := {}
var scanning := false
var total := 0

func _initialize():
	for key in ["D_ECO", "D_CORD", "D_SHELTER", "D_RANGES"]:
		OS.set_environment(key, "on")
	OS.set_environment("D_STYLE", "light")
	_run.call_deferred()

func survey_meadow(tables: Dictionary, frame := Transform3D.IDENTITY, special := false):
	if not scanning and not special:return
	for key: String in tables:
		if key.get_slice("_", 0) not in ["grass", "silver"]:continue
		if not catalog.has(key):catalog[key] = catalog.size()
		var poses: Array = tables[key]
		var data := PackedVector3Array()
		data.resize(poses.size() * 4)
		for i in poses.size():
			var p: Transform3D = frame * poses[i]
			data[4*i] = p.origin
			data[4*i+1] = p.basis.x
			data[4*i+2] = p.basis.y
			data[4*i+3] = p.basis.z
		out.store_32(catalog[key])
		out.store_32(int(special))
		out.store_32(poses.size())
		out.store_buffer(data.to_byte_array())
		total += poses.size()

func _asset(key: String, mesh: Mesh):
	out.store_pascal_string(key)
	out.store_32(mesh.get_surface_count())
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as ShaderMaterial
		if not mat or not mat.shader or mat.shader.resource_path not in [
			"res://art/d/looks/light/herbs.gdshader", "res://art/d/snow/herbs.gdshader"
		]:
			push_error("Review meadow material for " + key)
			return
		var a := mesh.surface_get_arrays(i)
		var vertices: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var colors: PackedColorArray = a[Mesh.ARRAY_COLOR]
		if uv.size() != vertices.size() or colors.size() != vertices.size():
			push_error("Missing grass wind attributes for " + key)
			return
		out.store_32(int("/snow/" in mat.shader.resource_path))
		out.store_32(int("const int look_grass = 4;" in mat.shader.code))
		out.store_float(mat.get_shader_parameter("wind"))
		out.store_32(vertices.size())
		out.store_buffer(vertices.to_byte_array())
		out.store_32(indices.size())
		out.store_buffer(indices.to_byte_array())
		out.store_buffer(uv.to_byte_array())
		out.store_buffer(colors.to_byte_array())

func _run():
	var args := OS.get_cmdline_user_args()
	var id := args[0]
	out = FileAccess.open(args[1], FileAccess.WRITE)
	out.store_32(0)
	if change_scene_to_file("res://maps/%s.tscn" % id) != OK:
		quit(2)
		return
	await scene_changed
	var stage = current_scene
	if not stage.snapshot().playable:await stage.playable
	for tick in 5:await physics_frame
	var skin = stage.piece("ground").get_node("Skin")
	var streamed: bool = skin.has_node("Dressing")
	var layer = skin.get_node("Dressing" if streamed else "SeasonStudy")
	var bounds: Rect2 = layer.RECT if streamed else layer.bounds
	var tile: int = layer.TILE
	var count := 0
	scanning = true
	for z in range(floori(bounds.position.y/tile), ceili(bounds.end.y/tile)):
		for x in range(floori(bounds.position.x/tile), ceili(bounds.end.x/tile)):
			var cell := Vector2i(x, z)
			var batch = layer.tile(cell, Vector2(cell*tile), 0) if streamed else layer._meadow(cell)
			batch.free()
			count += 1
	# Materials may be rebound after the special batches were built.
	out.store_32(catalog.size())
	for key in catalog:
		_asset(key, layer.resource(key) if streamed else layer._mesh(key))
	out.store_32(tile)
	out.store_32(layer.PX if streamed else 1)
	out.store_buffer(PackedFloat32Array([bounds.position.x, bounds.position.y]).to_byte_array())
	# Grove alpha records where the dry lane requires shorter blades.
	# D uses separate water and habitat masks with different semantics.
	if not streamed:
		if layer.mask.get_format() != Image.FORMAT_RGBA8:
			push_error("Review herb mask format for " + id)
			quit(3)
			return
		out.store_32(layer.mask.get_width())
		out.store_32(layer.mask.get_height())
		out.store_buffer(layer.mask.get_data())
	out.seek(0)
	out.store_32(total)
	out.close()
	print("MEADOW ", id, " ", total, " ", count)
	quit()
