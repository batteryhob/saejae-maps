extends SceneTree
# Diagnostic only. Approximate visibility from measured foot positions, not final camera proof.
func _initialize():
	call_deferred("_start")
func _start():
	var field = OS.get_environment("FIELD")
	RenderingServer.render_loop_enabled = false
	change_scene_to_file("res://maps/" + field + ".tscn")
	await scene_changed
	var level = current_scene
	if not level._open: await level.playable
	var space = level.get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)
	var rows = FileAccess.get_file_as_string(OS.get_environment("LIST")).split("\n",false)
	var output = FileAccess.open(OS.get_environment("OUT"),FileAccess.WRITE)
	for line in rows:
		var s = line.split(" ")
		if s[1] != field: continue
		var eye = Vector3(float(s[4]),float(s[5])+2.0,float(s[6]))
		query.from = eye
		var values = []
		for i in range(-180,180,5):
			var col = []
			for j in [-18,-9,0,9,18]:
				var direction = Vector3.FORWARD.rotated(Vector3.RIGHT,deg_to_rad(j)).rotated(Vector3.UP,deg_to_rad(i))
				query.to = eye+direction*620
				var hit=space.intersect_ray(query)
				col.append(roundi(eye.distance_to(hit.position)) if hit else -1)
			values.append(col)
		output.store_line(JSON.stringify([s,values]))
	output.close()
	quit()
