extends SceneTree
## godot --headless --path . --script res://tests/boss/terrain.gd
## 장면을 열지 않고 실제 지면의 경사, 보행 연결과 사방의 높이차를 잰다.

const Ground := preload("res://src/geo/ground.gd")
const SANGUN := preload("res://boss/sangun_data.gd")
const SEONGHWANG := preload("res://boss/seonghwang_data.gd")
const KKUGURI := preload("res://boss/kkuguri_data.gd")
const GANGCHEORI := preload("res://boss/gangcheori_data.gd")


func _initialize() -> void:
	for source in [SANGUN, SEONGHWANG, KKUGURI, GANGCHEORI]:
		var fault := _check(source.DATA, source == SEONGHWANG)
		if not fault.is_empty():
			push_error("[boss] %s %s" % [source.DATA.map, fault])
			quit(1)
			return
	quit(0)


func _check(data: Dictionary, valley: bool) -> String:
	var hub: Vector2 = data.get("fork", Vector2.ZERO)
	if not data.bounds.has_point(hub):
		return "마당 중심이 지면 범위 밖"
	# 산맥과 진입로를 제외한 정상 공터의 동서 최대 폭을 잰다.
	if data.map in ["sangun", "gangcheori"]:
		var limits := Vector2(40, 43) if data.map == "sangun" else Vector2(42, 45)
		var west := INF
		var east := -INF
		for corner: Array in data.floors[0].poly:
			west = minf(west, corner[0])
			east = maxf(east, corner[0])
		var width := east - west
		if not (limits.x <= width and width <= limits.y):
			return "정상 공터 폭 %.2f m, 기준 %.0f~%.0f m" % [width, limits.x, limits.y]
		print("[boss] %s 정상 공터 폭 %.2f m" % [data.map, width])
	var ground := Ground.new()
	ground.setup(data)
	var cells := ground.size - Vector2i.ONE
	var reached := PackedByteArray()
	reached.resize(cells.x * cells.y)
	var center := _index(ground, hub)
	ground.flood(reached, PackedInt32Array([center]), 1, 0, tan(deg_to_rad(40.0)))
	for i in reached.size():
		if not reached[i]:
			continue
		if i % cells.x in [0, cells.x - 1] or i < cells.x or i >= reached.size() - cells.x:
			var edge := Vector2(i % cells.x, floori(float(i) / cells.x)) + Vector2(0.5, 0.5)
			return "외곽까지 걸어 나감 %s" % (ground.origin + edge * ground.cell)
	var targets := [data.entry, hub]
	if data.has("vista"):
		targets.append(data.vista)
	for point: Vector2 in targets:
		if not data.bounds.has_point(point) or not reached[_index(ground, point)]:
			return "중앙에서 걸어갈 수 없음 %s" % point

	# 입구가 공터 안으로 사라지거나 능선에 막히지 않아야 한다.
	var entry: Vector2 = data.entry
	if valley:
		var shrine: Vector2 = data.vista
		if not is_zero_approx(entry.x) or not is_zero_approx(shrine.x) or shrine.y >= -23.0:
			return "성황당 터는 입구 정면에서 중앙 공터 너머에 있어야 함 %s" % shrine
	var level := ground.height(hub.x, hub.y)
	var start_y := ground.height(entry.x, entry.y)
	var rise := level - start_y
	var length := _approach_length(entry, data.floors[0].poly)
	if not (length > 0.0 and length <= 8.0) or entry.length() - length <= 15.0:
		return "입구에서 공터까지의 거리 확인 %.2f m" % length
	var downhill := valley or data.has("banks")
	if (-rise if downhill else rise) <= 0.0:
		return "입구와 공터의 고도 관계 확인 %s, %.2f m" % [entry, rise]
	# 공터와 성황당 터 사이에도 입구와 같은 폭의 완만한 길이 이어져야 한다.
	var route: Array = [entry] + data.approach + [hub]
	if valley:
		route.append(data.vista)
	print("[boss] %s 입구 길이 %.2f m, %s까지 고도차 %.2f m" % [
			data.map, length, "갈림길" if data.has("fork") else "중앙", rise])
	# 도착 지점 뒤 24 m도 양쪽 5 m씩 비운다.
	route.push_front(entry + Vector2.DOWN * 24.0)
	var fault := _corridor(ground, reached, route, 10, start_y + 0.6)
	if fault:
		return fault
	if data.has("banks"):
		# 물을 가로지르지 않고 좌우 둔덕 끝까지 이어지는 별개 동선을 검사한다.
		if data.banks.size() != 2 or data.banks[0][-1].x >= 0 or data.banks[1][-1].x <= 0:
			return "말굽 양쪽 길의 방향을 확인할 것"
		var lengths: Array[float] = []
		for bank: Array in data.banks:
			var path := [hub] + bank
			fault = _corridor(ground, reached, path, 6)
			if fault:
				return fault
			var bank_length := 0.0
			for i in range(1, path.size()):
				bank_length += path[i - 1].distance_to(path[i])
			if not (30.0 <= bank_length and bank_length <= 32.0):
				return "갈림길에서 %s까지 %.2f m, 기준 30~32 m" % [bank[-1], bank_length]
			lengths.append(bank_length)
		# 굽이와 끝 지점이 달라도 갈림길에서 걸어가는 거리는 비슷해야 한다.
		if absf(lengths[0] - lengths[1]) > 0.05 * maxf(lengths[0], lengths[1]):
			return "양쪽 둔덕 길이 차이가 5%%를 넘음 %.2f m, %.2f m" % lengths
		print("[boss] 갈림길에서 왼쪽 %.2f m, 오른쪽 %.2f m" % lengths)
		var rim := _mountains(ground, data.bounds, level + 10.0)
		if rim < 270:
			return "물길 주변에 분지 지형이 부족함 %d/360" % rim
		print("[boss] %s PASS 보행 %d칸, 갈림길보다 10 m 높은 능선 %d/360" % [data.map, reached.count(1), rim])
		return ""

	var disks := {Vector2.ZERO: 15}
	if data.has("vista"):
		disks[data.vista] = 8 if valley else 2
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
	# 분지에서는 북쪽 터와 남쪽 입구만 낮은 안부로 연다.
	var low_passes := 0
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
		var required := 18.0
		if valley:
			var entrance := absf(ray.angle_to(entry)) < deg_to_rad(28.0)
			var terrace := absf(ray.angle_to(data.vista)) < deg_to_rad(25.0)
			required = 2.0 if entrance or terrace else 6.0
			if relief < 6.0:
				low_passes += 1
		if relief < required:
			return "+X 기준 %d° 높이차 %.2f m < %.0f m" % [degree, relief, required]
		least = minf(least, relief)
	if data.map == "gangcheori":
		var skyline := _mountains(ground, data.bounds, level + 1.65)
		print("[boss] 강철이전 지면 능선이 눈높이 위인 방향 %d/360" % skyline)
		if skyline < 270:
			return "공터 주위의 산맥이 너무 낮음"
	if low_passes > 90:
		return "분지 외곽의 4분의 1 넘게 낮음 %d°" % low_passes
	print("[boss] %s PASS 보행 %d칸, 사방 최소 높이차 %.2f m" % [data.map, reached.count(1), least])
	return ""


func _corridor(ground: Ground, reached: PackedByteArray, route: Array, width: int, first_limit := INF) -> String:
	var bounds := Rect2(ground.origin, Vector2(ground.size - Vector2i.ONE) * ground.cell)
	var peak := 0.0
	for segment in range(1, route.size()):
		var prev: Vector2 = route[segment - 1]
		var end: Vector2 = route[segment]
		var across := prev.direction_to(end).orthogonal()
		var steps := maxi(1, ceili(prev.distance_to(end) * 2.0))
		for i in steps + 1:
			var at := prev.lerp(end, float(i) / steps)
			for offset in range(-width, width + 1):
				var side := at + across * (offset * 0.5)
				if not bounds.has_point(side):
					return "동선이 지면 범위 밖 %s" % side
				var slope := rad_to_deg(ground.normal(side.x, side.y).angle_to(Vector3.UP))
				if not is_finite(slope) or slope >= 30.0 or not reached[_index(ground, side)]:
					return "동선 폭 %d m 안의 급경사 또는 끊김 %s (%.2f°)" % [width, side, slope]
				if segment == 1 and ground.height(side.x, side.y) > first_limit:
					return "도착 지점 뒤를 막는 턱 %s" % side
				peak = maxf(peak, slope)
	print("[boss] %s까지 폭 %d m 최대 경사 %.2f°" % [route[-1], width, peak])
	return ""


# 낙차 검사의 95 m 바깥에도 실제 산줄기가 있다. 원경 메시를 제외한 전체 지형을 센다.
func _mountains(ground: Ground, bounds: Rect2, level: float) -> int:
	var above := 0
	for degree in 360:
		var ray := Vector2.from_angle(deg_to_rad(degree))
		var p := ray * 32.0
		while bounds.has_point(p):
			if ground.height(p.x, p.y) > level:
				above += 1
				break
			p += ray * 0.5
	return above


func _index(ground: Ground, point: Vector2) -> int:
	var cell := Vector2i(((point - ground.origin) / ground.cell).floor())
	return cell.y * (ground.size.x - 1) + cell.x


# 도착점에서 중앙을 향한 선분이 공터의 설계 윤곽과 처음 만나는 거리.
func _approach_length(entry: Vector2, poly: Array) -> float:
	var nearest := INF
	var prev := Vector2(poly[-1][0], poly[-1][1])
	for pt: Array in poly:
		var next := Vector2(pt[0], pt[1])
		var hit = Geometry2D.segment_intersects_segment(entry, Vector2.ZERO, prev, next)
		if hit != null:
			nearest = minf(nearest, entry.distance_to(hit))
		prev = next
	return nearest
