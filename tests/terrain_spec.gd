extends SceneTree
# Cold grid/collider agreement on one field data file.
var errs: Array = []
var misses := 0
var worst := 0.0
var bad := 0
var count := 0
var ground
var space: PhysicsDirectSpaceState3D
var worst_at := Vector3.ZERO
var low: float
var high: float


func _initialize():
	call_deferred("_test")


func _test():
	var source := OS.get_environment("QA_MAP")
	var path := "res://maps/" + source + "_data.gd"
	var example: Dictionary = load(path).get_script_constant_map()["DATA"]
	var owner := Node3D.new()
	root.add_child(owner)
	var start := Time.get_ticks_msec()
	ground = load("res://src/geo/ground.gd").new()
	ground.setup(example)
	var grid := Time.get_ticks_msec()
	ground.build(owner)
	var built := Time.get_ticks_msec()
	for i in range(3):
		await physics_frame
	var bounds: Rect2 = example.bounds
	var s: Vector2i = ground.size
	var h: PackedFloat32Array = ground.heights
	if h.size() != s.x * s.y or not h.size():
		print("TERRAIN_UNIT invalid grid")
		quit(1)
		return
	low = h[0]
	high = h[0]
	for a in h:
		if not is_finite(a):
			errs.append("nonfinite")
		low = min(low, a)
		high = max(high, a)
	print(
		"grid=",
		s,
		" low=",
		low,
		" high=",
		high,
		" compute_ms=",
		grid - start,
		" build_ms=",
		built - grid
	)
	space = owner.get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 24617
	for i in range(25000):
		var p := bounds.position + Vector2(rng.randf(), rng.randf()) * bounds.size
		sample(p)
	var start_bad := bad
	var start_misses := misses
	# Deliberately sample just inside and outside 48 m chunk boundaries.
	for ix in range(32, s.x - 1, 32):
		for iz in range(1, s.y - 1):
			for d in [-0.01, 0.0, 0.01]:
				sample(bounds.position + Vector2(ix + d, iz + 0.173) * ground.cell)
	for iz in range(32, s.y - 1, 32):
		for ix in range(1, s.x - 1):
			for d in [-0.01, 0.0, 0.01]:
				sample(bounds.position + Vector2(ix + 0.317, iz + d) * ground.cell)
	if bad or misses:
		errs.append([bad, misses])
	print(
		"TERRAIN_UNIT rays=",
		count,
		" centre_bad=",
		start_bad,
		" centre_miss=",
		start_misses,
		" chunk_bad=",
		bad - start_bad,
		" chunk_miss=",
		misses - start_misses,
		" max_delta=",
		worst,
		" worst_at=",
		worst_at,
		" failures=",
		errs.size()
	)
	quit(int(not errs.is_empty()))


func sample(p: Vector2):
	count += 1
	var q = PhysicsRayQueryParameters3D.create(
		Vector3(p.x, high + 20, p.y), Vector3(p.x, low - 20, p.y), 1
	)
	q.hit_back_faces = false
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		misses += 1
		if misses <= 5:
			print("no hit ", p)
		return
	var delta: float = absf(hit.position.y - ground.height(p.x, p.y))
	if delta > worst:
		worst = delta
		worst_at = hit.position
	if delta > .05:
		bad += 1
