extends "views.gd"
# Terrain cross section within an actual 16:9 player camera. Rays stop 100 m
# ahead, leaving the far mountains for the side-by-side photo to evaluate.
func _observe(row: Dictionary) -> bool:
	if not await super(row):
		return false
	var cam := root.get_camera_3d()
	var query := PhysicsRayQueryParameters3D.create(cam.global_position, Vector3.ZERO, 1)
	var space := cam.get_world_3d().direct_space_state
	var profile := []
	for x in range(row.left, row.right, 2):
		for y in range(0, 480, 2):
			query.to = query.from + cam.project_ray_normal(Vector2(x,y)) * row.limit_m
			var h := space.intersect_ray(query)
			if not h.is_empty():
				profile.append([x, y, snappedf(h.position.x, 0.1), snappedf(h.position.y, 0.1), snappedf(h.position.z, 0.1)])
				break
	results.back().profile = profile
	return true
