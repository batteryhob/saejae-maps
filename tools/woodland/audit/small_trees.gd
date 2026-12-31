extends SceneTree
## small_trees.py에서 읽을 실제 나무, 근경 모델, 지면을 맵마다 기록한다.
## godot --headless --path . --fixed-fps 60 --script tools/woodland/audit/small_trees.gd -- abcdefghijklmno /tmp/forest
## survey_instance를 선언하면 불탄 자리도 생목으로 잡힌다. 일반 플레이의 식재 표만 읽는다.

const Camp := preload("res://art/shared/campfire/campfire.gd")
var ledge := {}


# 헤드리스의 MultiMesh는 변환을 되읽을 수 없다. D의 절벽 고정 묶음을 업로드 직전에 받는다.
func survey_meadow(tables: Dictionary, _frame := Transform3D.IDENTITY, fixed := false) -> void:
	if not fixed:
		return
	for key: String in tables:
		if "_0_" in key and key.get_slice("_", 0) in ["oak", "pine", "maple", "gold", "cherry", "birch", "willow", "hornbeam", "zelkova"]:
			ledge[key] = tables[key]


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0].is_empty() or not args[1].is_absolute_path() \
			or DirAccess.make_dir_recursive_absolute(args[1]) != OK:
		push_error("맵 글자와 결과 폴더의 절대 경로가 필요하다")
		quit(2)
		return
	for k in args[0]:
		ledge.clear()
		var start := Time.get_ticks_msec()
		if k not in "abcdefghijklmno" or change_scene_to_file("res://maps/%s.tscn" % k) != OK:
			quit(2)
			return
		await scene_changed
		var stage = current_scene
		if not stage.snapshot().playable:
			await stage.playable
		for i in 5:
			await physics_frame
		var host = stage.piece("ground").get_node("Skin/Dressing" if k == "d" else "Skin/SeasonStudy")
		if not host or not record(args[1].path_join(k), k, stage.ground, host):
			push_error("나무 조사 실패 " + k)
			quit(2)
			return
		print("TREES ", k, " ms=", Time.get_ticks_msec() - start)
	quit()


func record(path: String, k: String, ground, host) -> bool:
	var file := FileAccess.open(path + ".bin", FileAccess.WRITE)
	if not file:
		return false
	var trees := []
	var models := {}
	for cell in host.tree_rows.values():
		for old: String in cell:
			var kind := old.get_slice("_", 0) + "_" + old.get_slice("_", 2)
			var model := old.get_slice("_", 0) + "_0_" + old.get_slice("_", 2)
			if not models.has(model):
				var mesh: Mesh = host.resource(model) if k == "d" else host._mesh(model)
				save_mesh(file, models, model, mesh)
			for t: Transform3D in cell[old]:
				var seed: Vector3 = host.layout.source(t.origin)
				var tag := float(posmod(hash(seed), 3)) * .31
				if k == "d":
					var foot := Vector2(seed.x, seed.z)
					var style := int(host.silhouettes[foot][4]) if host.silhouettes.has(foot) else 0
					tag = .25 if style == 1 else (.625 if style > 0 else 1.)
				var fit: Color = host.root_fitter.fit(kind, t, ground) if host.root_fitter.ROOT_ENDS.has(kind) else Color()
				trees.append(row(model, t, seed, tag, fit))
	# D 절벽 위 세 그루는 골짜기 지면과 다른 충돌면을 쓴다. 렌더 묶음의 자세와 뿌리 보정을 읽는다.
	var crest := []
	if k == "d":
		for model: String in ledge:
			if not models.has(model):
				save_mesh(file, models, model, host.resource(model))
			var kind := model.get_slice("_", 0) + "_" + model.get_slice("_", 2)
			for pose: Transform3D in ledge[model]:
				var t: Transform3D = host.clearance.fit(pose, false)
				var fit: Color = host.root_fitter.fit(kind, t, ground, host.level)
				crest.append(row(model, t, t.origin, 1., fit))
	var height := [file.get_position(), ground.origin.x, ground.origin.y, ground.cell, ground.size.x, ground.size.y]
	file.store_buffer(ground.heights.to_byte_array())
	if file.get_error() != OK or trees.is_empty():
		return false
	file.close()
	var data: Dictionary = load("res://maps/%s_data.gd" % k).DATA
	var trails := {}
	var places := {}
	var fixed := []
	# D의 충돌 소나무는 군락표 밖에 별도 장면으로 심겨 있다.
	for item in data.solids:
		if item.kind != "pine":
			continue
		var path_skin := "res://art/%s/%s.tscn" % [k, item.id]
		if not ResourceLoader.exists(path_skin):
			continue
		var skin = load(path_skin).instantiate()
		for draw: MeshInstance3D in skin.find_children("*", "MeshInstance3D", true, false):
			var model := draw.mesh.resource_path.get_file().get_basename()
			var t: Transform3D = skin.transform * draw.transform
			var b := t.basis
			var p := t.origin
			fixed.append([model, p.x, p.y, p.z, b.x.x, b.x.z, b.y.x, b.y.y, b.y.z,
				1., p.x, p.z, 0., 0., b.z.x, b.z.z])
		skin.free()
	var solids := []
	for item in data.solids:
		if item.kind == "pine":
			for i in item.at.size():
				var p = item.at[i]
				solids.append([item.id, i, p[0], p[1], p[2]])
	for floor_row in data.floors:
		if floor_row.kind == "trail":
			trails[floor_row.id] = []
			for p in floor_row.pts:
				trails[floor_row.id].append([p[0], p[2]])
	for item in data.props + data.solids:
		if item.kind in ["plinth", "gate", "stone", "cave"]:
			var p = item.pos if item.has("pos") else item.at[0]
			places[item.id] = [p[0], p[2]]
	for child: Node in current_scene.get_node(^"Pieces/ground/Skin").get_children():
		if child is Camp:
			places[child.name] = [child.global_position.x, child.global_position.z]
	var sites: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://jeongja/sites.json"))
	if sites.has(k):
		places["jeongja"] = [sites[k].pose[0], sites[k].pose[2]]
	file = FileAccess.open(path + ".json", FileAccess.WRITE)
	if not file:
		return false
	file.store_string(JSON.stringify({"models": models, "rows": trees, "height": height,
		"crest": crest, "trails": trails, "places": places, "solids": solids, "fixed": fixed}, "", false, true))
	file.close()
	print("TREES ", k, " count=", trees.size(), " crest=", crest.size(), " fixed=", fixed.size())
	return true


func save_mesh(file: FileAccess, models: Dictionary, model: String, mesh: Mesh) -> void:
	models[model] = []
	for j in mesh.get_surface_count():
		var vertices: PackedVector3Array = mesh.surface_get_arrays(j)[Mesh.ARRAY_VERTEX]
		models[model].append([file.get_position(), vertices.size()])
		file.store_buffer(vertices.to_byte_array())


func row(model: String, t: Transform3D, seed: Vector3, tag: float, fit: Color) -> Array:
	var p := t.origin
	var b := t.basis
	# 모든 배치 행은 수평 회전, 폭, 높이, 기울기로 정해진다. 축 가정이 깨지면 수치를 잘못 읽지 않는다.
	assert(is_zero_approx(b.x.y) and is_equal_approx(b.z.x, -b.x.z) and is_equal_approx(b.z.z, b.x.x) and is_zero_approx(b.z.y))
	return [model, p.x, p.y, p.z, b.x.x, b.x.z, b.y.x, b.y.y, b.y.z, tag, seed.x, seed.z, fit.r, fit.g]
