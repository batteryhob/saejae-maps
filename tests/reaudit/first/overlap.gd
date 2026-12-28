extends SceneTree
## floor_at은 겹치는 두 바닥 중 더 깊은 하나만 돌려준다. 원래 판정은 남기고, 기록된 발 위치에서 두 선언 폭의 안쪽 거리를 각각 잰다.
const Ground = preload("res://src/geo/ground.gd")


func _initialize() -> void:
	var g := Ground.new()
	g.setup(load("res://maps/a_data.gd").DATA)
	var cases: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/art-review/runs/contact.json"))
	var stats := {}
	var ok := true
	for key: String in cases:
		var min_main := INF
		var shared := 0
		var labels := 0
		for row: Array in cases[key]:
			var p := Vector2(row[1], row[3])
			if g.floor_at(p.x, p.y) == "a_f23":
				labels += 1
			var main := _inside(g, p, "a_f5")
			if main >= 0.0 and _inside(g, p, "a_f23") >= 0.0:
				shared += 1
			min_main = minf(main, min_main)
		stats[key] = {"samples": cases[key].size(), "shared": shared, "f23": labels, "min_main_margin_m": min_main}
		ok = ok and labels == shared and labels == cases[key].size() and labels > 0
	print(JSON.stringify(stats))
	quit(0 if ok else 1)


func _inside(g: RefCounted, p: Vector2, id: String) -> float:
	var pull := Ground.Pull.new()
	pull.near = g._all
	pull.inner = true
	for place: RefCounted in g._places:
		if place.id == id:
			pull.clear()
			g._pull_steps(p, PackedInt32Array(range(place.first, place.last)), pull)
			return pull.deep - Ground.TOE
	return -INF
