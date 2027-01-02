extends SceneTree
## godot --headless --path . --script res://tests/boss/river.gd
## 꾸구리전의 중앙 소, 말굽 양 바깥 물길과 오른쪽 물목에서 실제 수면과 물 판정을 함께 확인한다.

const POOL := Vector2(0, -5)
const BANK := 18.0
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


func _check(field: Node) -> String:
	var river := field.get_node_or_null("River") as MeshInstance3D
	if not river or not river.is_visible_in_tree() or not river.mesh or not river.mesh.get_surface_count():
		return "강 수면 메시 없음"
	var sheet := TriangleMesh.new()
	if not sheet.create_from_faces(river.global_transform * river.mesh.get_faces()):
		return "강 수면 삼각형 생성 실패"

	var water = field.water
	var pool: Dictionary = water.at(POOL.x, POOL.y)
	if not pool.get("wet", false) or pool.depth < 1.0:
		return "중앙 소가 말랐거나 수심 1 m 미만"
	for x in [-BANK, BANK]:
		if water.at(x, POOL.y).get("wet", false) or field.ground.height(x, POOL.y) <= pool.surface:
			return "말굽 길이 수면 위로 드러나지 않음 (x=%s)" % x

	# flowline은 단면 사이에서 한 점이라도 마르면 빈 배열을 돌려준다.
	var line: PackedVector3Array = water.flowline("rapids", STEP)
	if line.is_empty() or line[0].x >= -BANK or line[-1].x <= BANK:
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
		# 양 끝은 메시의 열린 테두리여서 교차 검사에서 제외한다.
		if i < line.size() - 1 and not _covered(sheet, point):
			return "물길 수면이 끊김 %s" % point

	var center := Vector2(middle.x, middle.z)
	var count := maxi(1, ceili(POOL.distance_to(center) / STEP))
	for i in count:
		var at := POOL.lerp(center, float(i) / count)
		var spot: Dictionary = water.at(at.x, at.y)
		if not spot.get("wet", false) or not _covered(sheet, Vector3(at.x, spot.surface, at.y)):
			return "중앙 소와 본류 사이 수면이 끊김 %s" % at
	if water.zones("join").size() < 2:
		return "말굽 바깥 물길의 합류 지점 누락"
	for reach in ["west_arm", "east_arm"]:
		if water.flowline(reach, STEP).is_empty():
			return "말굽 바깥 물길의 단면 사이가 마름 (%s)" % reach
	for x in [-33.0, 33.0]:
		var error := _outside(water, sheet, x)
		if error:
			return error
	print("[river] PASS 꾸구리전 양쪽 바깥 물길 합류, 수심 %.2f m, 상류 %.2f → 소 %.2f → 하류 %.2f m, 본류와 소 %d점" % [
			pool.depth, line[0].y, pool.surface, line[-1].y, line.size() + count])
	return ""


func _outside(water: RefCounted, sheet: TriangleMesh, x: float) -> String:
	# 물길이 휘어도 되지만 앞줄에서 이어져 온 수면만 다음 줄로 넘긴다.
	var width := roundi(5.0 / STEP)
	var previous := {}
	var z := 8.0
	while z >= -25.0:
		var row := {}
		for i in range(-width, width + 1):
			if not previous.is_empty() and not (i in previous or i - 1 in previous or i + 1 in previous):
				continue
			var px := x + i * STEP
			var spot: Dictionary = water.at(px, z)
			if not spot.get("wet", false) or not _covered(sheet, Vector3(px, spot.surface, z)):
				continue
			if z <= -22.0 and spot.reach == "rapids":
				return ""
			row[i] = true
		if row.is_empty():
			return "말굽 바깥 수면이 끊김 (x=%.0f 부근, z=%.2f)" % [x, z]
		previous = row
		z -= STEP
	return "말굽 바깥 물길이 본류와 만나지 않음 (x=%.0f 부근)" % x


func _covered(sheet: TriangleMesh, point: Vector3) -> bool:
	var delta := Vector3.UP * 0.5
	return not sheet.intersect_segment(point + delta, point - delta).is_empty()
