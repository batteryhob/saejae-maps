extends SceneTree
## 실제 맵을 열어 낮은 식생을 한 포기씩 적는다. 맵, 그림, 저장은 읽기만 한다. census.py가 부르고 읽는다.
##
## 화면은 그리지 않고, 게임이 타일을 세우는 함수를 그대로 불러 만들어진 노드의 버퍼를 읽는다.
## 렌더러는 있어야 한다. 헤드리스의 빈 렌더러는 MultiMesh에 넣은 자세를 돌려주지 않는다.
##
## <맵>.rows  노드마다 [그물, 출처, 타일 x, 타일 z, 포기 수, 한 포기의 float 수], 노드의 자세 12, 버퍼. 모두 4바이트다
##            출처가 SCENE이거나 그보다 크면 타일 x 자리에 노드가 있던 곳의 번호를 적는다
## <맵>.land  타일마다 2 m 칸 25개의 [표시, 비탈(도), 가장 가까운 길의 번호, 그 길 가장자리까지의 거리]
## <맵>.heights  지면의 높이 격자
## <맵>.json  번호가 가리키는 그물, 곳, 길과 맵의 크기, 타일, 식생 표가 없는 그림의 목록

const Land := preload("res://src/geo/land.gd")
const TILE := 10
const CELL := 2.0
const STRAY := 6.0  # 걷는 땅에서 이만큼 벗어난 자리까지 사람이 있을 수 있다고 본다. 등반, 점프, 미끄러짐
const VISITS := 3  # 실제로 걸어 들어간 화면과 견주는 관찰 지점의 수
const STALL := 900  # 맵 하나에 허용하는 시간(초)
# 출처. SCENE보다 큰 수는 관찰 지점이다
const NEAR := 0
const FAR := 1
const SCENE := 2
# 땅의 표시. 앞의 아홉은 land.gd가 풀을 막는 까닭이고, HELD와 TROD는 아트가 비운 자리와 길 가운데다. census.py와 같다
const BARS := ["edge", "slope", "path", "water", "arena", "prop", "solid", "brink"]
const HELD := 1 << 12
const TROD := 1 << 13
const WALK := 1 << 14  # 길에서 걸어서 이어지는 땅

var meshes := {}
var mesh_rows := []
var places := {}
var others := {}
var rows: FileAccess
var skin: Node
var deadline := 0


func _initialize() -> void:
	deadline = Time.get_ticks_msec() + STALL * 1000
	run.call_deferred()


## 스크립트가 깨지면 기다리던 신호가 오지 않는다. 그때도 실패로 끝낸다.
func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > deadline:
		push_error("CENSUS %d초 안에 끝나지 않았다" % STALL)
		quit(3)
	return false


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or DisplayServer.get_name() == "headless":
		push_error("CENSUS 맵 하나와 결과 폴더, 그리고 렌더러가 필요하다")
		quit(2)
		return
	var id := args[0]
	var began := Time.get_ticks_msec()
	if change_scene_to_file("res://maps/%s.tscn" % id) != OK:
		quit(2)
		return
	await scene_changed
	var stage = current_scene
	if not stage.snapshot().playable:
		await stage.playable
	skin = stage.piece("ground").get_node_or_null("Skin")
	var layer: Node = skin.get_node_or_null("Dressing" if id == "d" else "SeasonStudy") if skin else null
	if not layer:
		push_error("CENSUS %s: 지면 그림이 없다" % id)
		quit(1)
		return
	while not (layer.active_style == "light" if id == "d" else layer.built):
		await process_frame
	for n in 3:
		await physics_frame
	layer.set_process(false)
	_canopy(layer, args[1].path_join(id + "-canopy.json"))
	var opened := Time.get_ticks_msec()

	rows = FileAccess.open(args[1].path_join(id + ".rows"), FileAccess.WRITE)
	harvest(stage, SCENE)
	var land: RefCounted = Land.of(stage)
	var reach := window(stage, land)
	for cell: Vector2i in reach:
		if reach[cell] < 3:
			build(layer, id, cell, NEAR)
		build(layer, id, cell, FAR)
	var visits := await visit(stage, layer)
	rows.close()
	var counted := Time.get_ticks_msec()

	var near := reach.keys().filter(func(cell: Vector2i) -> bool: return reach[cell] < 3)
	var bounds: Rect2 = stage.data.bounds
	var roads := survey(args[1].path_join(id + ".land"), layer, id, bounds, land, near)
	var ground = stage.ground
	var heights := FileAccess.open(args[1].path_join(id + ".heights"), FileAccess.WRITE)
	heights.store_buffer(ground.heights.to_byte_array())
	heights.close()
	var meta := FileAccess.open(args[1].path_join(id + ".json"), FileAccess.WRITE)
	meta.store_string(JSON.stringify({
		"map": id, "title": stage.data.title, "season": skin.get_meta("saejae_season", ""),
		"bounds": [bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y],
		"grid": [ground.origin.x, ground.origin.y, ground.cell, ground.size.x, ground.size.y],
		"edge_changes": edge_changes(layer, id, reach),
		"meshes": mesh_rows, "places": places.keys(), "roads": roads, "others": others.values(), "visits": visits,
		"tiles": near.map(func(cell: Vector2i) -> Array: return [cell.x, cell.y]), "ring": reach.size() - near.size(),
		"ms": {"open": opened - began, "tiles": counted - opened, "land": Time.get_ticks_msec() - counted},
	}))
	meta.close()
	print("CENSUS %s 타일 %d, 열기 %.1f초, 타일 %.1f초, 땅 %.1f초" % [id, near.size(),
			(opened - began) / 1000.0, (counted - opened) / 1000.0, (Time.get_ticks_msec() - counted) / 1000.0])
	quit()


## 사람이 갈 수 있는 자리에서 불려 나오는 타일. 값은 가장 가까운 가운데 타일까지의 칸 수이고, 3이면 바깥 고리에서만 보인다.
func window(stage, land) -> Dictionary:
	var spots := {}
	var ground = stage.ground
	var wide: int = ground.size.x - 1
	for n: int in land._state.size():
		if land._state[n] == 1:
			spots[Vector2i(((ground.origin + Vector2(n % wide + 0.5, n / wide + 0.5) * ground.cell) / CELL).floor())] = true
	for link: Dictionary in stage.data.links:
		for n: int in 33:
			var at: Vector3 = link.from.lerp(link.to, n / 32.0)
			spots[Vector2i((Vector2(at.x, at.z) / CELL).floor())] = true
	var middle := {}
	for spot: Vector2i in spots:
		for z: float in [-STRAY, 0.0, STRAY]:
			for x: float in [-STRAY, 0.0, STRAY]:
				middle[Vector2i((((Vector2(spot) + Vector2.ONE * 0.5) * CELL + Vector2(x, z)) / TILE).floor())] = true
	var out := {}
	var bounds: Rect2 = stage.data.bounds
	for cell: Vector2i in middle:
		for z: int in range(-3, 4):
			for x: int in range(-3, 4):
				var tile := cell + Vector2i(x, z)
				if bounds.intersects(Rect2(Vector2(tile * TILE), Vector2.ONE * TILE)):
					out[tile] = mini(out.get(tile, 3), maxi(absi(x), absi(z)))
	return out


## 원장 행마다 동일한 그루만 독립적으로 솎아 본다. 실제 노드와 섞지 않고 사유와 옮긴 좌표만 남긴다.
## 게임이 후보를 아예 불러오지 못한 경우도 검출하도록 companions.clumps 대신 원장을 직접 읽는다.
func edge_changes(layer, id: String, reach: Dictionary) -> Dictionary:
	var changes := {}
	var path := "res://art/shared/edge/%s.json" % id
	var ledger: Array = JSON.parse_string(FileAccess.get_file_as_string(path)).herbs
	var burn = layer.dusk.burn if id != "d" and layer.dusk else null
	for index in ledger.size():
		var row: Array = ledger[index]
		var at := Vector3(row[1], row[2], row[3])
		var cell := Vector2i((Vector2(at.x, at.z) / TILE).floor())
		if reach.get(cell, 3) >= 3:
			continue
		var key: String = row[0]
		var pose := Transform3D(Basis(Vector3.UP, row[5]).scaled(Vector3.ONE * row[4]), at)
		var sample := {key: [pose]}
		if burn:
			burn.graze(sample, {}, {})
			if sample.is_empty():
				changes[index] = {"reason": "burn"}
				continue
		layer.clearance.meadow(sample, {})
		if sample.is_empty():
			changes[index] = {"reason": "clearance"}
			continue
		var moved: Vector3 = sample[key][0].origin
		var tile := Rect2(Vector2(cell * TILE), Vector2.ONE * TILE)
		# Footprint.clear와 같은 순서로 호출해 어느 조각에서 뺐는지 기록한다.
		for owner: Node in layer.footprint._floors:
			owner.clear_floor_plants(sample, {}, {}, tile)
			if sample.is_empty():
				changes[index] = {"reason": "footprint", "owner": str(current_scene.get_path_to(owner))}
				break
		if not sample.is_empty() and moved != at:
			changes[index] = {"reason": "moved", "target": [moved.x, moved.y, moved.z]}
	return changes


## 게임이 타일 하나를 세우는 것과 같은 부름. 두 숲은 이 함수 말고는 낮은 풀을 타일로 세우지 않는다. visit()가 확인한다.
func build(layer, id: String, cell: Vector2i, tier: int) -> void:
	var batch: Node = layer.tile(cell, Vector2(cell * TILE), tier, true) if id == "d" else layer._meadow(cell, tier == FAR)
	harvest(batch, tier, cell)
	batch.free()


## 걸어 들어간 사람에게 실제로 서는 것. 사람을 관찰 지점에 세우고 게임을 두 프레임 돌린다.
func visit(stage, layer) -> Array:
	var out := []
	var beats: Array = stage.data.beats
	var count := mini(VISITS, beats.size())
	for n: int in count:
		var beat: Dictionary = beats[(2 * n + 1) * beats.size() / (2 * count)]
		stage.player.global_position = beat.pos
		layer._process(0.0)
		for wait in 2:
			await process_frame
		harvest(stage, SCENE + 1 + n)
		out.append([beat.id, beat.pos.x, beat.pos.z])
	return out


func harvest(host: Node, source: int, cell := Vector2i.ZERO) -> void:
	for view: MultiMeshInstance3D in host.find_children("*", "MultiMeshInstance3D", true, false):
		var crowd := view.multimesh
		if not crowd or not crowd.mesh or crowd.instance_count == 0:
			continue
		if not view.has_meta(&"catalog"):
			other(view, crowd.instance_count, crowd.mesh.get_aabb().size.y, source)
			continue
		var data := crowd.buffer
		put(view, crowd.mesh, source, cell, crowd.instance_count, data)
	if source < SCENE:
		return
	for view: GeometryInstance3D in host.find_children("*", "GeometryInstance3D", true, false):
		if view is MeshInstance3D and view.mesh and view.has_meta(&"catalog"):
			put(view, view.mesh, source, cell, 1, PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0]))
		elif not view is MultiMeshInstance3D and (view is GPUParticles3D or view is CPUParticles3D or skin.is_ancestor_of(view)):
			other(view, 1, view.get_aabb().size.y, source)


func put(view: Node3D, mesh: Mesh, source: int, cell: Vector2i, count: int, data: PackedFloat32Array) -> void:
	if source >= SCENE:
		var where := place(view)
		if not places.has(where):
			places[where] = places.size()
		cell = Vector2i(places[where], 0)
	for value: int in [known(view.get_meta(&"catalog"), mesh), source, cell.x, cell.y, count, data.size() / count]:
		rows.store_32(value)
	var pose := view.global_transform
	rows.store_buffer(PackedVector3Array([pose.basis.x, pose.basis.y, pose.basis.z, pose.origin]).to_byte_array())
	rows.store_buffer(data.to_byte_array())


## 그물의 이름, 키와 폭(m), 잎의 넓이(㎡). 넓이는 삼각형을 더한 값이다. 나무는 재지 않는다.
func known(key: String, mesh: Mesh) -> int:
	if not meshes.has(mesh):
		var area := 0.0
		var box := mesh.get_aabb()
		var tall := box.end.y
		for n: int in (mesh.get_surface_count() if tall < 3.0 else 0):
			var arrays := mesh.surface_get_arrays(n)
			var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var order = arrays[Mesh.ARRAY_INDEX]
			var size: int = order.size() if order else at.size()
			for i: int in range(0, size, 3):
				var a := at[order[i] if order else i]
				area += (at[order[i + 1] if order else i + 1] - a).cross(at[order[i + 2] if order else i + 2] - a).length() * 0.5
		meshes[mesh] = mesh_rows.size()
		mesh_rows.append({"key": key, "tall": tall, "wide": maxf(box.size.x, box.size.z), "area": area})
	return meshes[mesh]


## 식생 표가 없는 그림. 식생이 섞였는지는 census.py가 가린다.
func other(view: GeometryInstance3D, count: int, tall: float, source: int) -> void:
	var mat := view.material_override
	if not mat and view is MultiMeshInstance3D and view.multimesh.mesh.get_surface_count():
		mat = view.multimesh.mesh.surface_get_material(0)
	var paint: String = mat.shader.resource_path if mat is ShaderMaterial and mat.shader else ""
	var where := place(view)
	# 성황당의 받침돌은 원본 그물과 부착 위치, 이름, 네 기둥 수가 모두 맞을 때만 별도로 기록한다.
	var pad: bool = view is MultiMeshInstance3D and view.name == &"Pads" and count == 4 \
			and view.multimesh.mesh.resource_path == "res://art/d/stone/bedrock_0.res" \
			and where.begins_with("Pieces/ground/Skin/Shrines/") and paint.ends_with("/art/d/stone/stone.gdshader")
	var tag := "%s|%s|%s|%s" % [view.get_class(), where, paint, pad]
	if not others.has(tag):
		others[tag] = {"class": view.get_class(), "where": where, "shader": paint, "shrine_pads": pad, "tall": 0.0, "nodes": 0, "most": 0}
	others[tag].tall = maxf(others[tag].tall, tall)
	others[tag].nodes += 1
	others[tag].most = maxi(others[tag].most, count)


## 맵 밑의 자리. 번호가 붙은 이름은 하나로 묶는다. 타일마다 같은 그림이 되풀이된다.
func place(view: Node) -> String:
	var path := str(current_scene.get_path_to(view))
	return path.get_slice("@", 0).trim_suffix("/") if path.contains("@") else path.get_base_dir()


## 타일마다 2 m 칸으로 나눈 땅. 심어도 되는지는 게임의 land.gd에, 아트가 비웠는지는 풀을 심는 바로 그 지도에 묻는다.
func survey(path: String, layer, id: String, bounds: Rect2, land, tiles: Array) -> Array:
	var roads := {"": 0}
	var out := FileAccess.open(path, FileAccess.WRITE)
	for tile: Vector2i in tiles:
		for n: int in 25:
			var p := Vector2(tile * TILE) + Vector2(n % 5 + 0.5, n / 5 + 0.5) * CELL
			var slope := rad_to_deg(acos(land.normal(p.x, p.y).y))
			var bits := 0
			var road := ""
			var gap := 99.0
			if slope > Land.STEEP.low:
				bits = 1 << BARS.find("slope")
			else:
				var here: Dictionary = land.at(p.x, p.y)
				for bar: String in land._bars(p, here, "low", Land.SIZE.low, false):
					bits |= 1 << BARS.find(bar)
				bits |= kept(layer, id, bounds, p) | (WALK if here.area & Land.WALK else 0)
				road = here.path
				gap = minf(here.edge, gap)
			if not roads.has(road):
				roads[road] = roads.size()
			out.store_32(bits)
			out.store_float(slope)
			out.store_32(roads[road])
			out.store_float(gap)
	out.close()
	return roads.keys()


func kept(layer, id: String, bounds: Rect2, p: Vector2) -> int:
	if not bounds.has_point(p):
		return 0
	if id == "d":
		var eco: Color = layer.at(layer.habitat, p)
		return (TROD if layer.path_dist(p) < 0.86 else 0) | (HELD if eco.g < 0.5 or eco.a < 0.069 else 0)
	var mark: Color = layer._reserve_cell(p)
	return (TROD if mark.r > 0.57 else 0) | (HELD if mark.b > 0.5 or mark.a > 0.83 else 0)


## 멀리 보이는 수관과 가까운 수관은 같은 뿌리를 공유한다. 실제 맵의 교체가 끝난 뒤 한 번만 센다.
## K·L에서 재로 변한 나무는 산 나무 장부에서 빠진다. 잘린 줄기와 통나무는 별도 검사한다.
func _canopy(layer: Node, path: String) -> void:
	var trees := []
	var heights := {}
	for table: Dictionary in layer.tree_rows.values():
		for key: String in table:
			var kind := key.get_slice("_", 0)
			var model := kind + "_0_" + key.get_slice("_", 2)
			if not heights.has(model):
				var folder := "res://art/d/birch/" if kind == "birch" else "res://art/shared/plants/"
				var mesh: Mesh = load(folder + model + ".res")
				heights[model] = mesh.get_aabb().end.y
			for pose: Transform3D in table[key]:
				trees.append([model, pose.origin.x, pose.origin.z, pose.basis.y.y])
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.store_string(JSON.stringify({"heights":heights, "trees":trees}))
	out.close()
