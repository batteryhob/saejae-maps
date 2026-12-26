extends "sight.gd"
## Check the non-blocking crown geometry against the same sight lines as sight.gd.
var crowns := {}
var inventory := []
var watched := 0
var occlusions := []
var camera_rays := 0
var target_count := 0


func _inventory() -> void:
	for solid in level.data.solids:
		if solid.kind not in ["pine", "boulder"]:
			continue
		var distances := []
		for pose in solid.at:
			var p := Vector2(pose[0], pose[2])
			var closest := INF
			for zone in level.data.arenas:
				var pos := Vector2(zone.center.x, zone.center.z)
				closest = minf(closest, p.distance_to(pos) - zone.clear - 0.5 * maxf(solid.size.x, solid.size.z))
			distances.append(snappedf(closest, 0.01))
		inventory.append({"id": solid.id, "kind": solid.kind, "size": vec(solid.size),
				"at": solid.at, "clearance_m": distances})
		if solid.kind != "pine":
			continue
		var body := level.piece(solid.id).get_node_or_null("crown") as StaticBody3D
		if body == null or body.collision_layer != 0 or body.get_child_count() < 1:
			push_error("Missing or colliding crown " + solid.id)
			quit(2)
			return
		var triangles := PackedVector3Array()
		for shape in body.get_children():
			if shape is CollisionShape3D and shape.shape is ConcavePolygonShape3D:
				for pt in shape.shape.get_faces():
					triangles.append(shape.global_transform * pt)
		if triangles.is_empty():
			push_error("Crown proxy has no triangles " + solid.id)
			quit(2)
			return
		crowns[solid.id] = triangles
	for beat in level.data.beats:
		target_count += beat.see.size() + beat.hide.size()


func _blocked(a: Vector3, b: Vector3, key: String, sample: String) -> void:
	for pine in crowns:
		var pts: PackedVector3Array = crowns[pine]
		for k in range(0, pts.size(), 3):
			if Geometry3D.segment_intersects_triangle(a, b, pts[k], pts[k+1], pts[k+2]) != null:
				occlusions.append({"from": sample, "label": key, "pine": pine})
				break


func observe(beat: Dictionary, role: String, target: String):
	if records.is_empty():
		_inventory()
	await super(beat, role, target)
	var row: Dictionary = records.back()
	if role == "see" and row.matched:
		watched += 1
		var q: Vector3 = level.anchor(target) + Vector3.UP
		_blocked(beat.pos + Vector3.UP * 1.6, q, row.label, "eye")
		if row.observer.clear and row.in_frame:
			camera_rays += 1
			_blocked(cam.global_position, q, row.label, "camera")
	if records.size() == target_count:
		var dest := FileAccess.open(out.path_join(id + "-canopy.json"), FileAccess.WRITE)
		dest.store_line(JSON.stringify({"field": id, "solids": inventory, "crown_groups": crowns.size(),
				"eye": watched, "camera": camera_rays, "hits": occlusions}, "  "))
		dest.close()
		print("CANOPY ", id, " ", watched, " ", camera_rays, " ", occlusions)
		if not occlusions.is_empty():
			mismatches += occlusions.size()
