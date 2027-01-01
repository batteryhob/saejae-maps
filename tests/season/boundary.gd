extends SceneTree
## 계절과 맵·에셋의 경계. 계절이 바꿔 넣은 소나무와 하늘을 가리거나 덮지 않는지(docs/replacement.md의 art/<맵>/<id>.tscn,
## art/<맵>/Sky.tscn), 맵을 떠났다 돌아와도 남기거나 쌓거나 다른 맵으로 번지게 하는 것이 없는지 본다.
##
##     python3 "$qa" drive "$run" tests/season/boundary.gd              # 15맵
##     python3 "$qa" drive "$run" tests/season/boundary.gd adgkm        # 철마다 한 맵
##     python3 "$qa" drive "$run" tests/season/boundary.gd adgkm --bare # 해 없이 환경만 한 겹 안에 든 하늘. 바꾼 맵만 본다
##
## 맵마다 VISITS를 한 프로세스에서 잇는다. art/<맵>/에 시험 장면을 놓았다가 되돌리므로 검수 사본(verify.py launch)에서만 돌린다.
## 한 방문이 PATIENCE를 넘기면 실패로 그친다. 배치표가 낡은 맵은 게임이 스스로 멈춰(map_root.gd의 stop) 종료값 2로 끝난다.

const MapData := preload("res://src/map_data.gd")
const Air := preload("res://art/shared/season/air.gd")
const TREE := "res://art/shared/plants/pine_0_0.res"
const BERRY := preload("res://art/d/looks/berry.res")  # 맵들이 함께 쓰는 원본. 쥐고 있어야 앞 맵이 남긴 값이 드러난다
const SKIP := ["resource_path", "resource_name", "resource_scene_unique_id", "resource_local_to_scene", "script"]
const TOUCH := 0.3  # 숲의 나무가 같은 자리에 섰다고 보는 거리(m)
const PATIENCE := 300  # 한 방문에 쓰는 시간(s). 서다 만 맵은 알리는 신호가 없어 기다리는 쪽이 스스로 깨어나지 못한다
const STAY := -1  # 계절이 다 설 때까지 머문다
const SWAP := -2  # 시험 장면으로 바꾸고 머문다
# 0·1·4는 들어서고 그만큼의 틱 뒤에 떠난다. 첫 방문은 남겨 두는 지형과 셰이더를 쌓으므로 수는 두 번째부터 견준다.
const VISITS := [STAY, STAY, 0, 1, 4, SWAP, SWAP, STAY]
const TALLY := {"objects": Performance.OBJECT_COUNT, "resources": Performance.OBJECT_RESOURCE_COUNT,
	"nodes": Performance.OBJECT_NODE_COUNT, "orphans": Performance.OBJECT_ORPHAN_NODE_COUNT}
const ART := ["res://art", "res://grotto", "res://gwan", "res://hongye", "res://jeongja", "res://seokdeung", "res://seonghwang", "res://waymark"]

var faults := 0
var watch := Watch.new()
var _mounted := {}  # 지금 art/에 놓인 시험 장면
var _visit := ""
var _since := 0  # 이 방문을 시작한 때(ms)


## 엔진과 스크립트의 오류를 센다. 오류가 나도 엔진은 그 함수만 그치고 이어 가므로 종료값으로는 알 수 없다.
class Watch extends Logger:
	var seen := PackedStringArray()
	var gate := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_WARNING:
			gate.lock()
			seen.append("%s (%s:%d %s)" % [rationale if rationale else code, file, line, function])
			gate.unlock()


func _initialize() -> void:
	_run.call_deferred()


func _process(_delta: float) -> bool:
	if _visit.is_empty() or Time.get_ticks_msec() - _since < PATIENCE * 1000:
		return false
	_expect(false, _visit, "%d초가 지나도 끝나지 않았다. 맵이나 계절이 서다 말았다" % PATIENCE)
	quit(1)
	return true


func _finalize() -> void:
	_restore()  # 도중에 그쳐도 시험 장면을 남기지 않는다


func _run() -> void:
	OS.add_logger(watch)
	var args := OS.get_cmdline_user_args()
	var bare := args.has("--bare")
	var maps := "abcdefghijklmno"
	for arg in args:
		if not arg.begins_with("--"):
			maps = arg
	for map in maps:
		await _check(map, bare)
	_visit = ""
	print("SEASON_BOUNDARY ", maps, " bare=", bare, " faults=", faults)
	OS.remove_logger(watch)
	quit(0 if faults == 0 else 1)


func _check(map: String, bare: bool) -> void:
	var before := faults
	var looks := []
	var left := []
	var scenes := _scenes(map, bare)
	var held := []  # 장면을 쥔 채로 다시 들어온다. 계절이 장면의 자원을 고쳐 쓰면 두 번째에 쌓인 값이 드러난다
	var plan: Array = [SWAP, SWAP] if bare else VISITS
	for i in plan.size():
		var visit: int = plan[i]
		var title := "%s#%d" % [map, i + 1]
		_visit = title
		_since = Time.get_ticks_msec()
		if visit == SWAP and held.is_empty():
			held = _put(scenes)
		var stage := await _enter(map)
		if visit >= 0:
			for tick in visit:
				await physics_frame
		else:
			var host := await _settle(stage)
			if visit == SWAP:
				await _swapped(stage, host, title)
			else:
				looks.append(_look(stage, title))
		change_scene_to_file("res://main.tscn")
		await scene_changed
		await _wait(90)  # 떠날 때 돌던 막과 알림의 트윈, 타이머가 끝난 뒤에 센다
		if visit == SWAP and (i + 1 == plan.size() or plan[i + 1] != SWAP):
			held.clear()
			_restore()
		_errors(title)
		left.append(_tally())
		print("LEFT ", title, " ", left[-1], " faults=", faults - before)
	for i in range(1, looks.size()):
		var off := _differ(looks[0], looks[i], 0.002)  # 구름과 돌풍은 틱 하나만 어긋나도 끝자리가 다르다
		_expect(off.is_empty(), map, "다시 선 그림이 처음과 %d곳 다르다. %s" % [off.size(), "; ".join(off.slice(0, 6))])
	for i in range(2, left.size()):
		if plan[i] != SWAP:  # 바꾼 방문 뒤에는 쥐고 있는 장면이 남는다
			for key: String in TALLY:
				_expect(left[i][key] <= left[1][key], "%s#%d" % [map, i + 1], "떠난 뒤 %s가 늘었다: %d → %d" % [key, left[1][key], left[i][key]])
	_originals(map)
	_errors(map)
	print("BOUNDARY ", map, " bare=", bare, " faults=", faults - before)


func _enter(map: String) -> Node:
	change_scene_to_file("res://maps/%s.tscn" % map)
	await scene_changed
	if not current_scene.is_playable():
		await current_scene.playable
	return current_scene


## 땅과 나무를 세우는 마디(grove.gd, D는 field.gd)가 다 서고 그 철의 빛까지 입기를 기다린다.
func _settle(stage: Node) -> Node:
	var skin := stage.get_node(^"Pieces/ground/Skin")
	var host := skin.get_node_or_null(^"SeasonStudy")
	if host == null:
		host = skin.get_node(^"Dressing")
	while not host.built:
		await process_frame
	await _wait(12)
	return host


func _wait(ticks: int) -> void:
	for i in ticks:
		await physics_frame
		await process_frame


func _expect(good: bool, title: String, text: String) -> void:
	if not good:
		faults += 1
		print("  FAULT ", title, ": ", text)


func _errors(title: String) -> void:
	for fault in watch.seen:
		_expect(false, title, "오류 " + fault)
	watch.seen.clear()


# 재진입 ----------------------------------------------------------------------

func _look(stage: Node, title: String) -> Dictionary:
	var look := _flat(stage.get_node(^"Sky"), "Sky", {})
	var paints := {}
	var views := stage.find_children("*", "GeometryInstance3D", true, false)
	for view: GeometryInstance3D in views:
		for paint in _worn(view):
			paints[paint] = true
			if paint is ShaderMaterial and paint.shader and not paint.resource_path.is_empty():
				var own: String = paint.shader.resource_path.get_slice("::", 0)
				_expect(own.is_empty() or FileAccess.file_exists(own), title, "파일의 재질 %s가 철의 사본 %s를 입었다" % [paint.resource_path, own])
				_expect(paint.get_shader_parameter("vale") == null, title, "파일의 재질 %s에 이 맵의 골안개가 들었다" % paint.resource_path)
	look["paints"] = paints.size()
	look["views"] = views.size()
	look["lights"] = stage.find_children("*", "Light3D", true, false).size()
	return look


func _tally() -> Dictionary:
	var out := {}
	for key: String in TALLY:
		out[key] = int(Performance.get_monitor(TALLY[key]))
	return out


static func _worn(view: GeometryInstance3D) -> Array[Material]:
	var worn: Array[Material] = [view.material_override]
	var mesh: Mesh = null
	if view is MeshInstance3D:
		mesh = view.mesh
		for i: int in view.get_surface_override_material_count():
			worn.append(view.get_surface_override_material(i))
	elif view is MultiMeshInstance3D and view.multimesh:
		mesh = view.multimesh.mesh
	for i: int in mesh.get_surface_count() if mesh else 0:
		worn.append(mesh.surface_get_material(i))
	return worn.filter(func(paint: Material) -> bool: return paint != null)


## 아직 올라와 있는 재질 파일과 열매의 재질을 디스크에서 새로 읽은 것과 견준다. 다른 맵과 함께 쓰는 원본이다.
func _originals(map: String) -> void:
	var paints: Array = range(BERRY.get_surface_count()).map(BERRY.surface_get_material)
	var count := 0
	for folder: String in ART:
		for path in _files(folder):
			if ResourceLoader.has_cached(path):
				count += 1
				var off := _differ(_flat(ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE), "", {}), _flat(load(path), "", {}))
				_expect(off.is_empty(), map, "원본 재질 %s가 바뀌었다. %s" % [path, "; ".join(off.slice(0, 6))])
				if load(path) is ShaderMaterial:
					paints.append(load(path))
	# 셰이더가 읽지 않는 값은 속성에 나오지 않는다. 골안개의 지도는 이름으로 묻는다
	for paint: ShaderMaterial in paints:
		_expect(paint.get_shader_parameter("vale") == null, map, "원본 재질 %s에 이 맵의 골안개가 남았다" % paint.resource_path)
	print("ORIGINALS ", map, " cached=", count)


static func _files(folder: String) -> PackedStringArray:
	var out := PackedStringArray()
	for name in DirAccess.get_files_at(folder):
		if name.get_extension() == "tres":
			out.append(folder.path_join(name))
	for name in DirAccess.get_directories_at(folder):
		out.append_array(_files(folder.path_join(name)))
	return out


# 바꾼 소나무와 하늘 ------------------------------------------------------------

func _swapped(stage: Node, host: Node, title: String) -> void:
	var map: String = stage.data.map
	_same(stage.get_node(^"Sky"), "res://art/%s/Sky.tscn" % map, title + " 들머리 하늘")
	# 가장 높은 문으로 옮겨 시각과 날씨를 바꾼다
	var top: Dictionary = {}
	for row: Dictionary in stage.data.props:
		if row.kind in ["start", "portal", "gate"] and (top.is_empty() or row.pos.y > top.pos.y):
			top = row
	stage.player.place(stage._arrival(top.id))  # 문의 판정 밖 6 m 안쪽이라 다른 맵으로 넘어가지 않는다
	await _wait(45)
	_same(stage.get_node(^"Sky"), "res://art/%s/Sky.tscn" % map, title + " 마루 하늘")
	_expect(stage.find_children("DistantSpurs", "", true, false).is_empty(), title, "먼 산까지 맡은 하늘 앞에 계절의 산줄기가 남았다")
	var sky: Node3D = stage.get_node(^"Sky")
	var sun := sky.global_basis.z.normalized() if sky is DirectionalLight3D else Vector3.ZERO
	_expect(Air.new(stage).key(Vector3.ZERO).is_equal_approx(sun), title, "땅을 칠할 해가 바꾼 하늘의 것이 아니다")
	var pine := _pine_of(map)
	for row: Dictionary in stage.data.solids:
		if row.kind == "pine":
			for spot: Array in row.at:
				var trees := _trees(host, Vector2(spot[0], spot[2]))
				if row.id == pine:
					_expect(trees == 0, title, "바꾼 소나무 %s 자리에 숲의 나무 %d그루가 겹쳐 섰다" % [pine, trees])
				else:
					_expect(trees > 0, title, "바꾸지 않은 소나무 %s의 자리가 비었다" % row.id)
	if pine.is_empty():
		return
	var skin: Node3D = stage.piece(pine).get_node(^"Skin")
	_expect(skin.is_visible_in_tree(), title, "바꾼 소나무 %s를 숨겼다" % pine)
	_same(skin, "res://art/%s/%s.tscn" % [map, pine], title + " " + pine, ["Shared"])
	for tree: MeshInstance3D in [skin, skin.get_node(^"Shared")]:
		for i in tree.mesh.get_surface_count():
			var paint := tree.get_active_material(i)
			_expect(paint is ShaderMaterial and paint.resource_path.is_empty(), title, "%s에서 숲의 물감을 쓰는 면 %d가 이 맵의 사본을 받지 않았다" % [tree.name, i])


static func _pine_of(map: String) -> String:
	for row: Dictionary in MapData.of(map).solids:
		if row.kind == "pine":
			return row.id
	return ""


func _trees(host: Node, at: Vector2) -> int:
	var count := 0
	for cell: Dictionary in host.tree_rows.values():
		for key: String in cell:
			for pose: Transform3D in cell[key]:
				count += int(Vector2(pose.origin.x, pose.origin.z).distance_to(at) < TOUCH)
	return count


## 디스크에서 새로 읽은 장면과 값이 모두 같은가. 소나무의 뿌리는 숲의 물감을 쓰므로 그 면만 따로 본다.
func _same(shown: Node, path: String, title: String, apart: Array = []) -> void:
	var fresh: Node = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	fresh.name = shown.name
	var off := Array(_differ(_flat(fresh, "", {}, apart), _flat(shown, "", {}, apart))).filter(
			func(row: String) -> bool: return not row.begins_with("/surface_material_override/"))
	fresh.free()
	_expect(off.is_empty(), title, "%d곳이 장면과 다르다. %s" % [off.size(), "; ".join(off.slice(0, 6))])


static func _differ(want: Dictionary, got: Dictionary, slack := 0.0) -> PackedStringArray:
	var off := PackedStringArray()
	for key: String in want:
		if not got.has(key) or got[key] != want[key] and not _close(got[key], want[key], slack):
			off.append("%s %s → %s" % [key, str(want[key]).left(40), str(got.get(key, "없음")).left(40)])
	for key: String in got:
		if not want.has(key):
			off.append(key + " 더해짐")
	return off


static func _close(a: Variant, b: Variant, slack: float) -> bool:
	if a is Color and b is Color:
		return Vector4(a.r, a.g, a.b, a.a).distance_to(Vector4(b.r, b.g, b.b, b.a)) <= slack
	return a is float and b is float and absf(a - b) <= slack


## 저장되는 값을 경로별로 편다. 그물과 그림은 방문마다 새로 짓는 것이 있어 종류만 적는다. apart는 들여다보지 않을 마디다.
static func _flat(thing: Object, at: String, out: Dictionary, apart: Array = []) -> Dictionary:
	for row: Dictionary in thing.get_property_list():
		if not row.usage & PROPERTY_USAGE_STORAGE or row.name in SKIP:
			continue
		var value: Variant = thing.get(row.name)
		if value is Resource and (value.resource_path.is_empty() or value.resource_path.contains("::")):
			if value is Mesh or value is Texture:
				out[at + "/" + row.name] = value.get_class()
			else:
				_flat(value, at + "/" + row.name, out)
		else:
			out[at + "/" + row.name] = value.resource_path if value is Resource else value
	if thing is Node:
		for child: Node in thing.get_children():
			if not String(child.name) in apart:
				# 이름 없이 세운 마디의 번호는 방문마다 다르다. 자리로 부른다
				_flat(child, at + "/" + (str(child.get_index()) if child.name.begins_with("@") else String(child.name)), out)
	return out


# 시험 장면 --------------------------------------------------------------------

## 경로 → {새 장면, 원래 있던 글}
func _scenes(map: String, bare: bool) -> Dictionary:
	var out := {"res://art/%s/Sky.tscn" % map: {"scene": _sky(bare)}}
	if not _pine_of(map).is_empty():
		out["res://art/%s/%s.tscn" % [map, _pine_of(map)]] = {"scene": _pine()}
	for path: String in out:
		if FileAccess.file_exists(path):
			out[path].text = FileAccess.get_file_as_string(path)
	return out


## 시험 장면을 제자리에 놓고 쥔다.
func _put(scenes: Dictionary) -> Array:
	_mounted = scenes
	return scenes.keys().map(func(path: String) -> Resource:
		ResourceSaver.save(scenes[path].scene, path)
		return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE))


func _restore() -> void:
	for path: String in _mounted:
		DirAccess.remove_absolute(path)
		if _mounted[path].has("text"):
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_string(_mounted[path].text)
			file.close()
	_mounted = {}


## 뿌리가 곧 빛이다. 해가 있는 하늘은 해, 없는 하늘(bare)은 등이고 환경은 한 겹 안에 든다.
func _sky(bare: bool) -> PackedScene:
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color(0.31, 0.12, 0.44)
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color(0.2, 0.9, 0.3)
	air.ambient_light_energy = 0.37
	air.fog_enabled = true
	air.fog_light_color = Color(0.9, 0.1, 0.6)
	air.fog_density = 0.0007
	var world := WorldEnvironment.new()
	world.name = "Air"
	world.environment = air
	if bare:
		var lamp := OmniLight3D.new()
		lamp.name = "TestSky"
		lamp.light_color = Color(0.2, 0.3, 0.9)
		var nest := Node3D.new()
		nest.name = "Nest"
		lamp.add_child(nest)
		nest.add_child(world)
		return _pack(lamp)
	var sun := DirectionalLight3D.new()
	sun.name = "TestSky"
	sun.rotation_degrees = Vector3(-33.0, 71.0, 0.0)
	sun.light_color = Color(0.4, 0.5, 1.0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 77.0
	var fill := DirectionalLight3D.new()
	fill.name = "Fill"
	fill.rotation_degrees = Vector3(-20.0, -100.0, 0.0)
	fill.light_energy = 0.21
	var hill := MeshInstance3D.new()
	hill.name = "Hills"
	hill.mesh = BoxMesh.new()
	hill.mesh.size = Vector3(400.0, 90.0, 4.0)
	hill.position = Vector3(0.0, 60.0, -900.0)
	hill.material_override = StandardMaterial3D.new()
	hill.material_override.albedo_color = Color(0.7, 0.2, 0.1)
	for node: Node in [world, fill, hill]:
		sun.add_child(node)
	return _pack(sun)


## 뿌리와 Shared 숲의 그물과 물감 그대로, Own 제 그물과 재질, Dyed 숲의 그물에 제 재질, Worn 제 그물에 숲의 물감, Empty 그물이 빈 마디
func _pine() -> PackedScene:
	var root := MeshInstance3D.new()
	root.name = "TestPine"
	root.mesh = load(TREE)
	for name: String in ["Own", "Dyed", "Worn", "Shared", "Empty"]:
		var part := MeshInstance3D.new()
		part.name = name
		part.mesh = {"Own": BoxMesh.new(), "Worn": BoxMesh.new(), "Empty": null}.get(name, load(TREE))
		root.add_child(part)
	var blue := StandardMaterial3D.new()
	blue.albedo_color = Color(0.1, 0.2, 0.9)
	root.get_node(^"Own").set_surface_override_material(0, blue)
	root.get_node(^"Worn").set_surface_override_material(0, load(TREE).surface_get_material(0))
	var dye := ShaderMaterial.new()
	dye.shader = Shader.new()
	dye.shader.code = "shader_type spatial;\nuniform vec3 own = vec3(0.8, 0.1, 0.1);\nvoid fragment(){ ALBEDO = own; }\n"
	dye.set_shader_parameter("own", Vector3(0.3, 0.7, 0.2))
	for i in root.get_node(^"Dyed").mesh.get_surface_count():
		root.get_node(^"Dyed").set_surface_override_material(i, dye)
	return _pack(root)


func _pack(root: Node) -> PackedScene:
	for node: Node in root.find_children("*", "", true, false):
		node.owner = root
	var made := PackedScene.new()
	made.pack(root)
	root.free()
	return made
