extends SceneTree
## HOME="$(mktemp -d)" godot --headless --path . --fixed-fps 60 --script res://seonghwang/test_journey.gd [-- 1 2 3 4 5]
## 각 스테이지에서 두 번은 돌을 든 채 다음 맵으로 간다. 기도·저장·불러오기는 실행하지 않는다.

const STAGES := {"1": "abc", "2": "def", "3": "ghi", "4": "jkl", "5": "mno"}
const SHRINES := ^"Pieces/ground/Skin/Shrines"
var journey: Node
var failures := 0
var count := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, issue: String) -> void:
	if not ok:
		failures += 1
		push_error("[seonghwang] " + issue)


func _run() -> void:
	journey = root.get_node(^"Journey")
	var stages := OS.get_cmdline_user_args()
	if stages.is_empty():
		stages = PackedStringArray(STAGES.keys())
	for number in stages:
		if not STAGES.has(number) or stages.count(number) != 1:
			push_error("스테이지 번호는 1~5 중에서 중복 없이 고릅니다.")
			quit(2)
			return
		var letters: String = STAGES[number]
		count = 0
		var carried := ""
		for i in letters.length():
			var key := letters[i]
			if i == 0:
				if change_scene_to_file("res://maps/%s.tscn" % key) != OK:
					push_error("맵 열기 실패 " + key)
					quit(2)
					return
			else:
				journey.travel(key, (letters[i - 1] + key).to_upper())
				if not journey.traveling:
					push_error("맵 이동 실패 " + key)
					quit(2)
					return
			await scene_changed
			await Signal(current_scene, &"playable")
			await _settle()
			var last := i == letters.length() - 1
			carried = await _visit(key, carried, last)
			_check(last == carried.is_empty(), key + " 다음 맵으로 가져갈 돌 확인")
		_check(count == 4 and journey.stacked() == 4 and journey.carried() == "", number + " 스테이지 4개 완성 실패")
	print("[seonghwang] stages=", stages, " failures=", failures)
	quit(0 if failures == 0 else 1)


func _settle() -> void:
	for _i in 4:
		await physics_frame


# physics_frame 안에서 누르면 같은 입력이 이번 틱의 down과 다음 틱의
# just_pressed로 두 번 잡힌다. 일반 입력처럼 두 물리 틱 사이에 보낸다.
func _use() -> void:
	await process_frame
	Input.action_press("interact")
	await process_frame
	Input.action_release("interact")
	await _settle()


func _visit(key: String, carried: String, last: bool) -> String:
	var level := current_scene
	var shrines := level.get_node_or_null(SHRINES)
	var plinth: Node3D = level.piece(key + "_plinth")
	var homes: Array[String] = []
	for row: Dictionary in level.data.props:
		if row.kind == "stone":
			homes.append(row.id)
	_check(level.data.map == key and journey.carried() == carried, key + " 진입 상태 불일치")
	_check(shrines != null and shrines.get_child_count() == homes.size(), key + " 원위치 사당 수 불일치")
	if not shrines or not plinth:
		_check(plinth != null, key + " 기단 누락")
		return ""
	_art(level, key)
	await _season(level, key)
	await _cave(level, key)
	_stack_count(plinth)
	if not carried.is_empty():
		var guest: Node3D = level.piece(carried)
		_check(not shrines.has_node(carried), carried + " 다른 맵에 사당 복제")
		if guest:
			_held(guest)
			await _stack(guest, plinth)
		else:
			_check(false, carried + " 맵 이동 후 돌 누락")
	for id in homes:
		var shrine := shrines.get_node_or_null(id) as Node3D
		var stone: Node3D = level.piece(id)
		if not shrine or not stone or not stone.has_node("Skin"):
			_check(false, id + " 사당 또는 돌 누락")
			continue
		var fixed := shrine.global_transform
		_check(_drawn(shrine) and _custom(stone), id + " 사당 또는 돌 외형 누락")
		_roof(shrine)
		_candles(shrine, 2, 1, ^"Timber")
		await _home(level, stone, shrine)
		if last or id != homes.back():
			await _stack(stone, plinth)
		_check(shrine.global_transform.is_equal_approx(fixed) and _drawn(shrine), id + " 빈 사당 이동 또는 소실")
	print("[seonghwang] ", key, " homes=", homes, " incoming=", carried, " stacked=", count, " outgoing=", journey.carried())
	return journey.carried()


# 사당의 기와와 서까래는 별도 부재다. 앞뒤 서까래 단면의 중심과 가장자리가
# 기와에 가려지지 않는지, 계절 채색 후에도 안료가 유지되는지 확인한다.
func _roof(house: Node3D) -> void:
	var pigments := {"Giwa": 2, "Maksae": 2, "Pantiles": 2, "Fascia": 2, "Rafters": 0, "RafterEnds": 1}
	var clay := PackedVector3Array()
	var ends := TriangleMesh.new()
	for part_name: String in pigments:
		var part := house.get_node_or_null(part_name) as MeshInstance3D
		if not part or not part.mesh or not part.is_visible_in_tree():
			_check(false, "%s 처마 부재 누락 %s" % [house.name, part_name])
			return
		var paint := part.get_surface_override_material(0) as ShaderMaterial
		_check(paint and paint.get_shader_parameter("pigment") == pigments[part_name],
				"%s 처마 안료 오류 %s" % [house.name, part_name])
		if pigments[part_name] == 2:
			clay.append_array(part.transform * part.mesh.get_faces())
		elif part_name == "RafterEnds":
			ends.create_from_faces(part.transform * part.mesh.get_faces())
	var tiles := TriangleMesh.new()
	tiles.create_from_faces(clay)
	for side in [-1.0, 1.0]:
		for i in 10:
			var x := (i - 4.5) * 0.133
			var y := 1.562 + 0.040 * pow(x / 0.705, 4)
			for offset in [Vector2.ZERO, Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				var eye := Vector3(x + offset.x * .022, y + offset.y * .022, side * .65)
				var hit := ends.intersect_ray(eye, Vector3.FORWARD * side)
				_check(not hit.is_empty() and tiles.intersect_segment(eye, hit.position).is_empty(),
						"%s 서까래 단면 잘림 (방향 %d, 순번 %d)" % [house.name, side, i + 1])


func _drawn(node: Node3D) -> bool:
	if not node or not node.is_visible_in_tree():
		return false
	if node is MeshInstance3D and node.mesh:
		return true
	for part: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if part.mesh and part.name != &"Meok" and part.is_visible_in_tree():
			return true
	return false


func _custom(piece: Node3D) -> bool:
	var skin := piece.get_node_or_null(^"Skin") as Node3D if piece else null
	if not _drawn(skin):
		return false
	var path := "res://art/%s/%s.tscn" % [str(piece.name).left(1), piece.name]
	return skin.scene_file_path == path and skin.find_children("*", "CollisionObject3D", true, false).is_empty()


func _art(level: Node, key: String) -> void:
	for suffix in ["_cave", "_plinth"]:
		_check(_custom(level.piece(key + suffix)), key + suffix + " 전용 외형 누락 또는 판정 추가")
	var plinth: Node3D = level.piece(key + "_plinth")
	_cairn(plinth)
	_check(not plinth.has_node(^"Skin/Gravel"), key + " 서낭돌 발치에 잔돌이 남음")
	if key in ["f", "i", "l"]:
		_avenue(level, key)


# 모든 골에 맨돌과 소원돌 네 칸이 따로 있어야 한다. 첫 돌은 윗돌에 살짝 물려 놓는다.
func _cairn(plinth: Node3D) -> void:
	var base := plinth.get_node_or_null(^"Skin/Seonang") as MeshInstance3D
	var first := plinth.get_node_or_null(^"Skin/Stones/Wish1") as MeshInstance3D
	if not base or not first:
		_check(false, plinth.id + " 서낭돌 또는 첫 돌 누락")
		return
	var paint := base.get_active_material(0) as ShaderMaterial
	_check(base.has_node(^"Meok") and paint and paint.get_shader_parameter("pigment") == 3
			and paint.get_shader_parameter("cairn") == true, plinth.id + " 서낭돌 먹선 또는 화강암 누락")
	var seat := TriangleMesh.new()
	seat.create_from_faces(base.mesh.get_faces())
	var hit := seat.intersect_ray(Vector3.UP, Vector3.DOWN)
	if hit.is_empty():
		_check(false, plinth.id + " 윗돌 중앙 누락")
		return
	var bottom := first.position.y + first.get_aabb().position.y * first.scale.y
	var depth: float = hit.position.y - bottom
	_check(depth > 0.0 and depth < 0.02, "%s 첫 돌 접점 %.3f m" % [plinth.id, depth])


# 밝은 계절과 야간 모두 안쪽 채색, 초, 출구 앞 바닥빛을 한 벌로 확인한다.
func _candles(host: Node3D, total: int, site: int, part: NodePath) -> void:
	var fixture := host.get_node_or_null(^"Candles") as Node3D
	var inside := host.get_node_or_null(part) as MeshInstance3D
	var tag := str(host.get_path())
	if not fixture or not inside or not fixture.has_node(^"Wax"):
		_check(false, tag + " 촛대 또는 내부 부재 누락")
		return
	var coat := inside.get_surface_override_material(0) as ShaderMaterial
	var wick: Variant = coat.get_shader_parameter("candle") if coat else null
	_check(wick is Vector4 and wick.w == site, tag + " 내부 촛불 채색 누락")
	var fires := fixture.find_children("Flame*", "MeshInstance3D", false, false)
	_check(fires.size() == total, tag + " 촛불 수 불일치")
	for fire: MeshInstance3D in fires:
		var glow := fire.get_active_material(0) as ShaderMaterial
		_check(fire.is_visible_in_tree() and glow and glow.shader == preload("res://grotto/flame.gdshader"),
				tag + " 공통 불꽃 누락")
	var pool := fixture.get_node_or_null(^"Spill") as MeshInstance3D
	var wash := pool.get_active_material(0) as ShaderMaterial if pool else null
	_check(pool and pool.is_visible_in_tree() and wash and wash.shader == preload("res://grotto/spill.gdshader")
			and wash.get_shader_parameter("site") == site and wash.get_shader_parameter("strength") > 0.0,
			tag + " 출구 앞 바닥빛 누락")


# 길이 꺾이는 I는 좌우 두 줄이 모두 관문 로컬 X의 양수 쪽으로 돌아간다.
# 부호 대신 각 석등의 실측 위치를 해당 줄의 배치표 및 그 자리 지면과 비교한다.
func _avenue(level: Node, key: String) -> void:
	var rows: Array = preload("res://seokdeung/avenue.gd").ROWS[key]
	var lane := level.get_node_or_null(^"Props/BOSS/Skin/Seokdeung") as Node3D
	if not lane:
		_check(false, key + " 관문 석등 누락")
		return
	const COUNT_EXPECTED := 6
	_check(lane.get_child_count() == COUNT_EXPECTED and rows.size() * 2 == COUNT_EXPECTED,
			key + " 석등 수 불일치")
	_check(lane.find_children("*", "Light3D", true, false).is_empty()
			and lane.find_children("*", "CollisionObject3D", true, false).is_empty(),
			key + " 석등에 별도 광원 또는 판정 추가")
	for i in rows.size():
		for side in 2:
			var id := ("Left" if side == 0 else "Right") + str(i + 1)
			var lamp := lane.get_node_or_null(id) as Node3D
			var stone := lamp.get_node_or_null(^"Stone") as MeshInstance3D if lamp else null
			if not stone or not _drawn(stone):
				_check(false, key + " 석등 누락 " + id)
				continue
			_candles(lamp, 1, 2, ^"Stone")
			var pos := lamp.global_position
			var coat := stone.get_surface_override_material(0) as ShaderMaterial
			_check(Vector2(lamp.position.x, lamp.position.z).is_equal_approx(rows[i][side])
					and lamp.global_basis.y.is_equal_approx(Vector3.UP)
					and absf(pos.y - level.ground.height(pos.x, pos.z)) < 0.005,
					key + " 석등 위치·접지 오류 " + id)
			_check(_drawn(stone.get_node_or_null(^"Meok"))
					and coat and coat.get_shader_parameter("pigment") == 3,
					key + " 석등 안료·먹선 오류 " + id)
	print("[seokdeung] ", key, " lamps=", lane.get_child_count())


# 해질녘(J~L)과 한겨울(M~O)에는 지은 것도 둘레의 산수와 같은 붓으로 돌아야 한다. 놓치면 노을과 눈보라 속에서 한낮의 색으로 뜬다.
func _season(level: Node, key: String) -> void:
	if key < "j":
		return
	var brush := "/dusk/turned/" if key < "m" else "/frost/turned/"
	for _i in 600:
		if level.piece(key + "_cave").has_node(^"Skin/Fringe"):  # settle()이 끝난 뒤에 풀을 세운다
			break
		await process_frame
	var buildings := [level.piece(key + "_cave"), level.piece(key + "_plinth"), level.get_node(SHRINES)]
	if key == "l":
		buildings.append(level.get_node(^"Props/BOSS/Skin"))
	for root: Node in buildings:
		var turned := 0
		for part: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
			if part.name == &"Meok" or key >= "m" and part.has_meta(&"indoors"):
				continue
			var coats: Array[Material] = [part.material_override]
			if part is MeshInstance3D:
				for i: int in part.get_surface_override_material_count():
					coats.append(part.get_surface_override_material(i))
			for coat in coats:
				if coat is ShaderMaterial and "ss_direct" in coat.shader.code:
					turned += 1
					_check(brush in coat.shader.resource_path, "%s %s/%s 철이 다른 붓 %s" % [key, root.name, part.name, coat.shader.resource_path])
		_check(turned > 0, "%s %s 채색 누락" % [key, root.name])
	if key < "m":
		return
	# 솟은 눈이 굴의 돌바닥을 덮지 않는다. 눈의 높이는 2 m 칸마다 적힌 값을 이어 읽으므로 둘레 네 칸이 모두 0이어야 한다
	var drift: Image = level.get_node(^"Pieces/ground/Skin/SeasonStudy").land.get_shader_parameter("drift").get_image()
	var den: Node3D = level.piece(key + "_cave").get_node(^"Skin")
	var deep := 0.0
	for x: float in [-2.0, 0.0, 2.0]:
		for z: float in [-2.4, 0.0, 1.5]:
			var at := den.to_global(Vector3(x, 0.0, z))
			var cell: Vector2 = ((Vector2(at.x, at.z) - level.data.bounds.position) / 2.0 - Vector2.ONE * 0.5).floor()
			for step: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
				deep = maxf(deep, drift.get_pixelv(cell + step).r)
	_check(deep == 0.0, "%s 굴 안에 솟은 눈 %.2f" % [key, deep])


# 사당의 +Z에서 접근한다. 잘못된 물건에 상호작용해 기도가 실행되지 않도록 초점을 먼저 확인한다.
func _home(level: Node, stone: Node3D, shrine: Node3D) -> void:
	var home := stone.global_position
	var skin := stone.get_node(^"Skin") as Node3D
	var player: CharacterBody3D = level.player
	var entry := player.global_transform
	var facing := shrine.global_basis.z.slide(Vector3.UP).normalized()
	var approach := home + facing * 1.2
	approach.y = level.ground.height(approach.x, approach.z)
	_check(skin.get_node(^"Wish").material_overlay != null, stone.id + " 선반 위 촛불 반사광 누락")
	_check(stone.state() == "rest" and skin.position.y > 0.6 and _drawn(skin)
			and (shrine.global_position - home).slide(Vector3.UP).length() < 1.0, stone.id + " 선반 위 소원돌 누락")
	player.place(Transform3D(Basis.looking_at(-facing), approach))
	await _settle()
	if player.snapshot().focus == stone.id:
		await _use()
	else:
		_check(false, stone.id + " 입구에서 돌 들기 불가")
		stone.interact()  # 실패를 기록한 뒤에도 반환과 다음 맵 기단은 따로 검사한다.
	player.place(entry)
	await _settle()
	_held(stone)
	_candles(shrine, 2, 1, ^"Maru")
	_check(stone.find_child("Candles", true, false) == null, stone.id + " 돌을 따라간 촛불")
	_check(_drawn(shrine) and home.distance_to(skin.global_position) > 2.0, stone.id + " 선반이 비지 않음")
	level.drop_carried()
	await _settle()
	_check(skin.get_node(^"Wish").material_overlay == null, stone.id + " 내려놓은 돌에 남은 반사광")
	var record: Dictionary = journey.stone(stone.id)
	_check(record.get("at") == "ground" and record.get("map") == level.data.map
			and stone.global_position.is_equal_approx(record.pos) and stone.state() == "rest"
			and skin.position.y < 0.25 and _drawn(skin), stone.id + " 바닥에 내려놓기 실패")
	# 바닥과 선반 모두 rest다. 상태 이름만 볼 경우 실제 위치와 그림이 갱신되지 않는 회귀를 잡는다.
	journey.send_home(stone.id)
	await _settle()
	_check(skin.get_node(^"Wish").material_overlay != null, stone.id + " 반사광 복귀 누락")
	_check(journey.stone(stone.id).is_empty() and stone.global_position.is_equal_approx(home)
			and skin.position.y > 0.6 and _drawn(skin), stone.id + " 선반 복귀 실패")
	stone.interact()
	await _settle()
	_held(stone)


func _held(stone: Node3D) -> void:
	var skin := stone.get_node_or_null(^"Skin") as Node3D
	_check(skin.get_node(^"Wish").material_overlay == null, stone.id + " 들고 있는 돌에 남은 반사광")
	var hand: Transform3D = current_scene.player.carry_point()
	_check(journey.carried() == stone.id and stone.state() == "carried" and stone.collision_layer == 0
			and stone.global_position.distance_to(hand.origin) < 0.05 and _custom(stone)
			and skin.position.y < 0.25, stone.id + " 손에 든 돌 표시 또는 판정 오류")


func _stack(stone: Node3D, plinth: Node3D) -> void:
	_check(not plinth.prompt().is_empty(), stone.id + " 돌 쌓기 안내 누락")
	var player: CharacterBody3D = current_scene.player
	var entry := player.global_transform
	var mouth := current_scene.piece(current_scene.data.map + "_cave").get_node(^"Skin") as Node3D
	var outward := -mouth.global_basis.z
	var foot := plinth.global_position + outward * 1.2
	foot.y = current_scene.ground.height(foot.x, foot.z)
	player.place(Transform3D(Basis.looking_at(-outward), foot))
	await _settle()
	if player.snapshot().focus == plinth.id:
		await _use()
	else:
		_check(false, plinth.id + " 서낭돌에서 돌 쌓기 불가")
		plinth.interact()
	player.place(entry)
	count += 1
	await _settle()
	_check(stone.state() == "stacked" and not stone.is_visible_in_tree() and stone.collision_layer == 0
			and journey.carried() == "", stone.id + " 쌓은 돌이 손이나 원위치에 남음")
	_stack_count(plinth)


func _stack_count(plinth: Node3D) -> void:
	var stones := plinth.get_node_or_null(^"Skin/Stones")
	_check(journey.stacked() == count and plinth.state() == str(count), plinth.id + " 누적 수 불일치")
	if not stones or stones.get_child_count() != 4:
		_check(false, plinth.id + " 기단 4칸 누락")
		return
	for i in 4:
		var layer := stones.get_child(i) as Node3D
		_check(layer and layer.visible == (i < count) and _drawn(layer) == (i < count),
				"%s 기단 %d개일 때 %d층 표시 오류" % [plinth.id, count, i + 1])


# 기도 자리는 별도 물체를 그리지 않는다. 저장 입력 없이 접근할 때의 안내만 확인한다.
func _prayer(level: Node, prayer: Node3D, outward: Vector3) -> void:
	var skin := prayer.get_node_or_null(^"Skin") as Node3D
	_check(skin and not _drawn(prayer) and skin.find_children("*", "CollisionObject3D", true, false).is_empty(),
			prayer.id + " 기도 자리에 별도 외형 또는 판정 존재")
	var player: CharacterBody3D = level.player
	var entry := player.global_transform
	var approach := prayer.global_position + outward * 1.2
	approach.y = level.ground.height(approach.x, approach.z)
	player.place(Transform3D(Basis.looking_at(-outward), approach))
	await _settle()
	_check(player.snapshot().focus == prayer.id and prayer.prompt() == "기도하기",
			prayer.id + " 입구 쪽에서 기도 안내 누락")
	player.place(entry)
	await _settle()


# 앞마당에서 굴 안으로 이어지는 복도와 실제 산비탈 접점을 검사한다.
func _cave(level: Node, key: String) -> void:
	var piece: Node3D = level.piece(key + "_cave")
	var cave := piece.get_node(^"Skin") as Node3D
	_candles(cave, 3, 3, ^"Granite/Rock")
	_check(cave.get_node(^"Candles/Shelf").material_overlay != null, key + " 받침돌 반사광 누락")
	var granite := cave.get_node_or_null(^"Granite") as Node3D
	_check(granite and granite.scene_file_path == "res://grotto/cave.glb"
			and granite.transform == Transform3D.IDENTITY, key + " 공통 기도굴 원형 불일치")
	var bank := cave.get_node_or_null(^"Mountainside") as MeshInstance3D
	var floor_node := cave.get_node_or_null(^"StoneFloor") as MeshInstance3D
	var body := piece.get_node_or_null(^"Bank") as StaticBody3D
	if not bank or not floor_node or not body:
		_check(false, key + " 암반 외형·충돌 또는 돌바닥 누락")
		return
	var shape := (body.get_child(0) as CollisionShape3D).shape as ConcavePolygonShape3D
	_check(shape and shape.get_faces() == bank.global_transform * bank.mesh.get_faces(),
			key + " 암반과 충돌 불일치")
	var bed := TriangleMesh.new()
	bed.create_from_faces(floor_node.mesh.get_faces())
	var floor_min := INF
	var clearance := true
	var prayer: Node3D = level.piece(key + "_prayer")
	if not prayer:
		_check(false, key + " 기도 자리 누락")
		return
	var seat := cave.to_local(prayer.global_position)
	_check(absf(seat.x) < 0.5 and seat.z < 0.0, "%s 기도 자리가 굴 입구 앞에 있지 않음 %s" % [key, seat])
	await _prayer(level, prayer, -cave.global_basis.z)
	# 기존 기도 자리 1.02 × 1.24 m 전체에서 가장자리까지 바닥이 지면을 덮어야 한다.
	for iz in 13:
		for ix in 11:
			var p := prayer.to_global(Vector3((ix - 5) * .102, 0, (iz - 6) * (1.24 / 12.0)))
			var hit := bed.intersect_ray(floor_node.to_local(p) + Vector3.UP, Vector3.DOWN)
			if hit.is_empty():
				_check(false, key + " 기도 자리 돌바닥 누락")
				return
			floor_min = minf(floor_min, floor_node.to_global(hit.position).y - level.ground.height(p.x, p.z))
	var rear := .85
	var front := -maxf(2.35, -cave.to_local(prayer.global_position).z + .66)
	var steps := ceili((rear - front) / .2)
	for iz in steps + 1:
		for ix in 11:
			var local := Vector3((ix - 5) * 0.18, 0, lerpf(front, rear, float(iz) / steps))
			var p := cave.to_global(local)
			var y: float = level.ground.height(p.x, p.z)
			var feet := Vector3(p.x, y + 0.10, p.z)
			if not level._ray(feet, feet + Vector3.UP * 1.87).is_empty():
				clearance = false
			var contact := bed.intersect_ray(local + Vector3.UP * 2.0, Vector3.DOWN)
			if contact.is_empty():
				_check(false, key + " 굴 바닥의 틈")
				return
			floor_min = minf(floor_min, floor_node.to_global(contact.position).y - y)
	_check(clearance and floor_min > 0.0, key + " 내부 통로 막힘 또는 풀바닥 노출")
	# A의 돌바닥을 뚫던 억새. 늘어난 앞마당, 위쪽 비탈, 근·중경 공통 수를 함께 확인한다.
	var interior := cave.global_transform.translated_local(Vector3(-.72, 0, -.81))
	var outside := cave.global_transform.translated_local(Vector3(0, 3.8, 0))
	var plants := {"silver_0_1": [interior, outside, prayer.global_transform], "fern_1_0": [interior]}
	var starts := {"silver_0_1": 2, "fern_1_0": 1}
	var removed := {}
	cave.clear_floor_plants(plants, starts, removed)
	_check(plants == {"silver_0_1": [outside]} and starts == {"silver_0_1": 1}
			and removed == {"silver": 2, "fern": 1}, key + " 돌바닥 식생 필터 오류")
	# 바깥쪽 너덜의 윗부분이 굴 안으로 파고들면 측벽을 뚫고 밝은 면이 보인다.
	for surface in range(1, bank.mesh.get_surface_count()):
		var rocks: PackedVector3Array = bank.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for v in rocks:
			if absf(v.x) < 1.79:
				_check(false, key + " 너덜이 기도굴 측벽 안으로 침범")
				break
	var bank_rows: PackedVector3Array = bank.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var joined := false
	for v in bank_rows:
		if v.z < 3.0 or v.y < 2.0:
			continue
		var point := bank.to_global(v)
		if level.ground.height(point.x, point.z) > point.y + 0.16:
			joined = true
			break
	_check(joined, key + " 뒷산과 분리된 굴")
	print("[grotto] ", key, " joined=", joined, " clear=", clearance, " floor_min_mm=", floor_min * 1000.0)
