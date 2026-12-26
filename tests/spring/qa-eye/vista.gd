extends "views.gd"
## 16:9 player camera. Only layer 1 is measured. Empty samples can have
## distant backdrop, foliage, the character or HUD drawn in front of them.


func _observe(row: Dictionary) -> bool:
	if not await super(row):
		return false
	var record: Dictionary = results.back()
	if not record.on_floor or record.drift_m > 0.5 or root.size != Vector2i(1280,720):
		return false
	var cam := root.get_camera_3d()
	var query := PhysicsRayQueryParameters3D.create(cam.global_position, Vector3.ZERO, 1)
	var space := cam.get_world_3d().direct_space_state
	var grid := []
	var screen := []
	var dz := []
	var pixels := []
	var bands := [0,0,0,0,0]
	var point: Vector3 = level.player.global_position
	for h in [0.0,1.8]:
		var pixel := cam.unproject_position(point + Vector3.UP*h)
		screen.append([roundi(pixel.x),roundi(pixel.y)])
	for y in range(20,720,40):
		var scan := []
		for x in range(20,1280,40):
			query.to = query.from + cam.project_ray_normal(Vector2(x,y))*cam.far
			var h := space.intersect_ray(query)
			var m := -1.0 if h.is_empty() else query.from.distance_to(h.position)
			scan.append(roundi(m))
			if x >= 400 and x < 880 and y >= 160 and y < 480:
				var slot := 4 if m < 0 else (0 if m < 20 else (1 if m < 60 else (2 if m < 140 else 3)))
				bands[slot] += 1
				if m > 0:
					dz.append(point.y-h.position.y)
					pixels.append(m)
		grid.append(scan)
	pixels.sort()
	record["range_m"] = grid
	record["camera_to_foot_m"] = snappedf(point.distance_to(cam.global_position),0.01)
	record["body_xy"] = screen
	record["bands"] = bands
	record["median_hit_m"] = -1 if pixels.is_empty() else snappedf(float(pixels[pixels.size()/2]),0.1)
	record["max_drop_m"] = 0 if dz.is_empty() else snappedf(maxf(0.0,dz.max()),0.1)
	print("VISTA ",row.id," ",bands," ",record.median_hit_m," ",record.max_drop_m," ",screen)
	return true
