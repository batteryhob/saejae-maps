extends SceneTree
## 산 나무, 탄 나무, 고사목, 부러진 줄기, 밑동, 통나무를 게임이 여는 그대로 열어 그려지는 노드에서 적는다.
## 맵, 그림, 저장은 읽기만 한다. charcheck.py가 부르고 읽는다.
##
## 여기에는 survey_instance, survey_meadow, plan_sites를 두지 않는다. grove.gd는 그 이름이 보이면 불탄 나무를 건너뛴다.
## 렌더러는 있어야 한다. 헤드리스의 빈 렌더러는 MultiMesh에 넣은 자세를 돌려주지 않는다.
##
## <맵>.bin   4바이트 수를 이어 적은 것. <맵>.json의 [시작, 개수]가 가리킨다
## <맵>.json  그물, 나무와 잔해, 돌, 관목, 길과 터, 가리면 안 되는 시선, 걸으며 센 결과

const Land := preload("res://src/geo/land.gd")
const BYPASS := [&"survey_instance", &"survey_meadow", &"plan_sites"]
const REMAINS := ["trunk", "stump", "log"]
const STALL := 900  # 맵 하나에 허용하는 시간(초)
const STEP := 12.0  # 걸으며 세는 간격(m)
const SURE := 300.0  # 이 안에 선 나무는 꼭 한 번 그려져야 한다. 먼 덩이가 안개 뒤로 빠지는 거리보다 가깝다

var stage
var layer
var trees := {}  # 배치표에 적힌 나무의 종
var sown := {}  # 배치표가 심은 자리
var bin: FileAccess
var meshes := {}
var ground_bodies: Array[RID] = []
var deadline := 0


func _initialize() -> void:
	deadline = Time.get_ticks_msec() + STALL * 1000
	run.call_deferred()


## 스크립트가 깨지면 기다리던 신호가 오지 않는다. 그때도 실패로 끝낸다.
func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > deadline:
		push_error("CHARCHECK %d초 안에 끝나지 않았다" % STALL)
		quit(3)
	return false


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or DisplayServer.get_name() == "headless" or BYPASS.any(has_method):
		push_error("CHARCHECK 맵 하나와 결과 폴더, 렌더러가 필요하고 불을 건너뛰게 하는 이름이 없어야 한다")
		quit(2)
		return
	var id := args[0]
	if change_scene_to_file("res://maps/%s.tscn" % id) != OK:
		quit(2)
		return
	await scene_changed
	stage = current_scene
	if not stage.snapshot().playable:
		await stage.playable
	layer = stage.piece("ground").get_node("Skin").get_node("SeasonStudy")
	while not layer.built:
		await process_frame
	for n in 3:
		await physics_frame
	layer.set_process(false)
	for body: CollisionObject3D in stage.piece("ground").find_children("*", "CollisionObject3D", true, false):
		ground_bodies.append(body.get_rid())

	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/%s/siting.json" % id))
	for row: Array in plan.trees:
		trees[row[0].get_slice("_", 0)] = true
		sown[layer.layout.foot(Vector2(row[1], row[2]))] = true
	bin = FileAccess.open(args[1].path_join(id + ".bin"), FileAccess.WRITE)
	var land: RefCounted = Land.of(stage)
	land._look()
	var stems := []
	var others := []
	var feet := {}
	for view: MultiMeshInstance3D in stage.find_children("*", "MultiMeshInstance3D", true, false):
		var what := sort(view)
		if what.is_empty() or (what[0] == "shrub" and what[1] != 0):  # 관목은 거리마다 다른 그물 세 벌이 늘 함께 있다
			continue
		var data := view.multimesh.buffer
		var wide := data.size() / view.multimesh.instance_count
		shape(what[0], what[2], view.multimesh.mesh)
		if what[0] in ["stone", "shrub"]:
			others.append([what[0], what[2], put(data), wide])
			continue
		# 나무 하나가 먼 덩이와 가까운 칸에 함께 있다. 뿌리의 자리로 한 번만 센다. 갈래가 다르면 겹쳐 선 것이므로 따로 적는다
		for i in view.multimesh.instance_count:
			var pose := pose_of(data, i * wide)
			if feet.get(pose.origin, "") != what[0]:
				feet[pose.origin] = what[0]
				stems.append(stem(land, what[0], what[2], pose))
	var ground = stage.ground
	var burn = layer.dusk.burn if layer.dusk else null
	var lines := PackedFloat32Array()
	for row: Array in land._lines:
		lines.append_array([1.0 if row[0] == "ahead" else 0.0, row[1].x, row[1].y, row[1].z, row[2].x, row[2].y, row[2].z])
	for spot: Array in land._spots:
		if spot[0] == "arena":
			lines.append_array(arena(land, spot[1], spot[3]))
	var sheet := {
		"map": id, "title": stage.data.title, "burnt": burn != null, "sown": plan.trees.size(), "counts": layer.counts,
		"pines": stage.data.solids.reduce(func(n: int, row: Dictionary) -> int: return n + (row.at.size() if row.kind == "pine" else 0), 0),
		"meshes": meshes, "stems": stems, "others": others, "walk": walk(land, feet),
		"grid": [ground.origin.x, ground.origin.y, ground.cell, ground.size.x, ground.size.y], "heights": put(ground.heights),
		"roads": (land._roads + land._reservations).map(road), "lines": put(lines),
		"spots": land._spots.map(func(row: Array) -> Array: return [row[0], row[1].x, row[1].y, row[2].x, row[2].y, row[3]]),
	}
	bin.close()
	var out := FileAccess.open(args[1].path_join(id + ".json"), FileAccess.WRITE)
	out.store_string(JSON.stringify(sheet))
	out.close()
	print("CHARCHECK %s 나무와 잔해 %d, 걸으며 센 자리 %d" % [id, stems.size(), sheet.walk.stops])
	quit()


## 이 노드가 그리는 것. [갈래, 거리 단계, 가까운 그물의 이름]. 나무도 돌도 관목도 아니면 비어 있다.
func sort(view: Node) -> Array:
	var part: PackedStringArray = str(view.get_meta(&"catalog", "")).split("_")
	if part[0] == "snag":
		return ["burnt", int(part[1]), "%s_0_%s" % [part[2], part[3]]]
	if part[0] in REMAINS:
		return [part[0], 0, "_".join(part)]
	if part[0] == "shrub":
		return ["shrub", int(part[2]), "_".join(part)]
	if part[0] in layer.STONE:
		return ["stone", 0, "_".join(part)]
	if trees.has(part[0]):
		return ["living", int(part[1]), "%s_0_%s" % [part[0], part[2]]]
	return []


func put(data) -> Array:
	var bytes: PackedByteArray = data.to_byte_array()
	var at := bin.get_position() / 4
	bin.store_buffer(bytes)
	return [at, bytes.size() / 4]


## 가까이에서 보이는 그물. 나무는 잎을 빼고 줄기와 가지만 적는다. 산 나무와 탄 나무의 줄기는 같은 그물이다.
func shape(what: String, key: String, mesh: Mesh) -> void:
	if meshes.has(key):
		return
	if what in ["living", "burnt"]:
		mesh = load("res://art/shared/plants/%s.res" % key)
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var order = arrays[Mesh.ARRAY_INDEX]
	meshes[key] = [put(points), put(order if order else PackedInt32Array(range(points.size()))), put(arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] else PackedColorArray())]


func pose_of(data: PackedFloat32Array, k: int) -> Transform3D:
	return Transform3D(Vector3(data[k], data[k + 4], data[k + 8]), Vector3(data[k + 1], data[k + 5], data[k + 9]),
		Vector3(data[k + 2], data[k + 6], data[k + 10]), Vector3(data[k + 3], data[k + 7], data[k + 11]))


## 나무나 잔해 하나. [갈래, 그물, 배치표가 심었는가, 자세 12, 셰이더에 가는 값 4, 땅의 높이, 벽 속인가, 닿은 충돌 지물]
func stem(land, what: String, key: String, pose: Transform3D) -> Array:
	var foot := Vector2(pose.origin.x, pose.origin.z)
	var kind := key.get_slice("_", 0) + "_" + key.get_slice("_", 2)
	var fit := Color(0, 0, 0, 0)
	if not what in REMAINS:
		if layer.root_fitter.ROOT_ENDS.has(kind):
			fit = layer.root_fitter.fit(kind, pose, stage.ground)
		fit.a = float(posmod(hash(layer.layout.source(pose.origin)), 3)) * 0.31
	var size := pose.basis.y.length()
	var low := pose.origin + Vector3.UP * 0.7 * size
	var high := pose.origin + Vector3.UP * 2.0 * size
	if what == "stump":
		high = low
	elif what == "log":
		var half: float = 0.5 * layer.dusk.burn.LOGS[int(key.get_slice("_", 1))] - 0.3
		low = pose * Vector3(-half, 0.22, 0)
		high = pose * Vector3(half, 0.22, 0)
	var b := pose.basis
	return [what, key, sown.has(foot), [b.x.x, b.y.x, b.z.x, pose.origin.x, b.x.y, b.y.y, b.z.y, pose.origin.y, b.x.z, b.y.z, b.z.z, pose.origin.z],
		[fit.r, fit.g, fit.b, fit.a], stage.ground.height(foot.x, foot.y), land._state_at(foot) == 2, touching(low, high, 0.3)]


## 몸통에 겹치거나 몸통을 삼킨 충돌 지물. 땅은 뺀다.
func touching(from: Vector3, to: Vector3, radius: float) -> Array:
	var body := CapsuleShape3D.new()
	body.radius = radius
	body.height = from.distance_to(to) + 2.0 * radius
	var up := (to - from).normalized() if from != to else Vector3.UP
	var side := up.cross(Vector3.RIGHT if absf(up.y) > 0.9 else Vector3.UP).normalized()
	var middle := (from + to) * 0.5
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = body
	ask.collision_mask = 1
	ask.exclude = ground_bodies
	ask.transform = Transform3D(Basis(side, up, side.cross(up)), middle)
	var space: PhysicsDirectSpaceState3D = stage.get_world_3d().direct_space_state
	var out := {}
	for hit: Dictionary in space.intersect_shape(ask, 16):
		out[str(stage.get_path_to(hit.collider))] = true
	# 물리는 지물의 겉면만 알아 통째로 든 몸통을 겹침으로 치지 않는다. 네 옆에서 몸통까지 오는 길이 모두 한 지물에 막히면 그 속이다
	var around := {}
	for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		var passed := ground_bodies.duplicate()
		for n in 16:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(middle + way * 8.0, middle, 1, passed))
			if hit.is_empty():
				break
			passed.append(hit.rid)
			var where := str(stage.get_path_to(hit.collider))
			around[where] = around.get(where, 0) + 1
	for where: String in around:
		if around[where] == 4:
			out[where] = true
	return out.keys()


## 전투터의 가장자리와 중간에 선 사람의 카메라에서 터의 가운데 폭을 보는 선. 땅에 막힌 것은 뺀다.
func arena(land, heart: Vector2, radius: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for n in 96:
		var way := Vector2.from_angle(TAU * n / 96.0)
		var feet := heart + way * radius * (1.0 if n % 2 else 0.5)
		var back: Vector2 = feet + way * Land.EYES[1].x
		var eye := Vector3(back.x, stage.ground.height(feet.x, feet.y) + Land.EYES[1].y, back.y)
		for k in 6:
			var there := heart + way.orthogonal() * radius * 0.5 * (k % 3 - 1)
			var goal := Vector3(there.x, stage.ground.height(there.x, there.y) + (0.2 if k < 3 else 1.0), there.y)
			if land._clear(eye, goal):
				out.append_array([2.0, eye.x, eye.y, eye.z, goal.x, goal.y, goal.z])
	return out


func road(row) -> Array:
	return [row.id, row.deck, [row.a.x, row.a.z, row.b.x, row.b.z, row.left.x, row.left.y, row.right.x, row.right.y, row.a.y, row.b.y],
		Array(row.poly).map(func(p: Vector2) -> Array: return [p.x, p.y])]


## 사람을 큰길과 관찰 지점에 세우고 게임이 하던 대로 나무를 갈아 세운다. 어디에서나 나무 하나는 한 번만 서 있어야 한다.
func walk(land, feet: Dictionary) -> Dictionary:
	var stops: Array[Vector3] = []
	for route: Dictionary in stage.data.routes:
		if route.kind != "main":
			continue
		for id: String in route.via:
			for part in land._roads:
				if part.id == id and part.poly.is_empty() and (stops.is_empty() or stops[-1].distance_to(part.a) >= STEP):
					stops.append(part.a)
		break
	for beat: Dictionary in stage.data.beats:
		stops.append(beat.pos)
	var out := {"stops": stops.size(), "twice": [], "missing": [], "strange": []}
	for at: Vector3 in stops:
		stage.player.global_position = at
		layer._process(0.0)
		var seen := {}
		for view: MultiMeshInstance3D in layer.find_children("*", "MultiMeshInstance3D", true, false):
			var what := sort(view)
			if what.is_empty() or what[0] in ["stone", "shrub"] or not view.is_visible_in_tree():
				continue
			var data := view.multimesh.buffer
			var wide := data.size() / view.multimesh.instance_count
			for k in range(0, data.size(), wide):
				var foot := Vector3(data[k + 3], data[k + 7], data[k + 11])
				seen[foot] = seen.get(foot, 0) + 1
		for foot: Vector3 in feet:
			var here := [at.x, at.z, foot.x, foot.z, seen.get(foot, 0)]
			if here[4] > 1:
				out.twice.append(here)
			elif here[4] == 0 and Vector2(foot.x - at.x, foot.z - at.z).length() < SURE:
				out.missing.append(here)
		for foot: Vector3 in seen:
			if not feet.has(foot):
				out.strange.append([at.x, at.z, foot.x, foot.z, seen[foot]])
	return out
