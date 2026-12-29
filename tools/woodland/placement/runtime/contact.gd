extends RefCounted
## Ground-only contact mask and offline wash samples from the same fitted poses.
## The host shaders map +Z to +V, using the playable bounds before cell rounding.
static func _stamp(img: Image, center: Vector2, axis: Vector2, radius: Vector2,
		opacity: float) -> void:
	var extent := maxf(radius.x,radius.y)
	var lo := Vector2i((center - Vector2.ONE * extent).floor()).max(Vector2i.ZERO)
	var hi := Vector2i((center + Vector2.ONE * extent).ceil()).min(img.get_size())
	var across := axis.orthogonal()
	for y in range(lo.y,hi.y):
		for x in range(lo.x,hi.x):
			var d := Vector2(x+0.5,y+0.5) - center
			var q := Vector2(d.dot(axis),d.dot(across)) / radius
			var weight := opacity * (1.0 - smoothstep(.08,1.0,q.length()))
			if weight > img.get_pixel(x,y).r:
				img.set_pixel(x,y,Color(weight,0,0))

# Keep the bake inputs next to the temporary contact image, never in the
# overlay. A and F take both banks from the map's own water plan, the same
# sections that art/shared/hydro draws. Steps stay under 25 cm along the reach.
static func _samples(path: String, stage, poses: PackedFloat32Array) -> Error:
	var bounds: Rect2 = stage.data.bounds
	var terrain = stage.ground
	var banks := PackedFloat32Array()
	if stage.data.map in ["a","f"]:
		var water = preload("res://src/geo/water.gd").of(stage)
		for river in water.rivers():
			for reach in river.reaches:
				var last := {}
				for cut in water.sections(reach):
					var steps := 1
					if not last.is_empty():
						steps = maxi(1,ceili(maxf(cut.left.distance_to(last.left),cut.right.distance_to(last.right))/.25))
					for i in steps:
						var l: Vector3 = cut.left.lerp(last.get("left",cut.left),float(i)/steps)
						var r: Vector3 = cut.right.lerp(last.get("right",cut.right),float(i)/steps)
						banks.append_array([l.x,l.z,r.x,r.z])
					last = cut
		if banks.size()<8 or banks.size()%4:return ERR_INVALID_DATA
	var file := FileAccess.open(path,FileAccess.WRITE)
	if not file:return FileAccess.get_open_error()
	var header := PackedFloat32Array([
		bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y,
		terrain.origin.x,terrain.origin.y,terrain.size.x,terrain.size.y,terrain.cell,
		poses.size(),banks.size(),
	])
	for block: PackedFloat32Array in [header,terrain.heights,poses,banks]:
		if not block.is_empty() and not file.store_buffer(block.to_byte_array()):
			return ERR_FILE_CANT_WRITE
	file.close()
	return OK

static func bake(path: String, stage, assets: Dictionary, rows: Array, adults: Dictionary) -> Error:
	var bounds: Rect2 = stage.data.bounds
	var ppm := minf(3.,2048. / maxf(bounds.size.x,bounds.size.y))
	var dims := Vector2i((bounds.size * ppm).round())
	var img := Image.create_empty(dims.x,dims.y,false,Image.FORMAT_R8)
	img.fill(Color.BLACK)
	var scale_px := Vector2(dims) / bounds.size
	var meshes := assets.keys()
	var seen := {}
	var poses := PackedFloat32Array()
	var trees := 0
	var matched:=0
	var total:=adults.size()
	var rocks := 0
	for row in rows:
		var stone: bool = row[4]
		var key: String = row[0].get_slice("_",0)
		if row[6] or key in ["wall","grotto","horizon","gravel"]:continue
		var pose: Transform3D = row[2]
		var p := pose.origin
		var foot := Vector2(p.x,p.z)
		if not bounds.has_point(foot):continue
		# Survey orders near meshes first. Ignore duplicate LOD models.
		var tag := Vector3(foot.x,float(stone),foot.y)
		if seen.has(tag):continue
		seen[tag] = true
		var mesh: Mesh = meshes[row[1]]
		var box := mesh.get_aabb()
		var height := box.size.y * pose.basis.y.length()
		if height < (.22 if stone else 1.4):continue
		var dy: float = p.y - stage.ground.height(p.x,p.z)
		if dy > .22 or dy < (-.9 if not stone else -minf(.85,.36*height+.14)):continue
		var axis := Vector2(pose.basis.x.x,pose.basis.x.z).normalized()
		var radius: Vector2
		var opacity: float
		if stone:
			var c := pose * box.get_center()
			foot = foot.lerp(Vector2(c.x,c.z),.66)
			var width := Vector2(box.size.x * pose.basis.x.length(),box.size.z * pose.basis.z.length())
			radius = width * .62 + Vector2.ONE * clampf(.42*height,.43,.99)
			opacity = lerpf(.53,.98,smoothstep(.22,1.12,height))
			rocks += 1
		else:
			var r := clampf(.19*height,.75,2.52)
			radius = Vector2(r,r*.87)
			opacity = .86
			trees += 1
			if adults.erase(foot):matched+=1
		if stage.data.map!="d":
			# Crown span comes from the fitted near mesh, not a species count.
			var span := Vector2(box.size.x * pose.basis.x.length(),box.size.z * pose.basis.z.length())
			poses.append_array(PackedFloat32Array([foot.x,foot.y,axis.x,axis.y,
				radius.x,radius.y,opacity,0. if stone else height,span.x,span.y]))
		_stamp(img,(foot-bounds.position)*scale_px,axis,radius*scale_px,opacity)
	print("ADULT_CONTACT ", stage.data.map, " ", matched,"/",total, " remaining=", adults.size())
	if not adults.is_empty():
		for p in adults.keys().slice(0,6):print("MISSING ROOT ",p)
	if trees == 0 or rocks == 0:
		push_error("Missing contacts, trees=%d stones=%d" % [trees,rocks])
		return ERR_INVALID_DATA
	if not poses.is_empty():
		var status := _samples(path+".samples",stage,poses)
		if status!=OK:return status
	var err := img.generate_mipmaps()
	if err != OK:return err
	print("CONTACT ",stage.data.map," ",dims," trees=",trees," rocks=",rocks)
	# Avoid a random local resource ID in the serialized binary.
	img.resource_scene_unique_id = "Contact"
	return ResourceSaver.save(img,path,ResourceSaver.FLAG_COMPRESS)
