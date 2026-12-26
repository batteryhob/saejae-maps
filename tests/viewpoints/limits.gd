extends SceneTree
# Diagnostic only. Report which authored floor trims a ridge at a specified X,Z.
const Ground = preload("res://src/geo/ground.gd")


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() < 3 or args.size() % 2 == 0 or not args[0].is_valid_identifier():
		push_error("Expected a map ID and one or more x z pairs")
		quit(2)
		return
	var ground := Ground.new()
	ground.setup(load("res://maps/" + args[0] + "_data.gd").DATA)
	for i in range(1, args.size(), 2):
		if not args[i].is_valid_float() or not args[i + 1].is_valid_float():
			quit(2)
			return
		var point := Vector2(args[i].to_float(), args[i + 1].to_float())
		if not Rect2(ground.origin, Vector2(ground.size - Vector2i.ONE) * Ground.CELL).has_point(point):
			quit(2)
			return
		_report(ground, point)
	quit()


func _report(ground: Ground, point: Vector2):
	var limits := []
	var pull := Ground.Pull.new()
	pull.near = ground._sift(ground._all, point, Rect2i(0, 0, 1, 1), Ground.CELL)
	for place in ground._places:
		pull.clear()
		pull.cap = INF
		if place is Ground.Pad:
			ground._pull_pad(point, place, pull)
		elif place is Ground.Band:
			ground._pull_band(point, place, place.locate(point), pull)
		elif place is Ground.Strip:
			ground._pull_steps(point, PackedInt32Array(range(place.first, place.last)), pull)
		if pull.weight > 0.0:
			limits.append([place.id, pull.sum / pull.weight, "inside"])
		elif not pull.ys.is_empty():
			limits.append([place.id, pull.cap, "cap"])
	limits.sort_custom(func(a, b): return a[1] < b[1])
	var row := {
		"x": point.x, "z": point.y, "final_y": ground.height(point.x, point.y),
		"bare_y": ground._mountain(point, pull.near.peaks).x,
		"lowest": limits.slice(0, 4)
	}
	print("LIMITS ", JSON.stringify(row))
