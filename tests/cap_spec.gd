extends SceneTree
# Confirm the GEOMETRY seam from the base apron and over the summit,
# in a temporary scene containing only physical surfaces.
var space: PhysicsDirectSpaceState3D
var missing := 0
var worst := 0.0
var steep := 0
var tested := 0
var broken := 0
var foot_issue := 0
var worst_at := Vector3.ZERO
var examples: Array = []


func _initialize():
	call_deferred("_test")


func _test():
	var source := OS.get_environment("QA_MAP")
	var path := "res://maps/" + source + "_data.gd"
	var example: Dictionary = load(path).get_script_constant_map()["DATA"]
	var owner := Node3D.new()
	root.add_child(owner)
	var ground = load("res://src/geo/ground.gd").new()
	ground.setup(example)
	ground.build(owner)
	for w in example.walls:
		var wall = load("res://src/geo/wall.gd").new()
		wall.setup(w)
		wall.build(owner)
	for i in range(3):
		await physics_frame
	space = owner.get_world_3d().direct_space_state
	for w in example.walls:
		var line: Array = w.line
		for j in range(1, line.size()):
			var a: Array = line[j - 1]
			var b: Array = line[j]
			var tangent := Vector3(b[0] - a[0], 0, b[1] - a[1])
			var normal := Vector3(-tangent.z, 0, tangent.x).normalized()
			var steps := ceili(tangent.length() * 3)
			for k in range(steps):
				if (j == 1 and k < 4) or (j == line.size() - 1 and k >= steps - 4):
					continue
				var t: float = (k + 0.5) / float(steps)
				var origin := Vector3(a[0], 0, a[1]) + tangent * t
				var base := origin + Vector3.UP * lerpf(a[2], b[2], t)
				var top := origin + Vector3.UP * lerpf(a[3], b[3], t)
				var foot := surface(base + normal * 1.6)
				if foot.is_empty() or absf(foot.position.y - base.y) > .4:
					foot_issue += 1
				var last: Dictionary = {}
				var traversable := true
				for d in range(8, 101):
					var sample: Vector3 = top - normal * float(d) * 0.1
					var hit := surface(sample)
					tested += 1
					if hit.is_empty():
						traversable = false
						missing += 1
					else:
						if not last.is_empty():
							var dy: float = absf(hit.position.y - last.position.y)
							if dy > worst:
								worst = dy
								worst_at = hit.position
							if dy > .125:
								steep += 1
								traversable = false
					last = hit
				if not traversable:
					broken += 1
					if examples.size() < 4:
						examples.append([w.id, str(top)])
	print(
		"CAP_UNIT rays=",
		tested,
		" missing=",
		missing,
		" steps>0.125=",
		steep,
		" max_dy=",
		worst,
		" at=",
		worst_at,
		" bad_profiles=",
		broken,
		" apron_drift=",
		foot_issue,
		" examples=",
		examples
	)
	quit(int(broken > 0 or foot_issue > 0))


func surface(p: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 6.0, p - Vector3.UP * 6.0, 1)
	q.hit_back_faces = false
	return space.intersect_ray(q)
