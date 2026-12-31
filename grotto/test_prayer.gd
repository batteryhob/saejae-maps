extends SceneTree
## HOME="$(mktemp -d)" godot --headless --path . --fixed-fps 60 --script res://grotto/test_prayer.gd [-- abc]
## 사당에서 돌을 들고 굴까지 걸어가 기도한 뒤, 저장을 이어 한 자리에서 다시 걸어 나와 서낭돌에 쌓고 한 번 더 이어 한다.
## 저장 파일을 실제로 쓴다. 저장이 이미 있는 HOME에서는 시작하지 않는다.

const STAGES := {"abc": 1, "def": 2, "ghi": 3, "jkl": 4, "mno": 5}
const OUT := 7.0  # 굴 원점에서 걷기 시작하는 마당까지(m). 비탈이면 당긴다
const DEEP := 0.75  # 굴 안에서 걸어 들어가 보는 깊이(m)

var journey: Node
var level: Node
var failures := 0
var wrote := ""
# 한 맵에서 걸은 동안의 값
var ticks := 0
var airborne := 0
var brushed := 0  # 바위에 몸이 쓸린 틱
var hover := 0.0  # 발과 땅의 차이
var sink := 0.0  # 돌바닥에 발이 묻힌 깊이
var paving: MeshInstance3D
var slabs: TriangleMesh


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, issue: String) -> void:
	if not ok:
		failures += 1
		push_error("[prayer] " + issue)


func _run() -> void:
	journey = root.get_node(^"Journey")
	journey.saved.connect(func(id: String) -> void: wrote = id)
	var wanted: String = "".join(STAGES.keys()) if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
	for letters: String in STAGES:
		var number: int = STAGES[letters]
		if FileAccess.file_exists("user://s%d.json" % number):
			push_error("[prayer] 저장이 남아 있는 HOME입니다. 빈 HOME으로 다시 돌립니다.")
			quit(2)
			return
	for letters: String in STAGES:
		var before := ""
		var stacked := 0
		for key in letters:
			if not key in wanted:
				continue
			if before.is_empty():
				change_scene_to_file("res://maps/%s.tscn" % key)
			else:
				journey.travel(key, (before + key).to_upper())
			await _ready_map()
			await _visit(key, STAGES[letters], stacked)
			stacked += 1
			before = key
	print("[prayer] maps=", wanted, " failures=", failures)
	quit(0 if failures == 0 else 1)


func _ready_map() -> void:
	await scene_changed
	level = current_scene
	if not level.snapshot().playable:
		await Signal(level, &"playable")
	for _i in 6:
		await physics_frame


func _visit(key: String, number: int, stacked: int) -> void:
	ticks = 0
	airborne = 0
	brushed = 0
	hover = 0.0
	sink = 0.0
	var id := key + "_stone1"
	var prayer := key + "_prayer"
	_look(key)
	# 사당 앞까지 걸어가 돌을 든다.
	var home := level.piece(id).global_position as Vector3
	var shrine := level.get_node("Pieces/ground/Skin/Shrines/" + id) as Node3D
	var front := shrine.global_basis.z.slide(Vector3.UP).normalized()
	_stand(home + front * 3.2, -front)
	await _walk([home + front * 0.95], id + " 사당 앞")
	_check(level.player.snapshot().focus == id, id + " 사당 앞에서 돌 안내 없음")
	await _use()
	_check(journey.carried() == id, id + " 돌을 들지 못함")
	# 마당에서 기도 자리로 걸어 들어가 저장하고, 굴 안을 끝까지 밟아 본다.
	var cave := level.piece(key + "_cave").get_node(^"Skin") as Node3D
	var out := (-cave.global_basis.z).slide(Vector3.UP).normalized()
	var spot := level.piece(prayer).global_position as Vector3
	var yard := cave.global_position + out * OUT
	while level.ground.normal(yard.x, yard.z).y < 0.9:  # B의 마당은 7 m 앞에서 비탈로 떨어진다
		yard -= out * 0.25
	_stand(yard, -out)
	await _walk([spot], prayer + " 들어가기")
	_check(level.player.snapshot().focus == prayer, prayer + " 기도 안내 없음")
	wrote = ""
	await _use()
	_check(wrote == prayer and journey.has_save(), prayer + " 저장 신호 없음")
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://s%d.json" % number))
	_check(file.map == key and file.prayer == prayer and file.stones.get(id, {}).get("at") == "carried",
			prayer + " 저장 파일 내용 불일치")
	var inside := [cave.to_global(Vector3(0, 0, -1.6)), cave.to_global(Vector3(0, 0, DEEP)),
			cave.to_global(Vector3(-0.85, 0, 0.3)), cave.to_global(Vector3(0.85, 0, 0.3)), cave.to_global(Vector3(0, 0, -1.6))]
	await _walk(inside, key + " 굴 안 걷기")
	# 저장한 뒤에 내려놓은 돌은 이어 하면 다시 손에 있어야 한다.
	level.drop_carried()
	await _settle()
	_check(journey.carried() == "", id + " 내려놓기 실패")
	await _resume(key, id, stacked)
	# 이어 한 자리에서 마당으로 걸어 나와 서낭돌에 쌓고, 다시 기도해 이어 한다.
	var plinth := level.piece(key + "_plinth") as Node3D
	cave = level.piece(key + "_cave").get_node(^"Skin")
	var mouth := cave.global_position + out * 3.6
	var beside := plinth.global_position + (mouth - plinth.global_position).slide(Vector3.UP).normalized() * 1.35
	await _walk([cave.to_global(Vector3(0, 0, -2.0)), mouth], key + " 걸어 나오기")
	brushed = 0
	await _walk([beside], key + " 서낭돌로 가기")
	_check(brushed == 0, "%s 서낭돌로 걷는 동안 바위에 %d틱 쓸림" % [key, brushed])
	_check(level.player.snapshot().focus == plinth.name, key + " 걸어간 자리에서 서낭돌 안내 없음")
	await _use()
	_check(journey.stacked() == stacked + 1, key + " 쌓기 실패")
	await _walk([mouth, spot], prayer + " 되돌아가기")
	wrote = ""
	await _use()
	_check(wrote == prayer, prayer + " 돌을 쌓은 뒤 저장 신호 없음")
	await _resume(key, "", stacked + 1)
	_check(airborne <= 2, "%s 걷는 동안 %d틱 떠 있음" % [key, airborne])
	_check(sink < 0.10, "%s 돌바닥에 발이 %.3f m 묻힘" % [key, sink])
	print("[prayer] %s 걸은 틱=%d 뜬 틱=%d 발-땅=%.3f 돌바닥 묻힘=%.3f 쌓은 돌=%d" % [key, ticks, airborne, hover, sink, journey.stacked()])


func _resume(key: String, held: String, stacked: int) -> void:
	journey.resume()
	await _ready_map()
	var prayer := level.piece(key + "_prayer") as Node3D
	var player: CharacterBody3D = level.player
	_look(key)
	var facing := absf(angle_difference(player.rotation.y, prayer.global_rotation.y))
	_check(level.data.map == key and (player.global_position - prayer.global_position).length() < 0.3 and facing < 0.02
			and player.is_on_floor(), "%s 이어 한 자리 %s, 기도 자리 %s" % [key, player.global_position, prayer.global_position])
	_check(journey.carried() == held and journey.stacked() == stacked, "%s 이어 한 돌 %s %d" % [key, journey.carried(), journey.stacked()])
	var stones: Node = level.piece(key + "_plinth").get_node(^"Skin/Stones")
	for i in 4:
		_check(stones.get_child(i).visible == (i < stacked), "%s 이어 한 서낭돌 %d층" % [key, i + 1])
	_check(player.snapshot().focus == key + "_prayer", key + " 이어 한 자리에서 기도 안내 없음")


# 촛불, 돌바닥, 접지. 그림만 본다.
func _look(key: String) -> void:
	var cave := level.piece(key + "_cave").get_node(^"Skin") as Node3D
	var candles := cave.get_node_or_null(^"Candles") as Node3D
	_check(candles != null and candles.find_children("Flame*", "MeshInstance3D", true, false).size() == 3, key + " 촛불 누락")
	_check(cave.has_node(^"Candles/Spill"), key + " 굴 밖으로 이어지는 바닥빛 누락")
	_check(candles != null and candles.find_children("*", "Light3D", true, false).size() == (1 if key in "abc" else 0), key + " 굴 등불 수")
	paving = cave.get_node(^"StoneFloor")
	slabs = TriangleMesh.new()
	slabs.create_from_faces(paving.mesh.get_faces())
	var base := level.piece(key + "_plinth").get_node(^"Skin/Seonang") as MeshInstance3D
	var gap := -INF
	for p in base.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if p.y < 0.0:
			var at := base.to_global(p)
			gap = maxf(gap, at.y - level.ground.height(at.x, at.z))
	_check(is_finite(gap) and gap < 0.0, "%s 서낭돌 밑면 누락 또는 들뜸 %.3f m" % [key, gap])


func _stand(at: Vector3, facing: Vector3) -> void:
	at.y = level.ground.height(at.x, at.z)
	level.player.place(Transform3D(Basis.looking_at(facing), at))


func _walk(way: Array, tag: String) -> void:
	var player: CharacterBody3D = level.player
	await _settle()
	for goal: Vector3 in way:
		var left := Vector3.ZERO
		for _i in 600:
			left = (goal - player.global_position).slide(Vector3.UP)
			if left.length() < 0.10:
				break
			_steer(player, left.normalized() * clampf(left.length() / 0.5, 0.35, 1.0))
			await physics_frame
			_measure(player)
		_steer(player, Vector3.ZERO)
		if left.length() >= 0.25:
			_check(false, "%s 막힘. 남은 거리 %.2f m, 자리 %s" % [tag, left.length(), player.global_position])
			break
	await _settle()


func _measure(player: CharacterBody3D) -> void:
	var at := player.global_position
	ticks += 1
	brushed += int(player.is_on_wall())
	if not player.is_on_floor():
		airborne += 1
		print("[prayer] 뜬 자리 ", at.snappedf(0.01), " 굴에서 ", paving.to_local(at).snappedf(0.01))
	hover = maxf(hover, absf(at.y - level.ground.height(at.x, at.z)))
	var hit := slabs.intersect_ray(paving.to_local(at) + Vector3.UP * 1.5, Vector3.DOWN)
	if not hit.is_empty():
		sink = maxf(sink, paving.to_global(hit.position).y - at.y)


# 이동 입력은 카메라가 보는 쪽을 기준으로 한다.
func _steer(player: CharacterBody3D, push: Vector3) -> void:
	var view := Basis(Vector3.UP, player.camera.yaw)
	var ahead := push.dot(-view.z)
	var side := push.dot(view.x)
	for row: Array in [["move_forward", ahead], ["move_back", -ahead], ["move_right", side], ["move_left", -side]]:
		if row[1] > 0.001:
			Input.action_press(row[0], minf(row[1], 1.0))
		else:
			Input.action_release(row[0])


func _settle() -> void:
	for _i in 5:
		await physics_frame


func _use() -> void:
	await process_frame
	Input.action_press("interact")
	await process_frame
	Input.action_release("interact")
	await _settle()
