extends SceneTree
## godot --headless --path . --script res://tests/boss/river.gd
## 꾸구리전의 세 유입 폭포와 오른쪽 낙차, 말굽 안팎의 물 판정과 실제 수면을 확인한다.

const POOL := Vector2(0, -5)
const STEP := 0.25


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var field := preload("res://boss/kkuguri.tscn").instantiate()
	root.add_child(field)
	var error := _check(field)
	if error:
		push_error("[river] " + error)
	quit(1 if error else 0)


func _surface(field: Node, path: NodePath) -> TriangleMesh:
	var node := field.get_node_or_null(path) as MeshInstance3D
	if not node or not node.is_visible_in_tree() or not node.mesh or not node.mesh.get_surface_count():
		return null
	var sheet := TriangleMesh.new()
	if not sheet.create_from_faces(node.global_transform * node.mesh.get_faces()):
		return null
	return sheet


func _check(field: Node) -> String:
	var sheet := _surface(field, ^"River")
	var falls := _surface(field, ^"Falls")
	if not sheet or not falls:
		return "강 또는 폭포 메시 누락"
	var water: RefCounted = field.water
	var fault := _falls(water, falls)
	if fault:
		return fault
	fault = _channels(water, sheet)
	if fault:
		return fault
	var pool: Dictionary = water.at(POOL.x, POOL.y)
	if not pool.get("wet", false) or pool.depth < 1.0:
		return "중앙 소가 말랐거나 수심 1 m 미만"
	# 두 길의 길이와 방향이 다르므로 실제 보행선 전체가 물 밖에 있어야 한다.
	var banks: Array = field.data.banks
	for bank: Array in banks:
		var start: Vector2 = field.data.fork
		for end: Vector2 in bank:
			var steps := maxi(1, ceili(start.distance_to(end) / STEP))
			for i in steps + 1:
				var p := start.lerp(end, float(i) / steps)
				if water.at(p.x, p.y).get("wet", false) or field.ground.height(p.x, p.y) <= pool.surface:
					return "둔덕 위 보행로가 잠김 %s" % p
			start = end

	# flowline은 단면 사이에서 한 점이라도 마르면 빈 배열을 돌려준다.
	var line: PackedVector3Array = water.flowline("rapids", STEP)
	if line.is_empty() or line[0].x >= banks[0][-1].x or line[-1].x <= banks[1][-1].x:
		return "왼쪽 상류에서 오른쪽 하류까지 물길이 이어지지 않음"
	if line[0].y <= pool.surface or line[-1].y >= pool.surface:
		return "상류 → 중앙 소 → 오른쪽 하류 순서로 수위가 낮아지지 않음"
	var middle := line[0]
	for i in range(1, line.size()):
		var point := line[i]
		if point.y > line[i - 1].y + 0.003:
			return "물길 중간 수위 역전 %s" % point
		if absf(point.x) < absf(middle.x):
			middle = point
		# 유출부의 수면은 낙차를 따라 낮아진다. 열린 양 끝을 제외하고 강바닥까지 검사한다.
		if i < line.size() - 1:
			var bed := Vector3(point.x, field.ground.height(point.x, point.z), point.z)
			if sheet.intersect_segment(point + Vector3.UP * 0.5, bed).is_empty():
				return "물길 수면이 끊김 %s" % point

	var center := Vector2(middle.x, middle.z)
	var count := maxi(1, ceili(POOL.distance_to(center) / STEP))
	for i in count:
		var at := POOL.lerp(center, float(i) / count)
		var spot: Dictionary = water.at(at.x, at.y)
		if not spot.get("wet", false) or not _covered(sheet, Vector3(at.x, spot.surface, at.y)):
			return "중앙 소와 본류 사이 수면이 끊김 %s" % at
	# 굽이 안쪽은 중심선이 이어져도 두 수면 사이로 강바닥이 보일 수 있다.
	fault = _surface_gap(water, sheet, Rect2(-40, -31, 80.5, 50), 0.5)
	if fault:
		return fault
	# 오른쪽 굽이부터 낙수면으로 넘어가는 단면 직전까지 더 촘촘히 잰다.
	var outlet_x := line[-1].x
	if outlet_x <= 40.0:
		return "유출부가 전장 수역 안쪽으로 들어옴"
	fault = _surface_gap(water, sheet, Rect2(32, -14, outlet_x - 32, 26), STEP)
	if fault:
		return fault
	for x in [-33.0, 33.0]:
		var error := _outside(water, sheet, x)
		if error:
			return error
	print("[river] PASS 꾸구리전 말굽 안팎 수면, 수심 %.2f m, 주폭포 아래 %.2f → 소 %.2f → 유출부 %.2f m, 본류와 소 %d점" % [
			pool.depth, line[0].y, pool.surface, line[-1].y, line.size() + count])
	return ""


func _falls(water: RefCounted, sheet: TriangleMesh) -> String:
	var falls := {}
	for fall: Dictionary in water.falls():
		falls[fall.id] = fall
	if water.falls().size() != 4 or not falls.has_all(["main_fall", "left_fall", "right_fall", "outlet"]):
		return "유입 폭포 세 곳과 오른쪽 유출 폭포 한 곳이 필요함"
	var main: Dictionary = falls.main_fall
	var outlet: Dictionary = falls.outlet
	if main.top.x >= 0 or main.top.z <= 0 or main.to != "rapids":
		return "큰 폭포가 왼쪽 뒤에서 본류로 들어와야 함"
	if outlet.from != "rapids" or outlet.foot.x <= outlet.top.x or absf(outlet.top.z) > outlet.top.x * tan(deg_to_rad(15.0)):
		return "본류의 유출 폭포가 오른쪽 3시 방향이 아님"

	var main_flow: float = water.sections(main.from).back().flow
	var total := main_flow
	for fall: Dictionary in [falls.left_fall, falls.right_fall]:
		var flow: float = water.sections(fall.from).back().flow
		if fall.top.z >= 0 or flow <= 0.0 or flow >= main_flow or fall.width >= main.width:
			return "앞쪽 두 폭포는 왼쪽 뒤의 주폭포보다 좁고 유량이 작아야 함 " + fall.id
		if water.reach(fall.to).down != main.to:
			return "앞쪽 폭포가 본류에 합쳐지지 않음 " + fall.id
		total += flow
	var discharge: float = water.sections(outlet.from).back().flow
	if not is_equal_approx(total, discharge):
		return "유입 유량 합 %.2f와 유출부 %.2f 불일치" % [total, discharge]
	var exits := 0
	for river: Dictionary in water.rivers():
		if river.into == "":
			exits += 1
			if river.reaches.back() != outlet.to:
				return "오른쪽 낙차 밖으로 새는 물길 " + river.id
	if exits != 1:
		return "유출 물길이 하나여야 함"

	for fall: Dictionary in falls.values():
		var before: Dictionary = water.sections(fall.from).back()
		var after: Dictionary = water.sections(fall.to).front()
		if not is_equal_approx(before.flow, after.flow):
			return "낙차 전후의 유량 불일치 " + fall.id
		# 낙수가 하류 첫 단면보다 멀리 떨어질 수 있어 검사선을 폭포 폭의 절반만큼 연장한다.
		var top: Vector3 = before.center
		var foot: Vector3 = after.center
		if top.y <= foot.y:
			return "폭포의 낙차가 없음 " + fall.id
		for i in range(1, 10):
			var a := top
			var b := foot
			a.y = lerpf(top.y, foot.y, i / 10.0)
			b.y = a.y
			var margin: Vector3 = a.direction_to(b) * (fall.width * 0.5)
			if sheet.intersect_segment(a - margin, b + margin).is_empty():
				return "%s 낙수면이 끊김 (높이 %.2f m)" % [fall.id, a.y]
	print("[river] 유입 폭포 3곳 → 동쪽 낙차 1곳, 총유량 %.2f m³/s" % total)
	return ""


func _channels(water: RefCounted, sheet: TriangleMesh) -> String:
	for river: Dictionary in water.rivers():
		for id: String in river.reaches:
			if id == "rapids":
				continue  # 본류는 수면과 강바닥, 수위 변화까지 따로 검사한다.
			var line: PackedVector3Array = water.flowline(id, STEP)
			if line.is_empty():
				return "단면 사이에서 물길이 끊김 " + id
			for i in range(1, line.size() - 1):
				if not _covered(sheet, line[i]):
					return "%s 수면이 끊김 %s" % [id, line[i]]
	return ""


func _outside(water: RefCounted, sheet: TriangleMesh, x: float) -> String:
	# 물길이 휘어도 되지만 앞줄에서 이어져 온 수면만 다음 줄로 넘긴다.
	var width := roundi(7.0 / STEP)
	var previous := {}
	var z := 4.0
	while z >= -25.0:
		var row := {}
		for i in range(-width, width + 1):
			if not previous.is_empty() and not (i in previous or i - 1 in previous or i + 1 in previous):
				continue
			var px := x + i * STEP
			var spot: Dictionary = water.at(px, z)
			if not spot.get("wet", false) or not _covered(sheet, Vector3(px, spot.surface, z)):
				continue
			if z <= -12.0 and spot.reach == "rapids":
				return ""
			row[i] = true
		if row.is_empty():
			return "말굽 바깥 수면이 끊김 (x=%.0f 부근, z=%.2f)" % [x, z]
		previous = row
		z -= STEP
	return "말굽 바깥 물길이 본류와 만나지 않음 (x=%.0f 부근)" % x


func _surface_gap(water: RefCounted, sheet: TriangleMesh, area: Rect2, step: float) -> String:
	for ix in ceili(area.size.x / step):
		for iz in ceili(area.size.y / step):
			var at := area.position + Vector2(ix, iz) * step
			var spot: Dictionary = water.at(at.x, at.y)
			if not spot.get("wet", false) or spot.depth < 0.25:
				continue
			if not _covered(sheet, Vector3(at.x, spot.surface, at.y)):
				return "물 판정 안에서 강바닥 노출 %s" % at
	return ""


func _covered(sheet: TriangleMesh, point: Vector3) -> bool:
	var delta := Vector3.UP * 0.5
	return not sheet.intersect_segment(point + delta, point - delta).is_empty()
