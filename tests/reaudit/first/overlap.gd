extends SceneTree
## floor_at은 겹치는 두 바닥 중 더 깊은 하나만 돌려준다. 원래 판정은 남기고, 기록된 발 위치에서 두 선언 폭의 안쪽 거리를 각각 잰다.
const Ground = preload("res://src/geo/ground.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var source := args[0] if not args.is_empty() else "res://docs/art-review/runs/contact.json"
	var cases: Variant = JSON.parse_string(FileAccess.get_file_as_string(source))
	if not cases is Dictionary or cases.is_empty():
		quit(1)
		return
	var g := Ground.new()
	g.setup(load("res://maps/a_data.gd").DATA)
	var stats := {}
	var ok := true
	for key: String in cases:
		var min_main := INF
		var shared := 0
		var labels := 0
		var grounded := 0
		var max_delta := 0.0
		var previous_tick := -1
		for row: Array in cases[key]:
			# 실시간 입력은 경사각도 전한다. 과거 네 칸짜리 자료에는 기본 접지 여유만 적용한다.
			if row.size() != (4 if args.is_empty() else 5) or row[0] <= previous_tick:
				ok = false
				break
			previous_tick = int(row[0])
			var p := Vector2(row[1], row[3])
			if g.floor_at(p.x, p.y) == "a_f23":
				labels += 1
			var main := _inside(g, p, "a_f5")
			if main >= 0.0 and _inside(g, p, "a_f23") >= 0.0:
				shared += 1
			min_main = minf(main, min_main)
			var slope := float(row[4]) if row.size() == 5 else 0.0
			var delta := absf(float(row[2]) - g.height(p.x, p.y))
			max_delta = maxf(max_delta, delta)
			# player.gd의 _floor_underfoot, _sole에 맞춰 상판과 아래 바닥을 구별한다.
			if slope >= 0.0 and slope <= 40.0 and delta < 0.06 + 0.35 * (1.0 / cos(deg_to_rad(slope)) - 1.0):
				grounded += 1
		stats[key] = {"samples": cases[key].size(), "shared": shared, "f23": labels, "grounded": grounded,
			"min_main_margin_m": min_main, "max_y_delta_m": max_delta}
		ok = ok and labels == shared and grounded == labels and labels == cases[key].size() and labels > 0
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
