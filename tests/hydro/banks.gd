extends SceneTree
## 강변 표본. 이웃한 두 단면의 물가 줄을 열 등분해 조각마다 가운데에서 바깥 5 cm를 묻는다. 6B README의 정의와 같다. 읽기만 한다.
## 마른 땅이고 계획 수면보다 5 cm 넘게 낮으면 걸린 것이다. 안쪽 1 cm나 5 cm가 젖는지도 본다.
## 프로젝트에서 godot --headless --script res://tests/hydro/banks.gd -- 결과.json

const Ground := preload("res://src/geo/ground.gd")
const Wall := preload("res://src/geo/wall.gd")
const OUT := 0.05
const LOW := 0.05


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var data: Dictionary = load("res://maps/d_data.gd").DATA
	var clock := Time.get_ticks_msec()
	var ground := Ground.new()
	ground.setup(data)
	var walls := {}
	for row: Dictionary in data["walls"]:
		var wall := Wall.new()
		wall.setup(row)
		walls[row["id"]] = wall
	print("지면 ", Time.get_ticks_msec() - clock, " ms")
	clock = Time.get_ticks_msec()
	var water: RefCounted = load("res://src/geo/water.gd").new()
	water.setup(data, ground, walls, load("res://maps/d_water.gd").PLAN)
	print("물 ", Time.get_ticks_msec() - clock, " ms")
	var sites: Array = []
	var asked := 0
	var edges := 0
	var largest := 0.0
	var breaks: Array = []
	var bands := {0.02: 0, 0.05: 0, 0.1: 0, 0.2: 0}
	for id: String in ["d_s3", "d_s4", "d_s5", "d_s6", "d_s7", "d_s8"]:
		var rows: Array = water.sections(id)
		for n: int in rows.size() - 1:
			for side: String in ["left", "right"]:
				var a := _flat(rows[n][side])
				var b := _flat(rows[n + 1][side])
				var inward := (_flat(rows[n]["center"]) + _flat(rows[n + 1]["center"])) * 0.5 - (a + b) * 0.5
				var out := (b - a).orthogonal().normalized()
				if out.dot(inward) > 0.0:
					out = -out
				for k: int in 10:
					asked += 1
					var t := (k + 0.5) * 0.1
					var p := a.lerp(b, t)
					var q := p + out * OUT
					var here: Dictionary = water.at(q.x, q.y)
					var planned: float = lerpf(rows[n]["surface"], rows[n + 1]["surface"], t)
					var y: float = ground.height(q.x, q.y)
					# 원래 표본 밖으로 물가가 움직인 경우에도, 실제 젖은 쪽에서 마른 쪽까지 좁혀서 본다.
					if planned - y > 0.02 or here.get("wet", false):
						var start := p - out * OUT
						var stop := q + out * 0.25 if here.get("wet", false) else q
						var inner_probe: Dictionary = water.at(start.x, start.y)
						if inner_probe.get("wet", false) and not water.at(stop.x, stop.y).get("wet", false):
							edges += 1
							for depth_step: int in 10:
								var mid := (start + stop) * 0.5
								var hit: Dictionary = water.at(mid.x, mid.y)
								if hit.get("wet", false):
									start = mid
									inner_probe = hit
								else:
									stop = mid
							largest = maxf(largest, inner_probe.depth)
							if inner_probe.depth > LOW:
								breaks.append([id, n, start.x, start.y, inner_probe.depth])
					if here.get("wet", false) or planned - y <= 0.02:
						continue
					var inner: Dictionary = {}
					for d: float in [0.01, 0.05]:
						inner = water.at((p - out * d).x, (p - out * d).y)
						if inner.get("wet", false):
							break
					for band: float in bands:
						if planned - y > band:
							bands[band] += 1
					if planned - y > LOW:
						sites.append({"reach": id, "side": side, "n": n, "run": lerpf(rows[n]["run"], rows[n + 1]["run"], t), "length": a.distance_to(b) * 0.1,
							"planned_m": planned, "ground_m": y, "diff": planned - y, "xz": [q.x, q.y], "inner_wet": inner.get("wet", false), "inner_height": inner.get("surface", 0.0)})
	sites.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["diff"] > b["diff"])
	var long := 0.0
	for s: Dictionary in sites:
		long += s["length"]
	print("표본 %d, 걸린 곳 %d, 물가 길이 %.2f m, 최대 %.2f cm, 안쪽이 젖은 곳 %d. 2/5/10/20 cm 넘는 수 %s" % [asked, sites.size(), long, (sites[0]["diff"] if sites else 0.0) * 100.0,
		sites.filter(func(s: Dictionary) -> bool: return s["inner_wet"]).size(), str(bands.values())])
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	file.store_string(JSON.stringify({"n": asked, "sites": sites, "water_sha256": FileAccess.get_sha256("res://src/geo/water.gd"),
		"bands": bands, "length_m": long, "extra_probes": edges, "extra_peak_depth_m": largest, "extra_breaks": breaks}, " ", true, true))
	file.close()
	quit(0 if sites.is_empty() and breaks.is_empty() and asked > 0 else 1)


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)
