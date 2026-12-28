extends SceneTree
## 교체 지면의 도착 자리 재현. 문이 부르는 Journey.travel()로 건너간 뒤 입력 없이 두고, 서 있으면 문으로 걸어 돌아온다.
## 맵, 플레이어, 진행 상태는 읽기만 한다. 이웃 맵에 내려놓은 돌 하나만 Journey의 공개 함수로 미리 만든다.

const QUIET := 3600  # 입력 없이 두는 틱. 60 s

var from := OS.get_environment("FROM")
var to := OS.get_environment("TO")
var door := OS.get_environment("DOOR")
var stone := OS.get_environment("STONE")
var spot: Vector3 = str_to_var(OS.get_environment("SPOT"))
var journey: Node
var ticks := 0
var travels := []
var arrivals := []


func _initialize() -> void:
	RenderingServer.render_loop_enabled = false
	_run.call_deferred()


func _run() -> void:
	journey = root.get_node("Journey")
	journey.travel_started.connect(func(a: String, b: String, id: String) -> void: travels.append([ticks, a, b, id]))
	journey.map_entered.connect(func(id: String, entry: String) -> void:
		var p: Vector3 = current_scene.player.global_position
		arrivals.append([ticks, id, entry, current_scene.piece("ground").scene_file_path, [p.x, p.y, p.z]]))
	if change_scene_to_file("res://maps/%s.tscn" % from) != OK:
		quit(2)
		return
	await journey.map_entered
	_keep_ground()
	journey.lift(stone)
	journey.set_down(to, spot)
	journey.travel(to, door)
	await _rest(QUIET)
	var out := {"quiet_travels": travels.size(), "travels": travels.duplicate(), "arrivals": arrivals.duplicate()}
	while journey.traveling:
		await _rest(1)
	_keep_ground()
	out["there"] = _look()
	if travels.size() == 1 and current_scene.player.is_on_floor():
		Input.action_press("move_back")  # 카메라는 등 뒤에 있다. 뒤로 가면 들어온 문이다
		while travels.size() == 1 and ticks < QUIET + 600:
			await _rest(1)
		Input.action_release("move_back")
		while journey.traveling:
			await _rest(1)
		await _rest(120)
		out["back"] = _look()
		out["travels"] = travels
		out["arrivals"] = arrivals
	var file := FileAccess.open(OS.get_environment("REPORT"), FileAccess.WRITE)
	file.store_line(JSON.stringify(out, "  "))
	file.close()
	print("ARRIVAL_PROBE travels=%d" % travels.size())
	quit()


func _rest(count: int) -> void:
	for _i in count:
		await physics_frame
		ticks += 1


## 선 자리와 판의 지문. 지면의 삼각면, 조각의 순서와 자리, 맵과 진행 상태를 모두 넣는다.
func _look() -> Dictionary:
	var world := current_scene
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	for body: Node in world.piece("ground").find_children("*", "StaticBody3D", true, false):
		hash.update(var_to_bytes([body.name, body.global_transform, body.collision_layer]))
		for holder: Node in body.find_children("*", "CollisionShape3D", true, false):
			if holder.shape is ConcavePolygonShape3D:
				hash.update(holder.shape.get_faces().to_byte_array())
	var ground_hash := hash.finish().hex_encode()
	hash.start(HashingContext.HASH_SHA256)
	for folder: String in ["Pieces", "Props"]:
		for node: Node3D in world.get_node(folder).get_children():
			hash.update(var_to_bytes([node.name, node.get_meta("kind"), node.global_transform, node.visible, node.process_mode]))
	hash.update(var_to_bytes([world.snapshot(), journey.snapshot(), world.player.snapshot()]))
	var p: Vector3 = world.player.global_position
	return {"map": world.data["map"], "ground": world.piece("ground").scene_file_path, "ground_sha256": ground_hash,
		"state_sha256": hash.finish().hex_encode(), "pos": [p.x, p.y, p.z], "on_floor": world.player.is_on_floor(),
		"stone": str(journey.stone(stone)), "journey": journey.snapshot()}


## 기본 지면을 정상 교체 장면의 재료로 남긴다.
func _keep_ground() -> void:
	var folder := OS.get_environment("KEEP")
	if folder != "":
		ResourceSaver.save(current_scene._made.shells["ground"], "%s/%s.scn" % [folder, current_scene.data["map"]])
