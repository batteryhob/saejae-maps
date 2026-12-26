extends SceneTree
# Read continuous input frames after a completed run. The data are terrain heights only.
const Ground = preload("res://src/geo/ground.gd")


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or not args[0].is_valid_identifier():
		quit(2)
		return
	var frames := FileAccess.open(args[1], FileAccess.READ)
	if not frames or not args[2].is_absolute_path() or FileAccess.file_exists(args[2]):
		quit(2)
		return
	var ground := Ground.new()
	ground.setup(load("res://maps/" + args[0] + "_data.gd").DATA)
	var rows := []
	var valid := false
	var start := Vector3.ZERO
	var dropped := 0
	while not frames.eof_reached():
		var line := frames.get_line()
		if line.strip_edges().is_empty():
			continue
		var frame: Dictionary = JSON.parse_string(line)
		if frame.get("map", "") != args[0] or frame.get("state") != "ground" or not frame.get("on_floor", false):
			valid = false
			continue
		var p: Array = frame.pos
		var end := Vector3(p[0], p[1], p[2])
		if not valid:
			start = end
			valid = true
			continue
		var step := Vector2(end.x - start.x, end.z - start.z)
		if step.length() < 5.0:
			continue
		if step.length() > 5.5 or absf(ground.height(end.x, end.z) - end.y) > 0.5:
			dropped += 1
		else:
			var side := step.normalized().orthogonal()
			var here := Vector2(end.x, end.z)
			var left := _rise(ground, here, side)
			var right := _rise(ground, here, -side)
			if left < 0 or right < 0:
				dropped += 1
			else:
				rows.append([int(frame.tick), frame.floor, snappedf(end.x, 0.01),
					snappedf(end.z, 0.01), snappedf(end.y, 0.01), left, right])
		start = end
	if rows.is_empty():
		push_error("No ground samples in " + args[0])
		quit(2)
		return
	var smaller := []
	var deep := 0
	var open := 0
	for row in rows:
		var low: float = minf(row[5], row[6])
		smaller.append(low)
		if low >= 20.0:
			deep += 1
		if low < 5.0:
			open += 1
	smaller.sort()
	var count := smaller.size()
	var median: float = (smaller[(count - 1) >> 1] + smaller[count >> 1]) * 0.5
	var output := FileAccess.open(args[2], FileAccess.WRITE)
	if not output:
		quit(2)
		return
	output.store_string(JSON.stringify({"map":args[0], "frames_sha256":FileAccess.get_sha256(args[1]),
		"samples":count, "dropped":dropped, "median_lower_m":median, "both_at_least_20m":deep,
		"either_under_5m":open, "rows":rows}))
	output.close()
	print("VALLEY ", args[0], " n=", count, " median=", median, " deep=", deep, " open=", open)
	quit()


func _rise(ground: Ground, here: Vector2, side: Vector2) -> float:
	var bounds := Rect2(ground.origin, Vector2(ground.size - Vector2i.ONE) * Ground.CELL)
	var base := ground.height(here.x, here.y)
	var rise := 0.0
	for distance in range(2, 61, 2):
		var spot := here + distance * side
		if not bounds.has_point(spot):
			return -1.0
		rise = maxf(rise, ground.height(spot.x, spot.y) - base)
	return snappedf(rise, 0.01)
