extends RefCounted
# Test only. The camera frustum plus layer 1 world collision checks a single
# point above each anchor. An unobstructed ray does not prove a readable image.
static func xyz(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func from_array(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func position(level, spec: String) -> Vector3:
	if spec.begins_with("point:"):
		var coords := spec.trim_prefix("point:").split_floats(",")
		return Vector3(coords[0],coords[1],coords[2])
	var key := spec.get_slice("@",0)
	if not level._lists.has(key):
		push_error("Missing visual reference " + key)
		return Vector3.ZERO
	if not spec.contains("@"):
		return level.anchor(key)
	var row: Dictionary = level._rows[key]
	var gs: Script = level.ground.get_script()
	var curve: Array = gs.call("trace",row.pts,1.0)
	var goal: float = spec.get_slice("@",1).to_float() * curve.back()[3]
	for pt in curve:
		if pt[3] >= goal:
			return Vector3(pt[0],pt[1],pt[2])
	push_error("Invalid floor fraction " + spec)
	return Vector3.ZERO


# A shelf top cannot be read from beneath it. Measure the actual face separately,
# against a small grid derived from the author's width and root dimensions.
static func face_points(level,cam,space,id:String) -> Dictionary:
	var wall_data:Dictionary = level._rows[id]
	var wall = level.walls[wall_data.id]
	var out = {"framed":0,"reached":0,"samples":[]}
	for ledge:Dictionary in wall_data.relief:
		if ledge.id != id:
			continue
		for h in [0.03,0.12,0.26,0.40]:
			for w in [-0.28,0.0,0.28]:
				var p:Vector3 = wall.point(ledge.u + ledge.half*w, ledge.y - ledge.root*h)
				var eye:Vector3 = cam.global_position
				var ray := PhysicsRayQueryParameters3D.create(eye,p+eye.direction_to(p)*0.07,1)
				var hit: Dictionary = space.intersect_ray(ray)
				var reach:bool = not hit.is_empty() and hit.position.distance_to(p)<0.04
				var framed:bool = cam.is_position_in_frustum(p)
				var sample:Dictionary = {"point":xyz(p),"framed":framed,"reached":reach}
				if framed:
					out.framed += 1
					var px:Vector2 = cam.unproject_position(p)
					sample.pixel=[roundi(px.x),roundi(px.y)]
					if reach:
						out.reached += 1
				out.samples.append(sample)
	return out


static func observe(level, cam: Camera3D, specs: Array) -> Dictionary:
	var origin: Vector3 = cam.global_position
	var space := cam.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(origin, Vector3.ZERO, 1)
	var targets := {}
	var relief := {}
	for spec: String in specs:
		var id := spec.get_slice("|", 0)
		var dy := spec.get_slice("|", 1).to_float() if spec.contains("|") else 0.6
		var point := position(level,id) + Vector3.UP*dy
		ray.to = point
		var hit := space.intersect_ray(ray)
		var in_frame := cam.is_position_in_frustum(point)
		var row := {"point":xyz(point),"height":dy,"distance":origin.distance_to(point),
			"in_frame":in_frame, "clear":hit.is_empty(), "framed_clear":in_frame and hit.is_empty()}
		if not cam.is_position_behind(point):
			var pixel := cam.unproject_position(point)
			row["pixel"] = [roundi(pixel.x), roundi(pixel.y)]
		if not hit.is_empty():
			row["blocked_at"] = xyz(hit.position)
			row["gap_m"] = point.distance_to(hit.position)
			var node = hit.collider
			while node:
				if node.has_meta("id"):
					row["blocker"] = node.get_meta("id")
					break
				node = node.get_parent()
		targets[id] = row
		if level._lists.get(id,"") == "relief":
			relief[id] = face_points(level,cam,space,id)
	var centre := []
	for y in range(180,541,60):
		for x in range(400,881,80):
			ray.to = origin + cam.project_ray_normal(Vector2(x,y))*cam.far
			var h := space.intersect_ray(ray)
			if not h.is_empty():
				centre.append(origin.distance_to(h.position))
	centre.sort()
	var tr := cam.global_transform
	return {"origin":xyz(origin),"basis":[xyz(tr.basis.x),xyz(tr.basis.y),xyz(tr.basis.z)],
		"yaw_deg":rad_to_deg(cam.global_rotation.y),"pitch_deg":rad_to_deg(cam.global_rotation.x),
		"fov":cam.fov,"near":cam.near,"far":cam.far,"targets":targets,"faces":relief,
		"center_median_m":null if centre.is_empty() else centre[centre.size()/2],"center_hits_of_49":centre.size()}


static func render_view(root: Window, path: String) -> bool:
	if DisplayServer.get_name() == "headless" or root.size != Vector2i(1280,720):
		return false
	RenderingServer.force_draw(false,0.0)
	var img := root.get_texture().get_image()
	return img != null and not img.is_empty() and img.save_png(path) == OK
