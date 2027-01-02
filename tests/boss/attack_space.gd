extends RefCounted
## walk.gd에서 실제 장면의 충돌을 검사한다. 거리와 높이는 지형 검수용이며 보스의 판정값은 아니다.

const Player := preload("res://src/player/player.gd")


static func check(field: Node3D) -> String:
	match field.data.map:
		"sangun", "seonghwang":
			return _duel(field)
		"kkuguri":
			return _river(field)
		"gangcheori":
			for radius: float in [35.0, 39.0]:
				var fault := _cliff(field, radius)
				if fault:
					return fault
			return ""
	return "전투 공간 검사 누락 " + field.data.map


static func _above(field: Node3D, at: Vector2, height: float) -> Vector3:
	return Vector3(at.x, field.ground.height(at.x, at.y) + height, at.y)


static func _blocked(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(a, b, Player.LAYER_WORLD)
	return not space.intersect_ray(ray).is_empty()


static func _duel(field: Node3D) -> String:
	# 산군은 마당을 가로지르고, 성황신은 정면에서 플레이어의 횡이동을 겨냥한다.
	var space := field.get_world_3d().direct_space_state
	var rays := 0
	for degree in 360:
		var dir := Vector2.from_angle(deg_to_rad(degree))
		var origin := -dir * 10.0 if field.data.map == "sangun" else Vector2(0, -10)
		var start := _above(field, origin, 1.2)
		for radius: float in [10.0, 10.0 + Player.DODGE_LENGTH + Player.RADIUS]:
			var at := dir * radius
			if origin.distance_to(at) < 1.0:
				continue
			if _blocked(space, start, _above(field, at, 1.0)):
				return "마당에서 공격 경로 가림 %s → %s" % [origin, at]
			rays += 1
	print("[boss] %s 마당 공격 경로 %d개 통과" % [field.data.map, rays])
	return ""


static func _river(field: Node3D) -> String:
	# 양옆 물길과 안쪽 소를 본류로 연결한다. 폭 3 m 안의 수심을 0.5 m 간격으로 잰다.
	var outer := [Vector2(-33, -4), Vector2(-35, -12), Vector2(-33, -21), Vector2(-23, -26),
		Vector2(0, -27), Vector2(21, -27), Vector2(26, -24), Vector2(29.4, -18),
		Vector2(31.5, -12), Vector2(33, -4), Vector2(33, 2)]
	var shallow := INF
	for path: Array in [outer, [Vector2(0, -4), Vector2(0, -27)]]:
		for i in range(1, path.size()):
			var a: Vector2 = path[i - 1]
			var b: Vector2 = path[i]
			var side := a.direction_to(b).orthogonal()
			var steps := ceili(a.distance_to(b) / 0.5)
			for j in steps + 1:
				var p := a.lerp(b, float(j) / steps)
				for k in range(-3, 4):
					var at := p + side * (0.5 * k)
					var w: Dictionary = field.water.at(at.x, at.y)
					if w.get("depth", 0.0) < 2.0:
						return "헤엄칠 물길 수심 2 m 미만 %s" % at
					shallow = minf(shallow, w.depth)

	# 둔덕을 넘는 두 포물선. 양 끝의 실제 수위가 서로 다르다.
	var space := field.get_world_3d().direct_space_state
	for side in [-1, 1]:
		var a: Dictionary = field.water.at(33 * side, -4)
		var b: Dictionary = field.water.at(3 * side, -4)
		if a.get("depth", 0.0) < 2.0 or b.get("depth", 0.0) < 2.0:
			return "도약 또는 입수 지점 수심 부족 %d" % side
		var start := Vector3(33 * side, a.surface, -4)
		var end := Vector3(3 * side, b.surface, -4)
		var prev := start
		for i in range(1, 61):
			var t := i / 60.0
			var next := start.lerp(end, t) + Vector3.UP * (5.0 * 4.0 * t * (1.0 - t))
			if _blocked(space, prev, next):
				return "도약 경로가 둔덕에 걸림 %s" % next
			prev = next
	print("[boss] 꾸구리 물길 최저 수심 %.2f m, 도약 경로 양쪽 통과" % shallow)
	return ""


static func _cliff(field: Node3D, radius: float) -> String:
	# 왼쪽에서 정면을 돌아 오른쪽까지 용이 공터 밖에서 몸을 일으킬 공간과 시야.
	var space := field.get_world_3d().direct_space_state
	var eyes := [_above(field, field.data.entry, 1.65), _above(field, Vector2.ZERO, 1.65)]
	for i in 24:
		eyes.append(_above(field, Vector2.UP.rotated(TAU * i / 24) * 14.0, 1.65))
	var floor_y: float = field.ground.height(0, 0)
	var drop := INF
	for degree in range(-90, 91):
		var dir := Vector2.UP.rotated(deg_to_rad(degree))
		var center := dir * radius
		drop = minf(drop, floor_y - field.ground.height(center.x, center.y))
		if drop < 18.0:
			return "외곽 골짜기 깊이 부족 %s" % center
		for offset: float in [-5.0, 0.0, 5.0]:
			var at := center + dir.orthogonal() * offset
			for height in [2.0, 5.0, 10.0]:
				var target := Vector3(at.x, floor_y + height, at.y)
				for eye: Vector3 in eyes:
					if _blocked(space, eye, target):
						return "외곽 공격 시야 가림 %s → %s" % [eye, target]
	print("[boss] 강철이 반경 %.0f m 최소 낙차 %.2f m, 181방향 시야 통과" % [radius, drop])
	return ""
