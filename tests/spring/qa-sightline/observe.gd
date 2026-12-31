extends "pad.gd"
# Read only. Sample visible mesh centres, excluding the pickup's round base.
var targets := {}
var stats := {}
var ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)


func _collect() -> void:
	for kind in ["loot", "stone", "npc"]:
		for item: Node3D in world.call("props_of", kind):
			var id := str(item.name)
			var points := PackedVector3Array()
			for mesh: MeshInstance3D in item.get_node("Skin").find_children("*", "MeshInstance3D", true, false):
				if not mesh.is_visible_in_tree():
					continue
				var p := mesh.to_global(mesh.get_aabb().get_center())
				if kind == "loot" and p.y - item.global_position.y < 0.08:
					continue
				points.append(p)
			if not points.is_empty():
				targets[id] = item
				stats[id] = {"kind":kind, "pos":_xyz(item.global_position), "centres":points,
					"samples":0, "outside":0, "blocked":0, "framed":0, "focus":0}


func _pulse(actions: Dictionary, allow_cross := false) -> void:
	await super(actions, allow_cross)
	if failure or paused or not last_frame.has("pos") or journey.get("traveling"):
		return
	if stats.is_empty():
		_collect()
	var cam := root.get_camera_3d()
	if not cam or cam != actor.get("camera"):
		_fail("missing player camera")
		return
	var space := cam.get_world_3d().direct_space_state
	ray.from = cam.global_position
	for id: String in targets:
		var obj: Node3D = targets[id]
		var row: Dictionary = stats[id]
		if not obj.is_visible_in_tree() or obj.call("state") in ["carried","taken","stacked"]:
			continue
		var distance := obj.global_position.distance_to(actor.global_position)
		var focus: bool = last_frame.focus == id
		if not focus and tick % 4:
			continue
		var record := {"tick":tick,"step":step,"m":snappedf(distance,0.01),"floor":last_frame.floor,
			"player":last_frame.pos,"yaw":last_frame.cam_yaw,"pitch":last_frame.cam_pitch}
		if focus:
			if not row.focus:
				row["first_focus"] = record
			row.focus += 1
		var state := "outside"
		for point: Vector3 in row.centres:
			if not cam.is_position_in_frustum(point):
				continue
			ray.to = point
			state = "blocked"
			if space.intersect_ray(ray).is_empty():
				state = "framed"
				var px := cam.unproject_position(point)
				record["uv_px"] = [roundi(px.x),roundi(px.y)]
				break
		record["state"] = state
		if row[state] == 0:
			row["first_"+state] = record
		if state == "framed":
			row["last_framed"] = record
		if not row.has("nearest") or row.nearest.m > record.m:
			row["nearest"] = record
		row[state] += 1
		row.samples += 1


func _finish() -> void:
	for id: String in stats:
		var centres := []
		for pt: Vector3 in stats[id].centres:
			centres.append(_xyz(pt))
		stats[id].centres = centres
		stats[id]["end"] = targets[id].call("state")
	var file := FileAccess.open(out.path_join("sightline.json"),FileAccess.WRITE)
	if not file:
		_fail("cannot save sightline.json")
	else:
		file.store_line(JSON.stringify(stats,"  "))
		file.close()
	super()
