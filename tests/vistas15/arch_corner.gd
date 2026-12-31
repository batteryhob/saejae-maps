extends SceneTree
## 실제 플레이어가 a_f3에서 걸어 물가 쪽 어깨 밑 구석으로 들어간다. 출발할 때만 세우고 그 뒤로는 이동 입력만 쓴다.
## 머리는 표시된 BoxMesh 그대로다. 모서리와 중심을 가로지르는 선분을 양방향으로 쏴 홍예의 앞·뒷면을 모두 본다.

const HUB := Vector2(5.9, 0.2)  # 다리 밑 a_f3의 가운데 줄 근처. (s: a_l1 시작에서 수평 거리, v: 오른쪽이 +)
const TARGETS: Array[Vector2] = [
	Vector2(10.5, 0.0), Vector2(10.5, 0.5), Vector2(10.5, -0.5), Vector2(10.5, 1.0), Vector2(10.5, -1.0),
	Vector2(10.5, 1.5), Vector2(10.5, -1.5), Vector2(10.5, 2.5), Vector2(10.5, -2.5),
	Vector2(8.0, 1.6), Vector2(8.0, -1.6), Vector2(8.6, 1.9), Vector2(8.6, -1.9), Vector2(7.6, 0.8), Vector2(7.6, -0.8)]

var a: Vector3
var ahead: Vector3
var right: Vector3
var stone := TriangleMesh.new()
var segments: Array[Vector3] = []
var ticks := 0
var clipped := 0
var missed := 0
var airborne := 0
var player: CharacterBody3D
var head: MeshInstance3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://maps/a.tscn")
	await scene_changed
	await Signal(current_scene, &"playable")
	for _i in 4:
		await physics_frame
	var stage := current_scene
	var link: Dictionary = stage.data.links[0]
	a = link.from
	ahead = (link.to - link.from).slide(Vector3.UP).normalized()
	right = ahead.cross(Vector3.UP)
	player = stage.player
	head = player.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n.get("_head") != null)[0].get("_head")
	var faces := PackedVector3Array()
	var masonry = stage.piece("a_l1").get_node("Skin/Masonry")
	for name in ["Arch", "Deck"]:
		var part: MeshInstance3D = masonry.get_node(name)
		faces.append_array(part.global_transform * part.mesh.get_faces())
	if not stone.create_from_faces(faces):
		quit(2)
		return
	var radius := (head.mesh as BoxMesh).size * 0.5
	for axis in 3:
		for side in [Vector2.ZERO, Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]:
			var p := Vector3.ZERO
			p[(axis + 1) % 3] = side.x
			p[(axis + 2) % 3] = side.y
			for signum in [-1, 1]:
				p[axis] = signum
				segments.append(radius * p)

	var row: Dictionary = stage.data.floors.filter(func(r: Dictionary) -> bool: return r.id == "a_f3")[0]
	var mid: Vector3 = (link.from + link.to) * 0.5
	var way := PackedVector2Array()
	for p: PackedFloat32Array in stage.ground.trace(row.pts, 0.5):
		if Vector2(p[0] - mid.x, p[2] - mid.z).length() < 9.0:
			way.append(Vector2(p[0], p[2]))
	for _turn in 2:
		var start := Vector3(way[0].x, stage.ground.height(way[0].x, way[0].y), way[0].y)
		var face := way[1] - way[0]
		player.place(Transform3D(Basis.looking_at(Vector3(face.x, 0.0, face.y)), start))
		for _i in 8:
			await physics_frame
		# 가운데 줄을 따라 걸어 다리 밑에 이른다
		for p in way:
			if absf(_sv(Vector3(p.x, 0.0, p.y)).y) < 0.4:
				break
			await _go(p, 0.4)
		if not await _go(_xz(HUB), 0.15):
			missed += 1
		for gait in 2:
			for target in TARGETS:
				if gait == 1:
					Input.action_press("run")
				await _go(_xz(target), 0.05)
				Input.action_release("run")
				if not await _go(_xz(HUB), 0.15):
					missed += 1
		way.reverse()
	print("[corner] ticks=", ticks, " head_hits=", clipped, " missed_returns=", missed, " airborne=", airborne)
	quit(1 if clipped or missed or airborne or ticks == 0 else 0)


# 목표까지 민다. 닿거나 0.5초 동안 제자리면 끝낸다.
func _go(to: Vector2, near: float) -> bool:
	var still := 0
	var ok := false
	for _i in 420:
		var here := Vector2(player.global_position.x, player.global_position.z)
		if here.distance_to(to) < near:
			ok = true
			break
		var before := player.global_position
		_steer(here.direction_to(to))
		await physics_frame
		await process_frame
		_note()
		still = still + 1 if player.global_position.distance_to(before) < 0.002 else 0
		if still > 30:
			break
	_steer(Vector2.ZERO)
	return ok


func _note() -> void:
	ticks += 1
	if not player.is_on_floor():
		airborne += 1
	var transform := head.global_transform
	for i in range(0, segments.size(), 2):
		var p := transform * segments[i]
		var q := transform * segments[i + 1]
		if not stone.intersect_segment(p, q).is_empty() or not stone.intersect_segment(q, p).is_empty():
			if clipped == 0:
				print("[corner] first head contact at ", head.global_position, " feet ", player.global_position)
			clipped += 1
			break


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
