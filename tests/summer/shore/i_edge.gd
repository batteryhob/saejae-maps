extends SceneTree
# i_s4 물가의 바로 밖을 겹침, 닿음, 뜸으로 나눈다. 읽기만 한다.
# 겹침: 5 cm 밖이 다른 조각의 물속. 뜸: 5 cm 밖의 땅이 드러나 있고 수면보다 2 cm 넘게 낮다. 나머지는 닿음.
# Water.at은 물가 밖 25 cm까지 얇은 물막을 주므로, 뜬 자리는 30 cm 밖에서 한 번 더 물어 마른 땅인지 확인한다.
# godot --headless --path 사본 --script tests/summer/shore/i_edge.gd [-- run0 run1]
const Ground := preload("res://src/geo/ground.gd")
const Wall := preload("res://src/geo/wall.gd")
const Water := preload("res://src/geo/water.gd")


func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var lo := float(args[0]) if args.size() > 1 else 95.0
	var hi := float(args[1]) if args.size() > 1 else 119.0
	var data: Dictionary = load("res://maps/i_data.gd").DATA
	var ground := Ground.new()
	ground.setup(data)
	var walls := {}
	for row: Dictionary in data["walls"]:
		var wall := Wall.new()
		wall.setup(row)
		walls[row["id"]] = wall
	var water := Water.new()
	water.setup(data, ground, walls, load("res://maps/i_water.gd").PLAN)
	var rows: Array = water.sections("i_s4")
	print("SHA ", FileAccess.get_sha256("res://maps/i_data.gd").left(8), " 단면 ", rows.size(), ", 폭포로 떨어지는 끝 단면 x %.1f" % rows[-1]["center"].x)
	for side: String in ["right", "left"]:
		var sum := {"겹침": 0.0, "닿음": 0.0, "뜸": 0.0}
		var over := {5: 0.0, 10: 0.0, 20: 0.0}
		var worst := 0.0
		var at := Vector2.ZERO
		var deep := 0.0  # 30 cm 밖의 땅이 수면보다 가장 낮은 값
		var dry := 0
		var all := 0
		var span := Vector2(INF, -INF)
		for n: int in rows.size() - 1:
			var a: Dictionary = rows[n]
			var b: Dictionary = rows[n + 1]
			var p0 := _flat(a[side])
			var p1 := _flat(b[side])
			if p0.distance_to(p1) < 1e-4:
				continue
			var out := (p1 - p0).orthogonal().normalized()
			if out.dot(_flat(a["center"]) + _flat(b["center"]) - p0 - p1) > 0.0:
				out = -out
			var parts := maxi(4, ceili(p0.distance_to(p1) / 0.05))
			for k: int in parts:
				var u := (k + 0.5) / parts
				var run: float = lerpf(a["run"], b["run"], u)
				if run < lo or run > hi:
					continue
				var p := p0.lerp(p1, u)
				var q := p + out * 0.05
				var up: float = lerpf(a["surface"], b["surface"], u)
				var gap: float = up - ground.height(q.x, q.y)
				var cover: Array = water._cover(q)
				var part := p0.distance_to(p1) / parts
				if not cover.is_empty() and ground.height(q.x, q.y) < cover[0]:
					sum["겹침"] += part
				elif gap <= 0.02:
					sum["닿음"] += part
				else:
					sum["뜸"] += part
					for cm: int in over:
						if gap * 100.0 > cm: over[cm] += part
					span = Vector2(minf(span.x, p.x), maxf(span.y, p.x))
					var r := p + out * 0.3
					all += 1
					if not water.at(r.x, r.y).get("wet", false):
						dry += 1
						deep = maxf(deep, up - ground.height(r.x, r.y))
					if gap > worst:
						worst = gap
						at = p
		print("EDGE %s: 겹침 %.2f m, 닿음 %.2f m, 뜸 %.2f m (x %.1f~%.1f) / 5 cm 넘게 %.2f m, 10 cm %.2f m, 20 cm %.2f m / 최대 %.1f cm (%.1f, %.1f) / 30 cm 밖이 마른 표본 %d/%d, 그 땅은 수면보다 최대 %.1f cm 낮다" % [
			"북" if side == "right" else "남", sum["겹침"], sum["닿음"], sum["뜸"], span.x, span.y, over[5], over[10], over[20], worst * 100.0, at.x, at.y, dry, all, deep * 100.0])
	quit()
