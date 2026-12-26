extends SceneTree
## Compare the nose, shoulders and descending centreline on the built collision surface.
## Run from the replay's isolated project, never the active editor.

const Wall = preload("res://src/geo/wall.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("Expected a writable output filename followed by the field IDs.")
		quit(2)
		return
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if not file:
		push_error("Could not write " + args[0])
		quit(2)
		return
	var rows := {}
	for field in args.slice(1):
		var data: Dictionary = load("res://maps/" + field + "_data.gd").DATA
		rows[field] = {}
		for row in data.walls:
			var wall := Wall.new()
			wall.setup(row)
			for r in row.relief:
				if not r.kind in ["cone", "fan"]:
					continue
				var y: float = r.y - r.root * 0.1
				var nose := _depth(wall, r.u, y)
				var left := _depth(wall, r.u - r.half, y)
				var right := _depth(wall, r.u + r.half, y)
				var mid := _depth(wall, r.u, r.y - r.root * 0.5)
				var foot := _depth(wall, r.u, r.y - r.root)
				rows[field][r.id] = {
					"wall": row.id, "kind": r.kind,
					"centre_m": [nose, mid, foot], "sides_m": [left, right]
				}
	file.store_string(JSON.stringify(rows, "  ") + "\n")
	file.close()
	quit(0)


func _depth(wall: Wall, u: float, y: float) -> float:
	var pos := wall.point(u, y)
	var delta := Vector2(pos.x, pos.z) - wall._on_line(u)
	return snappedf(delta.dot(wall._outward(u)), 0.001)
