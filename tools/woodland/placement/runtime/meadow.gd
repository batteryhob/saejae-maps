extends SceneTree
## Inspect the transforms before upload. The dummy renderer does not retain
## MultiMesh data. Skip the automatic 5x5 window and enumerate the whole map.
var out: FileAccess
var catalog := {}
var scanning := false
var total := 0
var flora: FileAccess
var plants := {}
var instances := 0
var middle := false
var near_blades := {}
var shared_blades := 0
var invalid_prefix := ""
const LOW := ["berry","flower","yellow","fern","azalea","reed","rockfern","clubmat","hosta","rhodo","daylily"]
const TREES := ["oak","pine","maple","gold","cherry","birch","willow","hornbeam","zelkova"]

func _initialize():
	_run.call_deferred()

func survey_meadow(tables: Dictionary, frame := Transform3D.IDENTITY, special := false):
	if not scanning and not special:return
	if not middle and not special:near_blades.clear()
	for key: String in tables:
		var kind := key.get_slice("_", 0)
		if kind in TREES or kind in ["slab","stream","shard","gravel","bedrock","talus","tor"]:continue
		var grass := kind in ["grass","silver"]
		if not grass and kind not in LOW:
			push_error("Unregistered low plant " + key)
			return
		if grass and not special:
			# One solver entry covers both bands only when the same model
			# retains the exact root, scale and orientation after compaction.
			if middle:
				var shared: Array = tables[key]
				if not near_blades.has(key) or near_blades[key].slice(0,shared.size()) != shared:
					invalid_prefix = key
				shared_blades += shared.size()
				continue
			near_blades[key] = tables[key]
		var slots := catalog if grass else plants
		var dst := out if grass else flora
		if not slots.has(key):slots[key] = slots.size()
		var poses: Array = tables[key]
		var data := PackedVector3Array()
		data.resize(poses.size() * 4)
		for i in poses.size():
			var p: Transform3D = frame * poses[i]
			data[4*i] = p.origin
			data[4*i+1] = p.basis.x
			data[4*i+2] = p.basis.y
			data[4*i+3] = p.basis.z
		dst.store_32(slots[key])
		dst.store_32(2 if middle else int(special))
		dst.store_32(poses.size())
		dst.store_buffer(data.to_byte_array())
		if grass:total += poses.size()
		else:instances += poses.size()

func _asset(dst: FileAccess, key: String, mesh: Mesh):
	dst.store_pascal_string(key)
	dst.store_32(mesh.get_surface_count())
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as ShaderMaterial
		var shader := mat.shader.resource_path if mat and mat.shader else ""
		# The seasonal copies of these shaders only change the light and keep the
		# source path after turned/ (art/shared/season/turn.gd). Judge that source.
		if "/turned/" in shader:shader = "res://" + shader.get_slice("/turned/", 1)
		var valid := shader in ["res://art/d/looks/light/herbs.gdshader","res://art/d/snow/herbs.gdshader"]
		if key == "berry":
			valid = shader.begins_with("res://art/d/looks/berry.res::") and mat.get_shader_parameter("part") in [2,3]
		elif key.begins_with("reed_"):
			valid = shader == "res://art/d/reed/reed.gdshader"
		if not valid:
			push_error("Review meadow material for " + key)
			return
		var a := mesh.surface_get_arrays(i)
		var vertices: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var colors: PackedColorArray = a[Mesh.ARRAY_COLOR]
		if uv.size() != vertices.size() or colors.size() != vertices.size():
			push_error("Missing plant wind attributes for " + key)
			return
		dst.store_32(int("/snow/" in mat.shader.resource_path))
		dst.store_32(int("const int look_grass = 4;" in mat.shader.code))
		dst.store_float(mat.get_shader_parameter("wind"))
		dst.store_32(vertices.size())
		dst.store_buffer(vertices.to_byte_array())
		dst.store_32(indices.size())
		dst.store_buffer(indices.to_byte_array())
		dst.store_buffer(uv.to_byte_array())
		dst.store_buffer(colors.to_byte_array())

func _run():
	var args := OS.get_cmdline_user_args()
	var id := args[0]
	flora = FileAccess.open(args[1] + ".flora", FileAccess.WRITE)
	flora.store_32(0)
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
			# Every forest uses the same prefix at middle distance. Grass
			# and silver meshes are identical there. Capture the additional
			# silhouettes of the low plants for the whole-plant solver.
			middle = true
			var ring = layer.tile(cell, Vector2(cell*tile), 1) if streamed else layer._meadow(cell, true)
			ring.free()
			middle = false
			if not invalid_prefix.is_empty():
				push_error("Shared grass changed in %s at %s: %s" % [id,cell,invalid_prefix])
				quit(4)
				return
			count += 1
	if not shared_blades:
		push_error("No middle-distance grass in " + id)
		quit(4)
		return
	print("MEADOW_SHARED ", id, " ", shared_blades)
	# Materials may be rebound after the special batches were built.
	# The grass meshes asked for here copy blades the season has already turned.
	# Stop its sweep, or it reports those late copies as unknown shaders.
	skin.propagate_call(&"set_process", [false])
	out.store_32(catalog.size())
	for key in catalog:
		_asset(out, key, layer.resource(key) if streamed else layer._mesh(key))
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
	flora.store_32(plants.size())
	for key in plants:
		_asset(flora, key, layer.resource(key) if streamed else layer._mesh(key))
	flora.store_32(tile)
	flora.store_32(layer.PX if streamed else 1)
	flora.store_buffer(PackedFloat32Array([bounds.position.x, bounds.position.y]).to_byte_array())
	flora.store_32(layer.mask.get_width())
	flora.store_32(layer.mask.get_height())
	for img: Image in [layer.mask,layer.habitat] if streamed else [layer.mask]:
		if img.get_size() != layer.mask.get_size() or img.has_mipmaps():
			push_error("Review placement mask for " + id)
			quit(3)
			return
		var copy := img.duplicate() as Image
		copy.convert(Image.FORMAT_RGBA8)
		flora.store_buffer(copy.get_data())
	flora.seek(0)
	flora.store_32(instances)
	flora.close()
	print("FLORA ", id, " ", instances, " ", plants.keys())
	out.seek(0)
	out.store_32(total)
	out.close()
	print("MEADOW ", id, " ", total, " ", count)
	quit()
