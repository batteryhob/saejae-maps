extends RefCounted
# Extracted from S1 tests/collision/probe.gd.in. Only the scene ids and distant QA coordinates change.
static func inspect(current_scene: Node3D, field: String) -> Dictionary:
	var scenes := {}
	for path in DirAccess.get_files_at("res://pieces/" + field + ""):
		if not path.ends_with(".tscn"):
			continue
		var id := path.get_basename()
		var piece: Node3D = current_scene.call("piece", id)
		if piece == null:
			push_error("Piece missing " + id)
			return {}
		var bodies := []
		var shapes := []
		var nodes := piece.find_children("*", "", true, false)
		nodes.append(piece)
		for node in nodes:
			if node is CollisionObject3D:
				bodies.append([node.get_class(), node.collision_layer, node.disable_mode])
			if node is CollisionShape3D and node.shape and not node.disabled:
				shapes.append(node.shape.get_class())
		bodies.sort_custom(func(a: Array, b: Array) -> bool: return str(a) < str(b))
		shapes.sort()
		scenes[id] = {
			"path": piece.scene_file_path, "class": piece.get_class(),
			"visible": piece.is_visible_in_tree(), "mode": piece.process_mode,
			"bodies": bodies, "shapes": shapes
		}

	var hits := {}
	var space: PhysicsDirectSpaceState3D = current_scene.get_world_3d().direct_space_state
	for x in range(12000, 12161, 5):
		var at := Vector3(x, 10, 12000)
		var row := {}
		for layer in [1, 2, 8]:
			var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at - Vector3.UP * 2.0, layer)
			ray.collide_with_areas = true
			var first := space.intersect_ray(ray)
			var point := PhysicsPointQueryParameters3D.new()
			point.position = at
			point.collision_mask = layer
			point.collide_with_areas = true
			var found := []
			for hit in space.intersect_point(point):
				found.append(str(hit.collider.get_path()))
			found.sort()
			row[str(layer)] = [str(first.collider.get_path()) if first else "", found]
		hits[str(x)] = row
	var result := {"scenes": scenes, "queries": hits, "version": Engine.get_version_info().string}
	result.root = str(current_scene.get_path())
	return result
