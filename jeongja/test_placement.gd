extends SceneTree
## HOME="$(mktemp -d)" godot --headless --path . --fixed-fps 60 --script res://jeongja/test_placement.gd [-- a d j]
## sites.json에 승인된 맵에만 정자가 한 채씩 서서 걸어 오르내릴 수 있다. 나머지 맵에는 충돌, 그림, 검수 장면이 모두 없다.
## 검수용 카메라와 화면 숨김은 검수 장면에만 있다.

const MapRoot = preload("res://src/map_root.gd")
const Overlook = preload("res://jeongja/overlook.gd")
const Pavilion = preload("res://jeongja/pavilion.gd")
const Body = preload("res://jeongja/body.gd")
const LANE := 1.5  # 산길 가운데에서 양옆으로 늘 비어 있어야 하는 폭(m)

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, issue: String) -> void:
	if not ok:
		failures += 1
		push_error("[jeongja] " + issue)


func _run() -> void:
	var sites := Overlook.sites()
	var maps := PackedStringArray()
	for stage: Array in root.get_node(^"Journey").STAGES.values():
		maps.append_array(stage)
	for key: String in sites:
		_check(key in maps, "sites.json에 게임에 없는 맵 " + key)
	var cases := OS.get_cmdline_user_args()
	if cases.is_empty():
		cases = maps
	var kept := false  # 소원돌은 처음 만난 정자에서 한 번만 본다
	for key: String in cases:
		var approved := sites.has(key)
		_check(("%s/annex" % key in MapRoot.NEEDED.pieces) == approved, key + " 정자 필수 목록과 설치표 불일치")
		for path: String in ["res://pieces/%s/annex.tscn", "res://art/%s/annex.tscn", Overlook.SCENE]:
			_check(ResourceLoader.exists(path % key) == approved, path % key + (" 없음" if approved else " 승인 없이 남음"))
		var level := await _open("res://maps/%s.tscn" % key)
		if not level:
			return
		var house := _in_game(level, key, approved)
		var installed := house != null
		if installed:
			_lanes(level, house, key)
			await _climb(level, house, key)
			if not kept:
				kept = true
				await _keep_stone(level, house)
			if ResourceLoader.exists(Overlook.SCENE % key):
				level = await _open(Overlook.SCENE % key)
				if not level:
					return
				_check(_houses(level).size() == 1 and level.has_node("Review") and not level.player.visible,
						key + " 검수 장면의 정자 수, 카메라 또는 플레이어 표시 오류")
		print("[jeongja] ", key, " installed=", installed, " failures=", failures)
	quit(0 if failures == 0 else 1)


func _open(path: String) -> Node:
	if change_scene_to_file(path) != OK:
		push_error("[jeongja] 장면을 열 수 없음 " + path)
		quit(2)
		return null
	await scene_changed
	await Signal(current_scene, &"playable")
	for _i in 8:
		await physics_frame
	return current_scene


func _houses(level: Node) -> Array[Node]:
	return level.get_children().filter(func(node: Node) -> bool: return node.get_script() == Pavilion)


# 게임에는 정자와 그 충돌만 들어온다. 맵의 물건, 화면 표시, 카메라는 그대로여야 한다. 선 정자를 돌려준다.
func _in_game(level: Node, key: String, approved: bool) -> Node3D:
	var body: Node3D = level.piece("annex")
	var houses := _houses(level)
	_check((body is Body and body.key == key) == approved and houses.size() == int(approved), "%s 정자 %d채, 충돌 %s" % [key, houses.size(), body])
	_check(level.player.visible and level.get_node("Hud").visible and not level.has_node("Review")
			and root.get_camera_3d() == level.player.camera, key + " 일반 맵에 검수 설정이 섞임")
	for house in houses:
		_check(house.body == body and house.model.has_meta("fitted") and house._on_ledge(), key + " 주춧돌이나 계단이 지형에 닿지 않음")
	return null if houses.is_empty() else houses[0]


# 산길 가운데 3 m에는 정자의 몸이 들지 않는다.
func _lanes(level: Node, house: Node, key: String) -> void:
	var walker := CapsuleShape3D.new()
	walker.radius = 0.35
	walker.height = 1.7
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = walker
	query.collision_mask = 1
	for row: Dictionary in level.data.floors:
		for i in range(1, row.get("pts", []).size()):
			var a := Vector2(row.pts[i - 1][0], row.pts[i - 1][2])
			var b := Vector2(row.pts[i][0], row.pts[i][2])
			for step in ceili(a.distance_to(b) * 2.0) + 1:
				var p := a.move_toward(b, step * 0.5)
				if p.distance_to(Vector2(house.global_position.x, house.global_position.z)) > 9.0:
					continue
				for side: float in [-LANE, 0.0, LANE]:
					var q := p + a.direction_to(b).orthogonal() * side
					var top: float = house._cap(q.x, q.y)  # 정자와 다른 층을 지나는 길이면 INF
					if not is_finite(top):
						continue
					query.transform.origin = Vector3(q.x, top + 1.0, q.y)
					for hit in level.get_world_3d().direct_space_state.intersect_shape(query):
						if hit.collider is Body:
							_check(false, "%s 정자가 산길 %s을(를) 막음 %s" % [key, row.id, q])
							return


# 계단 앞에서 마루로 걸어 올라 뒤 난간과 양옆 난간에 막히고, 다시 걸어 내려온다.
func _climb(level: Node, house: Node3D, key: String) -> void:
	var player: CharacterBody3D = level.player
	var size := house.global_basis.get_scale().y
	var front := house.global_basis.z.normalized()
	var right := house.global_basis.x.normalized()
	var deck := house.global_position.y + Body.FLOOR * size
	var yard := house.global_position + front * 5.4
	yard.y = house._cap(yard.x, yard.z)
	var steady := await _walk(player, yard, -front, 5.4)
	_check(steady and absf(player.global_position.y - deck) < 0.06, "%s 마루까지 걸어 오르지 못함 %s" % [key, player.global_position])
	for way: Vector3 in [-front, right, -right]:
		await _walk(player, Vector3(house.global_position.x, deck, house.global_position.z), way, 4.0)
		var reach := (player.global_position - house.global_position).dot(way) / size
		_check(reach < (1.75 if way == -front else 2.05) and absf(player.global_position.y - deck) < 0.06, "%s 난간을 빠져나감 %s" % [key, player.global_position])
	steady = await _walk(player, Vector3(house.global_position.x, deck, house.global_position.z), front, 5.4)
	var ground: float = house._cap(player.global_position.x, player.global_position.z)
	_check(steady and absf(player.global_position.y - ground) < 0.3, "%s 계단으로 내려오지 못함 %s" % [key, player.global_position])


# 바라보는 쪽으로 걷는다. 끝까지 발이 땅에 붙어 있었는지 돌려준다.
func _walk(player: CharacterBody3D, from: Vector3, way: Vector3, far: float) -> bool:
	player.place(Transform3D(Basis.looking_at(way), from))
	for _i in 8:
		await physics_frame
	var steady := true
	Input.action_press("move_forward")
	for _i in ceili(far * 20.0) + 30:
		await physics_frame
		steady = steady and player.is_on_floor()
		if (player.global_position - from).dot(way) >= far:
			break
	Input.action_release("move_forward")
	return steady


# 마루에 내려놓은 소원돌은 맵을 다시 열어도 마루에 있다.
func _keep_stone(level: Node, house: Node3D) -> void:
	var journey := root.get_node(^"Journey")
	var id: String = level.data.props.filter(func(row: Dictionary) -> bool: return row.kind == "stone")[0].id
	level.piece(id).interact()
	level.player.place(Transform3D(house.global_basis.orthonormalized(), house.to_global(Vector3(0, Body.FLOOR, 0))))
	for _i in 4:
		await physics_frame
	level.drop_carried()
	await physics_frame
	var spot: Vector3 = level.piece(id).global_position
	level = await _open(level.scene_file_path)
	if level:
		var inside: Vector3 = _houses(level)[0].to_local(level.piece(id).global_position)
		_check(level.piece(id).global_position.is_equal_approx(spot) and absf(inside.y - Body.FLOOR) < 0.06, "마루에 둔 소원돌이 옮겨짐 %s" % inside)
		# 저장 후 발밑 구조물이 낮아진 경우에도 같은 수평 위치의 바닥으로 돌아온다.
		journey.lift(id)
		journey.set_down(level.data.map, spot + Vector3.UP * Body.FLOOR)
		await physics_frame  # 지도의 지연 갱신이 끝난 뒤 현재 맵을 닫는다.
		level = await _open(level.scene_file_path)
		if level:
			_check(level.piece(id).global_position.is_equal_approx(spot), "소원돌이 저장 당시 높이에 떠 있음")
	journey.send_home(id)
	await physics_frame  # 지도가 이 소식을 다음 틱에 읽는다
