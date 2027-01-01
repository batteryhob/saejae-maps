extends SceneTree
## K·L에 선 채 탄 나무의 배치 검사. 맵을 게임이 여는 그대로 열어 보고, 프로젝트의 파일은 고치지 않는다.
## 언제 돌리고 걸리면 무엇을 고치는지는 art/shared/season/dusk/snag.md에 있다.
##
## godot --headless --path . --fixed-fps 60 --script tools/woodland/audit/snags.gd -- kl /tmp/after [/tmp/before]
##   자리의 장부가 맞는지, 잘못 적은 장부를 잡는지, 골격의 겉모습만 바꿔도 배치가 그대로인지 본다.
##   배치를 /tmp/after에 적고, 이전 판에서 적은 배치를 함께 주면 견준다. 0 걸린 것 없음, 1 있음, 2 재지 못함
## godot --headless --path . --script tools/woodland/audit/snags.gd -- room oak_3
##   그 수형의 골격에서 잰 자리를 snag_room.json에 넣을 꼴로 찍는다

const Burn := preload("res://art/shared/season/dusk/burn.gd")
const Room := preload("res://art/shared/season/dusk/snag_room.gd")
const NAMES := {"living": "산 나무", "burnt": "탄 나무", "debris": "잔해", "embers": "잔불"}
const STUCK := 0.5 # 새로 세운 고사목의 가지가 이보다 깊이 땅에 박히면 비탈에 꽂혀 보인다(m)
const STALL := 900 # 맵 하나에 허용하는 시간(초)

var wrong := 0
var deadline := 0
var masks := [] # 바꿔 씌운 그물. 붙들고 있어야 다음 load()가 이것을 돌려준다


func _initialize() -> void:
	deadline = Time.get_ticks_msec() + STALL * 1000
	run.call_deferred()


## 스크립트가 깨지면 기다리던 신호가 오지 않는다. 그때도 실패로 끝낸다.
func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > deadline:
		push_error("SNAGS %d초 안에 끝나지 않았다" % STALL)
		quit(2)
	return false


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 1 and args[0] == "room":
		for form in args.slice(1):
			if not ResourceLoader.exists(near(form)):
				push_error("골격이 없다 " + near(form))
				quit(2)
				return
			print('  "%s": %s,' % [form, JSON.stringify(measure(form))])
		quit()
		return
	if args.size() not in [2, 3] or args[0].is_empty() or Array(args[0].split("")).any(func(k: String) -> bool: return k not in Burn.BLAZE) \
			or not args[1].is_absolute_path() or DirAccess.make_dir_recursive_absolute(args[1]) != OK:
		push_error("불탄 맵 글자와 결과 폴더의 절대 경로가 필요하다")
		quit(2)
		return
	book()
	if wrong: # 자리를 모르면 고사목이 서지 않으므로 배치를 볼 것이 없다
		print("SNAGS FAIL %d" % wrong)
		quit(1)
		return
	for k in args[0]:
		deadline = Time.get_ticks_msec() + STALL * 1000
		var host = await open(k)
		var now := table(host)
		var file := FileAccess.open(args[1].path_join(k + ".json"), FileAccess.WRITE)
		if not file or now.burnt.is_empty():
			push_error("%s의 배치를 적지 못했다" % k)
			quit(2)
			return
		var text := JSON.stringify(now, "", false, true)
		file.store_string(text)
		file.close()
		var ghosts := raised(k, host)
		print("SNAGS %s 산 나무 %d, 탄 나무 %d(새로 세운 것 %d), 잔해 %d, 잔불 %d" % [k, now.living.size(), now.burnt.size(), ghosts.size(), now.debris.size(), now.embers.size()])
		if args.size() == 3:
			var old = JSON.parse_string(FileAccess.get_file_as_string(args[2].path_join(k + ".json")))
			if not old is Dictionary:
				push_error("%s의 이전 배치를 읽지 못했다" % k)
				quit(2)
				return
			same(k, "이전 판", old, JSON.parse_string(text)) # Godot의 JSON은 소수의 끝자리를 그대로 되읽지 못한다. 둘 다 글에서 읽어 견준다
		fit(k, host, ghosts)
		var before := drawn(k, host)
		disguise()
		host = await open(k)
		same(k, "겉모습을 바꾼 판", now, table(host))
		var after := drawn(k, host)
		for name: String in before:
			if name.trim_prefix("snag_2_") in Burn.forms() and before[name] == after.get(name):
				fault("%s 바꾼 골격이 %s에 그려지지 않았다" % [k, name])
		for mesh: Mesh in masks: # 다음 맵은 파일의 골격으로 연다
			ResourceLoader.load(mesh.resource_path, "", ResourceLoader.CACHE_MODE_REPLACE)
		masks.clear()
	print("SNAGS %s" % ("FAIL %d" % wrong if wrong else "PASS"))
	quit(1 if wrong else 0)


func fault(line: String) -> void:
	wrong += 1
	print("  걸림 ", line)


func open(k: String):
	change_scene_to_file("res://maps/%s.tscn" % k)
	await scene_changed
	if not current_scene.snapshot().playable:
		await current_scene.playable
	for n in 5:
		await physics_frame
	return current_scene.piece("ground").get_node("Skin/SeasonStudy")


# ---- 자리의 장부 -----------------------------------------------------------------

## 장부가 맞는지 보고, 한 군데씩 망가뜨린 사본을 모두 잡는지도 본다.
func book() -> void:
	var forms := Burn.forms()
	var sheet = JSON.parse_string(FileAccess.get_file_as_string(Room.FILE))
	for line in Room.faults(sheet, forms):
		fault(line)
	for form in forms:
		for lod in 3:
			if not ResourceLoader.exists(near(form).replace("_0_", "_%d_" % lod)):
				fault("%s의 골격이 없다" % near(form).replace("_0_", "_%d_" % lod))
	if wrong:
		return
	var form := forms[0]
	var spoils := {
		"수형이 빠짐": func(rooms: Dictionary) -> void: rooms.erase(form),
		"쓰지 않는 수형이 남음": func(rooms: Dictionary) -> void: rooms["oak_99"] = rooms[form],
		"빈 수형": func(rooms: Dictionary) -> void: rooms[form] = [],
		"가지 끝이 없는 수형": func(rooms: Dictionary) -> void: rooms[form].fill(null),
		"방위가 모자람": func(rooms: Dictionary) -> void: rooms[form].pop_back(),
		"방위가 바뀜": func(rooms: Dictionary) -> void: rooms[form].reverse(),
		"방위가 없음": func(rooms: Dictionary) -> void: rooms[form][0] = [0.0, 2.0, 0.0],
		"방위가 반올림 오차에 묻힘": func(rooms: Dictionary) -> void: rooms[form][3] = [0.0, 2.0, Room.SLACK],
		"수가 모자람": func(rooms: Dictionary) -> void: rooms[form][3].pop_back(),
		"글자가 섞임": func(rooms: Dictionary) -> void: rooms[form][3][1] = "4.3",
		"셀 수 없는 값": func(rooms: Dictionary) -> void: rooms[form][3][1] = NAN,
		"줄기를 가지로 적음": func(rooms: Dictionary) -> void: rooms[form][3][1] = Room.WAIST - 0.01,
		"cm로 적음": func(rooms: Dictionary) -> void: rooms[form][3] = rooms[form][3].map(func(v: float) -> float: return 100.0 * v),
	}
	for name: String in spoils:
		var copy: Dictionary = sheet.duplicate(true)
		spoils[name].call(copy.rooms)
		if Room.faults(copy, forms).is_empty():
			fault("잘못 적은 장부를 놓쳤다: " + name)
	for broken in [null, [], {}, {"rooms": []}]:
		if Room.faults(broken, forms).is_empty():
			fault("읽을 수 없는 장부를 놓쳤다: %s" % [broken])
	print("SNAGS 자리의 장부 %d수형, 잘못 적은 장부 %d가지" % [forms.size(), spoils.size() + 4])


func near(form: String) -> String:
	return "res://art/shared/plants/%s_0_%s.res" % [form.get_slice("_", 0), form.get_slice("_", 1)]


## 근경 골격에서 줄기보다 높은 점
func limbs(form: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p: Vector3 in load(near(form)).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if p.y > Room.WAIST:
			out.append(p)
	return out


## 방위마다 고사목이 서는 가장 급한 비탈에 먼저 닿을 점. 모든 점을 보므로 점의 차례와 상관없다.
func measure(form: String) -> Array:
	var tips := []
	tips.resize(Room.WAYS)
	var most := PackedFloat32Array()
	most.resize(Room.WAYS)
	most.fill(-INF)
	for p in limbs(form):
		var way := posmod(floori(atan2(p.z, p.x) / TAU * Room.WAYS), Room.WAYS)
		var low: float = Burn.FIRM.snag * Vector2(p.x, p.z).length() - p.y
		if low > most[way]:
			most[way] = low
			tips[way] = [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)]
	return tips


# ---- 배치 -----------------------------------------------------------------------

## 갈래마다 [이름, 수 …]를 줄 세운 표. 그린 차례가 달라도 같은 배치면 같은 표다.
func table(host) -> Dictionary:
	var burn = host.dusk.burn
	var out := {}
	for part: Array in [["living", host.tree_rows], ["burnt", burn.snags], ["debris", burn.broken]]:
		out[part[0]] = []
		for cell: Dictionary in part[1].values():
			for key: String in cell:
				for t: Transform3D in cell[key]:
					out[part[0]].append([key, t.origin.x, t.origin.y, t.origin.z, t.basis.x.x, t.basis.x.y, t.basis.x.z,
						t.basis.y.x, t.basis.y.y, t.basis.y.z, t.basis.z.x, t.basis.z.y, t.basis.z.z])
	out["embers"] = burn.coals.spots.map(func(spot: Dictionary) -> Array:
		return [spot.kind, spot.at.x, spot.at.y, spot.at.z, spot.size, spot.heat, spot.along.x, spot.along.y])
	for rows: Array in out.values():
		rows.sort()
	return out


func same(k: String, than: String, old: Dictionary, now: Dictionary) -> void:
	var moved := false
	for what: String in NAMES:
		var gone: Array = old[what].filter(func(row: Array) -> bool: return row not in now[what])
		var come: Array = now[what].filter(func(row: Array) -> bool: return row not in old[what])
		if gone or come:
			moved = true
			fault("%s %s: %s과 다르다. 없어진 것 %d, 새로 생긴 것 %d" % [k, NAMES[what], than, gone.size(), come.size()])
			for pair: Array in [["-", gone], ["+", come]]:
				for row: Array in pair[1].slice(0, 6):
					print("    %s %s (%.2f, %.2f)" % [pair[0], row[0], row[1], row[3]])
	if not moved:
		print("SNAGS %s %s과 산 나무, 탄 나무, 잔해, 잔불의 모델, 자리, 방향이 모두 같다" % [k, than])


## 불이 지난 빈 비탈에 새로 세운 고사목 [수형, 자세]. 배치표의 나무가 제자리에서 탄 것은 뺀다.
func raised(k: String, host) -> Array:
	var sown := {}
	for row: Array in JSON.parse_string(FileAccess.get_file_as_string("res://art/%s/siting.json" % k)).trees:
		sown[host.layout.foot(Vector2(row[1], row[2]))] = true
	var out := []
	for cell: Dictionary in host.dusk.burn.snags.values():
		for key: String in cell:
			for t: Transform3D in cell[key]:
				if not sown.has(Vector2(t.origin.x, t.origin.z)):
					out.append(["%s_%s" % [key.get_slice("_", 0), key.get_slice("_", 2)], t])
	return out


## 지금 골격의 가지가 선 자리에서 비탈에 박히지 않는가. 골격이 장부의 자리보다 크게 자라면 여기서 걸린다.
func fit(k: String, host, ghosts: Array) -> void:
	var bodies := {}
	var worst := 0.0
	for ghost: Array in ghosts:
		var t: Transform3D = ghost[1]
		if not bodies.has(ghost[0]):
			bodies[ghost[0]] = limbs(ghost[0])
		var deep := 0.0
		for p: Vector3 in t * bodies[ghost[0]]:
			deep = maxf(deep, host.ground.height(p.x, p.z) - p.y)
		worst = maxf(worst, deep)
		if deep > STUCK:
			fault("%s %s의 가지가 땅에 %.2f m 박혔다 (%.2f, %.2f)" % [k, ghost[0], deep, t.origin.x, t.origin.z])
	print("SNAGS %s 새로 세운 고사목의 가지가 땅에 가장 깊이 박힌 만큼 %.2f m" % [k, worst])


# ---- 겉모습 ----------------------------------------------------------------------

## 먼 덩이로 그려진 탄 나무의 그물 이름 → 점의 수. 잎이 섞였거나 숯빛 셰이더가 아니면 걸린다.
func drawn(k: String, host: Node) -> Dictionary:
	var out := {}
	for view: MultiMeshInstance3D in host.find_children("*", "MultiMeshInstance3D", true, false):
		var name := str(view.get_meta(&"catalog", ""))
		if name.begins_with("snag_2_"):
			var mesh: ArrayMesh = view.multimesh.mesh
			out[name] = mesh.surface_get_array_len(0)
			if mesh.get_surface_count() != 1 or mesh.surface_get_material(0).shader != Burn.SNAG:
				fault("%s %s가 잎 없는 숯빛이 아니다" % [k, name])
	return out


## 고사목에 쓰는 골격을 게임이 읽는 자리에서 다른 겉모습으로 바꾼다. 잔가지를 쳐 내고 남은 점의 차례를 뒤집는다. 파일은 그대로다.
func disguise() -> void:
	for form in Burn.forms():
		for lod in 3:
			var old: ArrayMesh = load(near(form).replace("_0_", "_%d_" % lod))
			var mesh := ArrayMesh.new()
			for s in old.get_surface_count():
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, old.surface_get_arrays(s) if s else pruned(old.surface_get_arrays(0)))
				mesh.surface_set_material(s, old.surface_get_material(s))
			mesh.take_over_path(old.resource_path)
			masks.append(mesh)


func pruned(rows: Array) -> Array:
	var thick: PackedColorArray = rows[Mesh.ARRAY_COLOR] # G가 굵기다
	var sizes := Array(thick).map(func(c: Color) -> float: return c.g)
	sizes.sort()
	var thin: float = sizes[sizes.size() / 2]
	var order: PackedInt32Array = rows[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	var place := {} # 옛 번호 → 새 번호
	for i in range(0, order.size(), 3):
		if thick[order[i]].g > thin or thick[order[i + 1]].g > thin or thick[order[i + 2]].g > thin:
			for j in 3:
				kept.append(order[i + j])
				place[order[i + j]] = 0
	var old := place.keys()
	old.sort()
	old.reverse()
	for i in old.size():
		place[old[i]] = i
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = PackedVector3Array(old.map(func(i: int) -> Vector3: return rows[Mesh.ARRAY_VERTEX][i]))
	out[Mesh.ARRAY_NORMAL] = PackedVector3Array(old.map(func(i: int) -> Vector3: return rows[Mesh.ARRAY_NORMAL][i]))
	out[Mesh.ARRAY_TEX_UV] = PackedVector2Array(old.map(func(i: int) -> Vector2: return rows[Mesh.ARRAY_TEX_UV][i]))
	out[Mesh.ARRAY_COLOR] = PackedColorArray(old.map(func(i: int) -> Color: return thick[i]))
	out[Mesh.ARRAY_INDEX] = PackedInt32Array(Array(kept).map(func(i: int) -> int: return place[i]))
	return out
