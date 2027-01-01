extends "res://tools/woodland/placement/runtime/meadow.gd"
## 고친 칸의 낮은 식생만 펼친다. 적는 형식은 runtime/meadow.gd와 같다. -- <맵> <결과> <칸.json>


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
	if not stage.snapshot().playable:
		await stage.playable
	for tick in 5:
		await physics_frame
	var skin = stage.piece("ground").get_node("Skin")
	var streamed: bool = skin.has_node("Dressing")
	var layer = skin.get_node("Dressing" if streamed else "SeasonStudy")
	var bounds: Rect2 = layer.RECT if streamed else layer.bounds
	var tile: int = layer.TILE
	var cells: Array = JSON.parse_string(FileAccess.get_file_as_string(args[2]))
	scanning = true
	for at: Array in cells:
		var cell := Vector2i(at[0], at[1])
		for ring in [false, true]:
			middle = ring
			var batch = layer.tile(cell, Vector2(cell * tile), int(ring)) if streamed else layer._meadow(cell, ring)
			batch.free()
		middle = false
		if not invalid_prefix.is_empty():
			push_error("Shared grass changed in %s at %s: %s" % [id, cell, invalid_prefix])
			quit(4)
			return
	# 여기서 짓는 풀 그물은 이미 철을 입은 재질을 베낀다. 계절을 멈추지 않으면 모르는 셰이더라고 알린다.
	skin.propagate_call(&"set_process", [false])
	out.store_32(catalog.size())
	for key in catalog:
		_asset(out, key, layer.resource(key) if streamed else layer._mesh(key))
	out.store_32(tile)
	out.store_32(layer.PX if streamed else 1)
	out.store_buffer(PackedFloat32Array([bounds.position.x, bounds.position.y]).to_byte_array())
	if not streamed:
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
	for img: Image in [layer.mask, layer.habitat] if streamed else [layer.mask]:
		var copy := img.duplicate() as Image
		copy.convert(Image.FORMAT_RGBA8)
		flora.store_buffer(copy.get_data())
	flora.seek(0)
	flora.store_32(instances)
	flora.close()
	out.seek(0)
	out.store_32(total)
	out.close()
	print("TILES ", id, " ", cells.size(), " grass ", total, " flora ", instances)
	quit()
