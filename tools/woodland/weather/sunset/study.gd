extends SceneTree
## 노을 지는 가을 채색 연구. 기본 게임과 분리된 일회용 시점이며 4스테이지의 색을 검토하는 데만 쓴다.
##
## 현행 C 지도를 그대로 불러와 메모리에서만 잎, 풀, 지면의 물감과 하늘, 햇빛을 갈고 실제 플레이어
## 카메라로 찍는다. 게임 파일은 읽기만 한다. 지형, 플레이어, HUD, 카메라는 건드리지 않는다. 나무와 풀의
## 좌표와 수량은 채색 전후의 장부를 시점마다 대조하고, 하나라도 다르면 실패로 끝낸다.
##
## 풀, 소나무, 줄기, 돌은 불러온 프로젝트의 셰이더를 읽어 빛만 해질녘으로 돌린다. 풀이 고쳐진
## 프로젝트를 --path에 주면 고쳐진 풀에 같은 노을이 든다. 셰이더는 이 파일과 같은 폴더에서 찾는다.
##
## godot -w --path <프로젝트> ... --script <이 파일> -- <이미 있는 출력 폴더> [c-s3 c-s2 c-s1]

# 기준 전망의 발좌표와 각도, 그때 카메라가 섰던 자리 (review/open_in/c.json, c.log)
const VIEWS := {
	"c-s2": [Vector3(16.292, 118.347, -415.22), -135.0, Vector3(12.45079, 120.70544, -419.06122)],
	"c-s3": [Vector3(26.728, 116.183, -337.55), 120.0, Vector3(31.43250, 118.54339, -340.26614)],
	"c-s1": [Vector3(64.954, 112.691, -273.736), -125.0, Vector3(60.50414, 115.05139, -276.85184)],
}
const PITCH := -9.0
const PLANTS := "res://art/shared/plants/"
const BROADLEAF := ["birch", "maple", "gold"]
# 단풍 메시의 수관은 C의 자작보다 넓다. 밑동은 두고 가지부터 자작의 폭으로 좁힌다.
const SLIM := {"maple": 0.76, "gold": 0.86}
# 게임의 새 풀에 거는 가을 색. 푸른 기만 조금 던다.
const TURF := Color(1.03, 0.98, 0.94)
# 해가 있는 쪽. 게임 그림의 해와 같은 방위 214.6도, 고도 17도. dusk.gdshaderinc의 DUSK_SUN과 같은 값이다.
# 이 높이에서 C-S3 풀밭은 여덟 할, C-S2는 네 할이 볕을 받아 금빛과 긴 그늘이 한 화면에 든다.
const SUN := Vector3(-0.5434, 0.2924, 0.7869)

var level
var grove
var home: String = get_script().resource_path.get_base_dir()
var evening := {} # 게임의 셰이더 → 해질녘 빛으로 돌린 사본


func _initialize() -> void:
	_run.call_deferred()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not DirAccess.dir_exists_absolute(args[0]):
		return _fail("-- 뒤에 이미 있는 출력 폴더의 절대 경로를 적는다")
	var picked: Array = Array(args.slice(1)) if args.size() > 1 else VIEWS.keys()
	RenderingServer.render_loop_enabled = false
	if change_scene_to_file("res://maps/c.tscn") != OK:
		return _fail("C 지도를 열 수 없다")
	await scene_changed
	level = current_scene
	if not level._open:
		await level.playable
	grove = level.piece("ground").get_node("Skin/SeasonStudy")
	for i in 235: # 제목이 걷힐 때까지
		await process_frame

	var ledger := {}
	for id: String in picked:
		await _stand(id)
		ledger[id] = _census()
	_turn()
	_sunset()
	for id: String in picked:
		await _stand(id)
		_relight()
		var cam: Camera3D = level.player.camera
		var census := _census()
		var drift := cam.global_position.distance_to(VIEWS[id][2])
		print("AUTUMN ", id, " camera ", cam.global_position, " drift ", snappedf(drift, 0.0001),
			" fov ", cam.fov, " pitch ", snappedf(rad_to_deg(cam.global_rotation.x), 0.01))
		print("AUTUMN ", id, " ledger ", census, " kept ", census == ledger[id])
		if cam != root.get_camera_3d() or drift > 0.02 or census != ledger[id]:
			return _fail("기준 전망과 어긋났다: " + id)
		RenderingServer.force_draw(false, 0.0)
		if root.get_texture().get_image().save_png(args[0].path_join(id + ".png")) != OK:
			return _fail("저장하지 못했다: " + id)
	quit()


func _stand(id: String) -> void:
	var player = level.player
	player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(VIEWS[id][1])), VIEWS[id][0]))
	player.camera.pitch = clampf(deg_to_rad(PITCH), player.camera.PITCH_DOWN, player.camera.PITCH_UP)
	for i in 72:
		await process_frame


# 종마다 심긴 수와 변환의 합. 낙엽수끼리는 수종만 바뀌므로 한 줄로 센다.
func _census() -> Dictionary:
	var sums := {}
	for view: MultiMeshInstance3D in grove.find_children("*", "MultiMeshInstance3D", true, false):
		var kind := String(view.get_meta(&"catalog", "")).get_slice("_", 0)
		if kind.is_empty():
			continue
		if kind in BROADLEAF:
			kind = "broadleaf"
		var row: Array = sums.get_or_add(kind, [0, 0])
		row[0] += view.multimesh.instance_count
		for i in view.multimesh.instance_count:
			row[1] += hash(view.multimesh.get_instance_transform(i))
	return sums


# ---- 해질녘 ------------------------------------------------------------------

# 하늘, 먼 산, 빛. 게임이 세운 노드를 그대로 쓰고 물감과 값만 메모리에서 바꾼다.
func _sunset() -> void:
	for node: Node in level.get_node("Sky").get_children():
		if node is WorldEnvironment:
			var air: Environment = node.environment
			air.sky.sky_material.shader = load(home.path_join("sky.gdshader"))
			# 아래 둘은 사람과 지물에만 닿는다. 그려진 산수는 제 셰이더가 공기와 그늘을 칠한다.
			air.ambient_light_color = Color(0.80, 0.71, 0.93)
			air.fog_light_color = Color(0.80, 0.62, 0.68)
		elif node is DirectionalLight3D and node.shadow_enabled:
			node.look_at_from_position(SUN, Vector3.ZERO)
			node.light_color = Color(1.0, 0.80, 0.56)
			node.shadow_normal_bias = 5.0 # 낮은 해가 비탈을 스치며 생기는 그림자 빗금을 누른다
		elif node is DirectionalLight3D:
			node.hide() # 반대쪽 보조광. 그림자 없이 모든 면에 볕을 더해 보랏빛 그늘을 걷어 낸다
	for ridge: MeshInstance3D in grove.get_node("DistantSpurs").get_children():
		ridge.material_override.shader = load(home.path_join("ranges.gdshader"))


# 지금 서 있는 식물과 돌의 셰이더를 빛만 돌린 사본으로 바꾼다. 묶음이 새로 불려 오므로 찍기 직전마다 부른다.
func _relight() -> void:
	for view: MultiMeshInstance3D in grove.find_children("*", "MultiMeshInstance3D", true, false):
		for i in view.multimesh.mesh.get_surface_count():
			var paint := view.multimesh.mesh.surface_get_material(i) as ShaderMaterial
			if paint == null or paint.shader.code.contains("dusk.gdshaderinc"):
				continue
			if not evening.has(paint.shader):
				evening[paint.shader] = _evening(paint.shader)
			paint.shader = evening[paint.shader]


# 셰이더의 글은 그대로 두고 산수 붓을 부르는 자리만 해질녘 두 파일로 돌린다. 풀 셰이더는 그 자리가
# 안쪽 파일에 있으므로 paper를 선언하는 물감 파일 바로 뒤에 먼저 부른다. 붓은 한 번만 불리게 되어 있다.
# 두 파일 사이의 빈 줄은 지우지 않는다. 전처리기가 거기서 앞 파일을 마무리해야 매크로가 되돌아가지 않는다.
func _evening(day: Shader) -> Shader:
	var ours := '#include "%s"\n\n#include "%s"' % [home.path_join("dusk.gdshaderinc"),
		home.path_join("dusk_swap.gdshaderinc")]
	if day.code.contains("crown.gdshaderinc"):
		ours = "#define DUSK_LEAF\n" + ours
	elif day.code.contains("meadow.gdshaderinc"):
		ours = "#define DUSK_TURF\n" + ours
	var brush := '#include "res://art/shared/season/sansu.gdshaderinc"'
	var paints := '#include "res://art/shared/shaders/paint.gdshaderinc"'
	var copy := Shader.new()
	if day.code.contains(brush):
		copy.code = day.code.replace(brush, ours)
	elif day.code.contains(paints):
		copy.code = day.code.replace(paints, paints + "\n" + ours)
	else:
		push_warning("한낮의 빛으로 남는 셰이더: " + day.resource_path)
		return day
	return copy


# ---- 물들이기 ----------------------------------------------------------------

func _turn() -> void:
	var stands := {"maple": [], "gold": []}
	_leaf_out(stands)
	var crown: Shader = load(home.path_join("crown.gdshader"))
	for species: String in SLIM:
		var paint: ShaderMaterial = grove._paint(load(PLANTS + species + ".tres"))
		paint.shader = crown
		paint.set_shader_parameter("gold", species == "gold")
		grove.ink.back(paint) # 수관의 모양이 바뀌었으니 먹선도 이 셰이더로 다시 건다
	_low_plants()
	var stone: ShaderMaterial = grove._paint(load("res://art/d/stone/stone.tres"))
	stone.set_shader_parameter("winter", false)
	stone.set_shader_parameter("autumn", true)
	var ground: Shader = load(home.path_join("ground.gdshader"))
	var litter := _litter(stands)
	for skin: ShaderMaterial in [grove.land, grove.cliff, grove.backdrop]:
		skin.shader = ground
		skin.set_shader_parameter("litter", litter)


# 어느 자리가 노랗게 드는가. 넓게 무리 짓고 가장자리에서만 섞인다.
func _is_gold(at: Vector3) -> bool:
	var colony := sin(0.052 * at.x + 0.059 * at.z + 5.97) + 0.7 * sin(0.096 * at.x + 0.059 * at.z + 1.26)
	var own := float(hash(Vector3i(at * 16.0) + Vector3i(72, 0, 0)) & 1023) / 1023.0 - 0.5
	return colony + 1.1 * own > 0.12


# C의 잎 진 자작 자리에 게임의 단풍과 황엽 메시를 세운다. 변환은 옮기지 않고 이름만 바꾼 뒤
# 게임의 거리별 묶음과 그림자 경로로 다시 제출한다.
func _leaf_out(stands: Dictionary) -> void:
	for species: String in SLIM:
		for lod in 3:
			for variant in 3:
				_slim("%s_%d_%d" % [species, lod, variant], SLIM[species])
	for id in grove.tree_rows:
		var rows: Dictionary = grove.tree_rows[id]
		for key: String in rows.keys():
			if key.get_slice("_", 0) != "birch":
				continue
			for t: Transform3D in rows[key]:
				var species := "gold" if _is_gold(t.origin) else "maple"
				rows.get_or_add("%s_0_%d" % [species, int(key.get_slice("_", 2)) % 3], []).append(t) # 좁힌 단풍은 0~2번뿐이다
				stands[species].append(t)
			rows.erase(key)

	var blocks := {}
	for id in grove.tree_rows:
		grove._tree_models(blocks.get_or_add(grove.StreamGrid.tree_block(id), {}), id, 2)
	for block in grove.tree_blocks:
		grove.tree_blocks[block].free()
	grove.tree_blocks.clear()
	for block in blocks:
		var batch := Node3D.new()
		grove.tree_blocks[block] = batch
		grove.add_child(batch)
		grove._submit(batch, blocks[block], false)
	for id in grove.forest.cells:
		grove.forest.cells[id].free()
	grove.forest.cells.clear()
	grove.forest._levels.clear()
	grove.forest._center = Vector2i.MAX
	grove.forest._sample = Vector2.INF
	grove.last = Vector2i(99999, 99999)


func _slim(key: String, width: float) -> void:
	var source: Mesh = grove._mesh(key)
	var mesh := ArrayMesh.new()
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in points.size():
			var squeeze := lerpf(1.0, width, smoothstep(0.7, 3.2, points[i].y))
			points[i] *= Vector3(squeeze, 1.0, squeeze)
		arrays[Mesh.ARRAY_VERTEX] = points
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(s, source.surface_get_material(s))
	grove.meshes[key] = mesh


# 풀은 게임의 물감에 tint만 걸고, 억새와 떨기는 연구용 물감으로 바꾼다.
func _low_plants() -> void:
	var straw: ShaderMaterial = grove._paint(load(PLANTS + "blade.tres")).duplicate()
	straw.shader = load(home.path_join("herbs.gdshader"))
	grove.paints["autumn"] = straw # 게임이 매 프레임 발자리를 넘겨주는 장부
	for role: String in ["grass", "silver", "azalea"]:
		for detail in 2:
			for variant in 3:
				var key := "%s_%d_%d" % [role, detail, variant]
				if not ResourceLoader.exists(PLANTS + key + ".res"):
					continue
				var mesh: Mesh = grove._mesh(key)
				if role == "silver":
					mesh.surface_set_material(0, straw)
				else:
					mesh.surface_get_material(0).set_shader_parameter("tint", TURF)
				if role == "azalea":
					grove.meshes[key] = _shrub(mesh, straw)
	for view: MultiMeshInstance3D in grove.find_children("*", "MultiMeshInstance3D", true, false):
		var key := String(view.get_meta(&"catalog", ""))
		if key.begins_with("azalea"):
			view.multimesh.mesh = grove.meshes[key]


# 철쭉 메시는 발치의 풀과 한 면으로 묶여 있다. 풀은 게임 물감에 남기고 떨기만 떼어 물들인다.
# 가을에는 꽃이 없으므로 꽃술(13)은 빼고, 꽃송이(12)의 갈래는 가지 끝에 돌려난 뾰족한 잎으로 여민다.
func _shrub(source: Mesh, leaf: ShaderMaterial) -> Mesh:
	var arrays := source.surface_get_arrays(0)
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var heart := Vector3.ZERO
	for i in at.size():
		if floori(uv[i].y) != 12:
			continue
		var side := uv[i].x
		var t := (fposmod(uv[i].y, 1.0) - 0.065) / 0.87
		if t < 0.2:
			heart = at[i]
		elif t < 0.45:
			at[i] = heart + (at[i] - heart) * 1.35
		elif side < 0.01:
			pass
		elif side < 0.1 or side > 0.9: # 갈래 사이의 골
			at[i] = heart + (at[i] - heart) * 0.5
		elif side < 0.5: # 갈래 끝의 두 점을 잎끝 하나로 모은다
			var tip := heart + ((at[i] + at[i + 1]) * 0.5 - heart) * 1.25
			var half := (at[i + 1] - at[i]) * 0.12
			at[i] = tip - half
			at[i + 1] = tip + half
	arrays[Mesh.ARRAY_VERTEX] = at

	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var parts := [PackedInt32Array(), PackedInt32Array()]
	for i in range(0, index.size(), 3):
		var role := floori(uv[index[i]].y)
		if role != 13:
			parts[mini(role, 1)].append_array(index.slice(i, i + 3))
	var mesh := ArrayMesh.new()
	for part in 2:
		if parts[part].is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = parts[part]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, source.surface_get_material(0) if part == 0 else leaf)
	return mesh


# 낙엽이 쌓이는 자리. 실제로 선 나무의 수관 밑에서 바람 부는 쪽으로 조금 밀린다. R 붉은 잎, G 노란 잎
func _litter(stands: Dictionary) -> ImageTexture:
	var bounds: Rect2 = grove.bounds
	var image := Image.create(int(bounds.size.x), int(bounds.size.y), false, Image.FORMAT_RG8)
	for species: String in stands:
		for t: Transform3D in stands[species]:
			var foot := Vector2(t.origin.x, t.origin.z) - bounds.position + Vector2(0.9, 0.43)
			var reach := 5.4 * t.basis.y.length()
			for z in range(maxi(0, floori(foot.y - reach)), mini(image.get_height(), ceili(foot.y + reach))):
				for x in range(maxi(0, floori(foot.x - reach)), mini(image.get_width(), ceili(foot.x + reach))):
					var heap := 1.0 - smoothstep(0.2 * reach, reach, foot.distance_to(Vector2(x + 0.5, z + 0.5)))
					var c := image.get_pixel(x, z)
					if species == "maple":
						c.r = maxf(c.r, heap)
					else:
						c.g = maxf(c.g, heap)
					image.set_pixel(x, z, c)
	return ImageTexture.create_from_image(image)
