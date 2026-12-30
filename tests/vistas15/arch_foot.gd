extends SceneTree
## A 홍예의 물가 석축. 시작점 여섯 곳에서 각각 걷고 달려 몸을 밀착시킨 뒤 되돌아온다.
## --fixed-fps 60. 머리·통로 검사는 arch_corner.gd, 정상 왕복은 bridge_walk.gd에서 별도로 한다.

const OFFSETS := [4.03, 4.12, 3.84, 3.62, 3.98, 4.24]
const START := 7.27
const PUSH := 65
var player: CharacterBody3D
var a: Vector3
var ahead: Vector3
var right: Vector3
var stone := TriangleMesh.new()
var limbs: Dictionary[MeshInstance3D, PackedVector3Array] = {}
var capsule: CapsuleShape3D
var ticks := 0
var hits := 0
var in_body := 0
var wall_hits := 0
var max_intrusion := 0.0
var airborne := 0
var peak := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://maps/a.tscn")
	await scene_changed
	var stage := current_scene
	await Signal(stage, &"playable")
	for i in 200:
		await physics_frame
	var link: Dictionary = stage.data.links.filter(func(row): return row.id == "a_l1")[0]
	a = link.from
	ahead = (link.to - link.from).slide(Vector3.UP).normalized()
	right = ahead.cross(Vector3.UP)
	player = stage.player
	capsule = player.get_node("Shape").shape
	var pose: Node = player.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n.get("_head") != null)[0]
	for part: MeshInstance3D in [pose._hips, pose._uppers[2], pose._uppers[3], pose._lowers[2], pose._lowers[3], pose._tips[2], pose._tips[3]]:
		limbs[part] = _edges(part.mesh)
	var faces := PackedVector3Array()
	var masonry = stage.piece("a_l1").get_node("Skin/Masonry")
	for name in ["Arch", "Deck"]:
		var part: MeshInstance3D = masonry.get_node(name)
		faces.append_array(part.global_transform * part.mesh.get_faces())
	if not stone.create_from_faces(faces) or limbs.size() != 7 or limbs.values().any(func(edges): return edges.is_empty()):
		quit(2)
		return

	var gap := _clearance(faces)
	print("[foot] reference_clearance_m=", gap)
	var missed := 0
	for gait in 2:
		for v: float in OFFSETS:
			var start := _xz(Vector2(START, v))
			var origin := Vector3(start.x, stage.ground.height(start.x, start.y), start.y)
			player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(-25.0)), origin))
			player.camera.pitch = deg_to_rad(-15.0)
			for i in 16:
				await physics_frame
			if gait:
				Input.action_press("run")
			var furthest := START
			var before := hits
			for i in PUSH:
				await _tick(Vector2(ahead.x, ahead.z))
				furthest = maxf(furthest, _sv(player.global_position).x)
			Input.action_release("run")
			var back := false
			for i in 160:
				var p := Vector2(player.global_position.x, player.global_position.z)
				if p.distance_to(start) < 0.2:
					back = true
					break
				await _tick(p.direction_to(start))
			_steer(Vector2.ZERO)
			if not back or furthest < START + 1.5:
				missed += 1
			print("[foot] run=", gait, " v=", v, " reach=", furthest, " hits=", hits - before, " back=", back)
	print("[foot] ticks=", ticks, " missed=", missed, " airborne=", airborne, " front_m=", peak,
		" contact_ticks=", hits, " inside=", in_body, " wall_inside=", wall_hits, " deepest_m=", max_intrusion)
	var complete := missed == 0 and ticks >= 2 * OFFSETS.size() * PUSH
	var clear := is_finite(gap) and gap >= 0.0 and wall_hits == 0 and maxf(peak, max_intrusion) <= 0.001
	quit(0 if complete and clear else 1)


# 기존 문제 위치에 놓은 충돌 캡슐의 축과 석재 삼각면 사이 최단 거리에서 반경을 뺀다.
# 이 지점에서 가장 가까운 면은 바닥 쪽 반구 높이에 있다. 실제 도달은 아래의 입력 재생으로 본다.
func _clearance(faces: PackedVector3Array) -> float:
	var feet := Vector3(-218.2180, 1.5206, -10.9521)
	var low := feet + Vector3.UP * capsule.radius
	var high := feet + Vector3.UP * (capsule.height - capsule.radius)
	var nearest := INF
	for i in range(0, faces.size(), 3):
		var p := faces[i]
		var q := faces[i + 1]
		var r := faces[i + 2]
		if AABB(p, Vector3.ZERO).expand(q).expand(r).grow(1.0).intersects_segment(low, high) == null:
			continue
		if Geometry3D.segment_intersects_triangle(low, high, p, q, r) != null:
			return -capsule.radius
		var plane := Plane(p, q, r)
		for point: Vector3 in [low, high]:
			var face := plane.project(point)
			var bary := Geometry3D.get_triangle_barycentric_coords(face, p, q, r)
			if bary.x >= 0.0 and bary.y >= 0.0 and bary.z >= 0.0 and bary.length_squared() > 0.0:
				nearest = minf(nearest, point.distance_squared_to(face))
		for j in 3:
			var pair := Geometry3D.get_closest_points_between_segments(low, high, faces[i + j], faces[i + (j + 1) % 3])
			nearest = minf(nearest, pair[0].distance_squared_to(pair[1]))
	return sqrt(nearest) - capsule.radius


# 화면에 그리는 실제 발·다리와 골반 메시에서 겹치지 않는 모서리를 뽑는다.
func _edges(mesh: Mesh) -> PackedVector3Array:
	var seen := {}
	var edges := PackedVector3Array()
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		for j in 3:
			var p := faces[i + j]
			var q := faces[i + (j + 1) % 3]
			if p.is_equal_approx(q):
				continue
			var pair := [p, q] if p < q else [q, p]
			if not seen.has(pair):
				seen[pair] = true
				edges.append(p)
				edges.append(q)
	return edges


func _tick(move: Vector2) -> void:
	_steer(move)
	await physics_frame
	await process_frame
	# pose.gd의 _process가 끝나야 이번 물리 틱의 발 모양이 반영된다.
	await create_timer(0.0).timeout
	ticks += 1
	airborne += int(not player.is_on_floor())
	# 진행 방향 광선으로 본 충돌 캡슐 침범량. 모서리가 실제로 돌을 뚫은 틱과 구분한다.
	for h in range(10, 92, 2):
		var y := 0.01 * h
		var point := player.global_position + Vector3.UP * y
		var contact := stone.intersect_segment(point, point + ahead * 0.52)
		if contact.is_empty():
			continue
		var d := point.distance_to(contact.position)
		peak = maxf(peak, capsule.radius - Vector2(d, maxf(0.0, capsule.radius - y)).length())
	# 발동작은 몸의 충돌 범위 밖까지 뻗는다. 발이 경사면과 만나는 것과 몸 안쪽까지 뚫린 경우를 별도로 센다.
	var contact_tick := false
	var body_tick := false
	var wall_tick := false
	var low := player.global_position + Vector3.UP * capsule.radius
	var high := player.global_position + Vector3.UP * (capsule.height - capsule.radius)
	for part in limbs:
		var edges: PackedVector3Array = part.global_transform * limbs[part]
		for i in range(0, edges.size(), 2):
			var p := edges[i]
			var q := edges[i + 1]
			for hit in [stone.intersect_segment(p, q), stone.intersect_segment(q, p)]:
				if hit.is_empty():
					continue
				contact_tick = true
				var point: Vector3 = hit.position
				var axis := Geometry3D.get_closest_point_to_segment(point, low, high)
				var depth := capsule.radius - point.distance_to(axis)
				if depth > 0.0:
					body_tick = true
					max_intrusion = maxf(max_intrusion, depth)
					if absf(hit.normal.y) < cos(player.floor_max_angle):
						wall_tick = true
	hits += int(contact_tick)
	in_body += int(body_tick)
	wall_hits += int(wall_tick)


func _steer(push: Vector2) -> void:
	var yaw: float = player.camera.yaw
	var front := push.dot(Vector2(-sin(yaw), -cos(yaw)))
	var side := push.dot(Vector2(cos(yaw), -sin(yaw)))
	for row: Array in [["move_forward", front], ["move_back", -front], ["move_right", side], ["move_left", -side]]:
		if row[1] > 0.0:
			Input.action_press(row[0], minf(row[1], 1.0))
		else:
			Input.action_release(row[0])


func _sv(p: Vector3) -> Vector2:
	return Vector2((p - a).dot(ahead), (p - a).dot(right))


func _xz(sv: Vector2) -> Vector2:
	var p := a + ahead * sv.x + right * sv.y
	return Vector2(p.x, p.z)
