extends SceneTree


# QA scan: props touching the path centerline as well as solid world obstacles extending above the floor.
func _initialize():
	call_deferred("go")


func go():
	var g = load("res://main.tscn").instantiate()
	g.save_path = ""
	root.add_child(g)
	current_scene = g
	for i in 8:
		await physics_frame
	var space = g.get_world_3d().direct_space_state
	var q = PhysicsShapeQueryParameters3D.new()
	var capsule = CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.42
	q.shape = capsule
	q.collision_mask = 1 + 4 + 16
	var slices = 0
	var hits = 0
	var total = 0.
	for path in g.data.paths:
		var pts = path.pts
		var stuck = 0
		var last = ""
		for i in range(1, pts.size()):
			var a = pts[i - 1]
			var b = pts[i]
			var length = a.distance_to(b)
			total += length
			var count = ceil(length / 0.4)
			for k in int(count):
				var p = a.lerp(b, k / count)
				var ground = g.terrain.height(p.x, p.z)
				q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, ground + 1.05, p.z))
				var test = space.intersect_shape(q, 3)
				slices += 1
				if test.is_empty():
					continue
				hits += 1
				stuck += 1
				var h = test[0]
				var body = h.collider
				var id = body.get_parent().name + "/" + body.name + "-" + str(h.shape)
				if id != last:
					last = id
					print(
						path.id,
						" at ",
						p,
						" ground ",
						ground,
						" collision ",
						id,
						" layer ",
						body.collision_layer
					)
		if stuck > 0:
			print("PARTIAL ", path.id, " hits ", stuck)
	print("COMPLETE ", slices, " overlaps ", hits, " total 3d ", total)
	quit(1 if hits > 0 or slices == 0 else 0)
