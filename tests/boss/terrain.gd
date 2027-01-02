extends SceneTree
## godot --headless --path . --script res://tests/boss/terrain.gd
## 장면을 열지 않고 실제 지면의 경사, 보행 연결과 사방의 높이차를 잰다.

const Ground := preload("res://src/geo/ground.gd")
const SANGUN := preload("res://boss/sangun_data.gd")
const SEONGHWANG := preload("res://boss/seonghwang_data.gd")
const TERRACE := Vector2(30, -6)


func _initialize() -> void:
	for source in [SANGUN, SEONGHWANG]:
		var fault := _check(source.DATA, source == SEONGHWANG)
		if not fault.is_empty():
			push_error("[boss] %s %s" % [source.DATA.map, fault])
			quit(1)
			return
	quit(0)


func _check(data: Dictionary, valley: bool) -> String:
	if not data.bounds.has_point(Vector2.ZERO):
		return "마당 중심이 지면 범위 밖"
	var ground := Ground.new()
	ground.setup(data)
	var cells := ground.size - Vector2i.ONE
	var reached := PackedByteArray()
	reached.resize(cells.x * cells.y)
	var center := _index(ground, Vector2.ZERO)
	ground.flood(reached, PackedInt32Array([center]), 1, 0, tan(deg_to_rad(40.0)))
	for i in reached.size():
		if not reached[i]:
			continue
		if i % cells.x in [0, cells.x - 1] or i < cells.x or i >= reached.size() - cells.x:
			var edge := Vector2(i % cells.x, floori(float(i) / cells.x)) + Vector2(0.5, 0.5)
			return "외곽까지 걸어 나감 %s" % (ground.origin + edge * ground.cell)
	var targets := [data.entry, Vector2.ZERO]
	if valley:
		targets.append(TERRACE)
	for point: Vector2 in targets:
		if not data.bounds.has_point(point) or not reached[_index(ground, point)]:
			return "중앙에서 걸어갈 수 없음 %s" % point

	# 입구가 공터 안으로 사라지거나 능선에 막히지 않아야 한다.
	var entry: Vector2 = data.entry
	var level := ground.height(0, 0)
	var start_y := ground.height(entry.x, entry.y)
	var rise := level - start_y
	if entry.y <= 15.0 or (rise if not valley else -rise) < 4.0:
		return "입구와 공터의 고도 관계 확인 %s, %.2f m" % [entry, rise]
	var peak_slope := 0.0
	# 도착 지점 뒤 24 m도 양쪽 5 m씩 비운다. 뒤돌았을 때 시선을 가리는 턱도 검사한다.
	var prev := entry + Vector2.DOWN * 24.0
	for end: Vector2 in [entry] + data.approach + [Vector2.ZERO]:
		var across := prev.direction_to(end).orthogonal()
		var steps := ceili(prev.distance_to(end) * 2.0)
		for i in steps:
			var at := prev.lerp(end, float(i) / steps)
			for offset in range(-10, 11):
				var side := at + across * (offset * 0.5)
				var slope := rad_to_deg(ground.normal(side.x, side.y).angle_to(Vector3.UP))
				if slope >= 30.0 or not data.bounds.has_point(side) or not reached[_index(ground, side)]:
					return "입구 폭 10 m 안의 급경사 또는 끊김 %s (%.2f°)" % [side, slope]
				if end == entry and ground.height(side.x, side.y) > start_y + 0.6:
					return "도착 지점 뒤를 막는 턱 %s" % side
				peak_slope = maxf(peak_slope, slope)
		prev = end
	print("[boss] %s 입구 → 중앙 %.2f m, 폭 10 m 최대 경사 %.2f°" % [data.map, rise, peak_slope])

	var disks := {Vector2.ZERO: 15}
	if valley:
		disks[TERRACE] = 8
	for at: Vector2 in disks:
		var steepest := 0.0
		for degree in 360:
			var ray := Vector2.from_angle(deg_to_rad(degree))
			for step: int in disks[at] * 2 + 1:
				var p := at + ray * (step * 0.5)
				if not data.bounds.has_point(p):
					return "평지 %s 지면 범위 밖" % p
				var slope := rad_to_deg(ground.normal(p.x, p.y).angle_to(Vector3.UP))
				if not is_finite(slope) or slope >= 5.0:
					return "평지 %s 경사 %.2f°" % [p, slope]
				steepest = maxf(steepest, slope)
		print("[boss] %s %s 반경 %d m 최대 경사 %.2f°" % [data.map, at, disks[at], steepest])

	# 방향마다 골짜기는 가장 높은 곳, 봉우리는 가장 낮은 곳을 찾는다.
	var required := 6.0 if valley else 18.0
	var least := INF
	for degree in 360:
		var ray := Vector2.from_angle(deg_to_rad(degree))
		var relief := 0.0
		for distance in range(1, 96):
			var p := ray * distance
			if not data.bounds.has_point(p):
				break
			var delta := ground.height(p.x, p.y) - level
			relief = maxf(relief, delta if valley else -delta)
		if relief < required:
			return "+X 기준 %d° 높이차 %.2f m < %.0f m" % [degree, relief, required]
		least = minf(least, relief)
	print("[boss] %s PASS 보행 %d칸, 사방 최소 높이차 %.2f m" % [data.map, reached.count(1), least])
	return ""


func _index(ground: Ground, point: Vector2) -> int:
	var cell := Vector2i(((point - ground.origin) / ground.cell).floor())
	return cell.y * (ground.size.x - 1) + cell.x
