extends SceneTree
## Force D's exposure map to remain resident while loading adjacent studies.
## Direct scene changes exercise the cached materials, not the playable portals.

func _initialize():
	_run.call_deferred()

func _fail(reason:String):
	push_error(reason)
	quit(2)

# Exercise the real 5x5 window without moving the player or saving the map.
# Track instance IDs as a rebuilt tile can have identical transforms.
func _tile_ids(tiles:Dictionary) -> Dictionary:
	var ids := {}
	for cell in tiles:
		ids[cell] = tiles[cell].get_instance_id()
	return ids

func _ring(layer) -> bool:
	if layer.mid_tiles.size()!=24:return false
	for id in layer.mid_tiles:
		var offset:Vector2i=(id-layer.last).abs()
		if layer.tiles.has(id) or maxi(offset.x,offset.y)!=3:return false
	return true

func _stable_window(layer) -> bool:
	var start: Vector2i = layer.last
	var initial := _tile_ids(layer.tiles)
	var middle := _tile_ids(layer.mid_tiles)
	var plants: Dictionary = layer.lower_counts.duplicate(true)
	var edge: Vector2 = (Vector2(start) + Vector2(1.0, 0.5)) * layer.TILE
	if not _ring(layer) or initial.size() != 25 or not plants.has(start):
		return false
	for offset in [0.3, -0.3, 0.3, -0.3]:
		layer._stream_tiles(edge + Vector2(offset, 0.0))
		if _tile_ids(layer.tiles) != initial or _tile_ids(layer.mid_tiles) != middle:
			return false
	layer._stream_tiles(edge + Vector2(0.85, 0.0))
	var next := _tile_ids(layer.tiles)
	if not _ring(layer) or next.size() != 25 or layer.last != start + Vector2i.RIGHT:
		return false
	var retained := 0
	for cell in next:
		if initial.get(cell) == next[cell]:
			retained += 1
	var mid_retained := 0
	var shifted := _tile_ids(layer.mid_tiles)
	for cell in shifted:
		if shifted[cell]==middle.get(cell):mid_retained+=1
	layer._stream_tiles(edge - Vector2(0.85, 0.0))
	return _ring(layer) and mid_retained == 12 and retained == 20 and layer.last == start and layer.lower_counts == plants

func _run():
	OS.set_environment("D_STYLE","light")
	var blade: ShaderMaterial = load("res://art/shared/plants/blade.tres")
	var site: Texture2D
	var resident := []
	for id in ["d","e","f","c","b","a"]:
		if change_scene_to_file("res://maps/"+id+".tscn")!=OK:
			_fail("Cannot load "+id)
			return
		await scene_changed
		var stage = current_scene
		if not stage.snapshot().playable:await stage.playable
		for i in 4:await physics_frame
		if id=="d":
			site=blade.get_shader_parameter("site")
			if not site:
				_fail("No exposure map in D")
				return
			continue
		var layer=stage.piece("ground").get_node_or_null("Skin/SeasonStudy")
		if not layer or not layer.built or blade.get_shader_parameter("site")!=site:
			_fail("Uninitialized study or shared material changed on "+id)
			return
		var local = layer.site_wash
		if not local or local == site or resident.has(local):
			_fail("Reused or missing exposure on "+id)
			return
		resident.append(local)
		var checked=0
		for mat in layer.paints.values():
			if not mat.shader.resource_path.ends_with("/herbs.gdshader"):continue
			if mat==blade or mat.get_shader_parameter("site")!=local or mat.get_shader_parameter("spring")!=(id in ["e", "f"]):
				_fail("Foreign grass map or season on "+id)
				return
			checked+=1
		if not checked:
			_fail("No grass materials found on "+id)
			return
		if not _stable_window(layer):
			_fail("Meadow seam churn or inconsistent plants on "+id)
			return
		print("CACHE_CHECK ", JSON.stringify({"map":id, "herb_materials":checked,
			"inherited_d_site":false, "stable_window":true}))
	quit()
