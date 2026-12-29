extends RefCounted
## 3스테이지 비 오는 여름. 너럭여울에 날씨만 얹는 시험이며 study.gd가 맵이 다 선 뒤 한 번 부른다.
## 프로젝트 파일은 읽기만 한다. 실행 중인 재질, 하늘, 빛에만 얹고 저장하지 않는다.
## 지형, 판정, 인물, 카메라, HUD에는 손대지 않는다.
##
## 아트 기준
## 1. 흐린 낮이다. 그늘은 얕고 서늘하되 밤이나 잿빛으로 가라앉지 않는다.
## 2. 밝기는 폭포, 물안개, 흙길, 젖은 초지, 암벽 순이다. 폭포 양옆의 바위가 가장 깊다.
## 3. 서 있는 것은 젖으면 제 색이 짙어진다. 솔은 청록, 풀잎은 맑은 녹색, 줄기는 따뜻한 갈색이다.
## 4. 찬빛은 짧게만 쓴다. 바위 윗면, 벽을 타는 물줄기, 흙길에 누운 붓자국에만 하늘이 비친다.
## 5. 비는 가늘고 살짝 비스듬하다. 인물, 길, 폭포의 윤곽을 덮지 않는다.
## 6. 바닥은 짙어지지 않고 가라앉는다. 흙길은 옅은 황토가 비치는 회갈색, 잔디 바탕은 형광기 없는 중간 녹색이다.
##    둘 사이에 선을 긋지 않고 풀빛이 길 어깨부터 배어들게 한다. 빗방울 동그라미는 개울과 젖은 흙길에만 연다.
## 7. 폭포는 은백색이되 순백으로 비우지 않는다. 세로 결이 발치의 물안개까지 이어진다.
##
## 셰이더 사본을 두지 않는다. 재질이 지금 쓰는 코드를 읽어 햇빛을 셈하는 ss_direct() 뒤에 젖은 채색을 더한다.
## 그래서 풀의 모델이나 셰이더가 바뀐 프로젝트에서 다시 돌려도 바뀐 풀이 그대로 젖는다.

const PAPER := "res://art/shared/hanji.png"
# 셰이더 이름 → wet.gdshaderinc의 kind. 없는 이름은 땅과 벽으로 보고 색으로 가른다.
const KINDS := {
	"stone": 1, "mineral": 1, "leaves": 2, "grove": 2, "birch": 2,
	"herbs": 3, "reed": 3, "wood": 4, "birch_bark": 4, "weathered": 4,
}
# 빛을 받지 않는 재질은 fragment()의 끝에서 색만 바꾼다.
const FLAT := {
	"fall": "\n\tALBEDO=rn_fall(ALBEDO,UV,UV2,length(VERTEX));\n",
	"spray": "\n\tALBEDO=rn_silver(ALBEDO);\n",
	"ranges": "\n\tALBEDO=rn_far(ALBEDO);\n",
	"d_channel": """
	vec3 rn_at=(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz;
	ALBEDO=rn_river(ALBEDO,rn_at,dFdx(rn_at),dFdy(rn_at),length(VERTEX));
""",
}
const SOAK := """
	vec3 rn_at=(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz;
	vec3 rn_up=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz);
	vec3 rn_dark;
	vec3 rn_lit=rn_soak(%d,%s,rn_at,dFdx(rn_at),dFdy(rn_at),rn_up,INV_VIEW_MATRIX[3].xyz,rn_dark);
	EMISSION=rn_dark;
	%s=rn_direct(rn_lit,rn_dark);
"""

var stage: Node3D
var player: Node3D
var home := ""  # 이 시험의 폴더. 추가 셰이더는 모두 여기서 읽는다
var wash := ""  # 폭포의 자리와 젖은 채색
var foot := Vector3(-28.93, 49.8, -145.38)  # 아래 셋은 폭포 그물에서 다시 잰다
var across := Vector2(0.94174, -0.33634)
var half := 4.5
var brink := 121.0
var heights: ImageTexture
var field_map := Vector3.ZERO
var wet: Dictionary[Shader, Shader] = {}  # 원래 셰이더 → 젖은 셰이더. 손댈 것이 없으면 null
var rods: Array[ShaderMaterial] = []  # 인물 앞을 비워야 하는 비
var tally := {}


func start(tree: SceneTree, map: Node3D, folder: String) -> bool:
	stage = map
	player = map.player
	home = folder
	var paint := FileAccess.get_file_as_string(home.path_join("wet.gdshaderinc"))
	if paint.is_empty():
		return false
	_find_fall()
	_read_ground()
	wash = "\nconst vec3 RN_FOOT=vec3(%.3f,%.3f,%.3f);\nconst vec2 RN_ACROSS=vec2(%.5f,%.5f);\nconst float RN_HALF=%.3f;\nconst float RN_TOP=%.3f;\n%s\n" % [
			foot.x, foot.y, foot.z, across.x, across.y, half, brink, paint]
	for node in stage.find_children("*", "GeometryInstance3D", true, false):
		_dress(node)
	tree.node_added.connect(_dress)  # 걸으면서 새로 서는 구획도 젖는다
	_overcast()
	_pour()
	tree.process_frame.connect(_follow)
	_follow()
	print("RAIN soaked ", tally, " fall ", foot, " half ", half, " brink ", brink)
	return tally.has("pigment") and tally.has("fall")


func _follow() -> void:
	for ink in rods:
		ink.set_shader_parameter("traveller", player.global_position)


# 자리 재기 -----------------------------------------------------------------

func _find_fall() -> void:
	for node in stage.find_children("Yeoul", "MeshInstance3D", true, false):
		var mesh = node.mesh
		for i in mesh.get_surface_count():
			if mesh.surface_get_name(i) != "fall":
				continue
			var rows: Array = mesh.surface_get_arrays(i)
			var points: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
			var uv: PackedVector2Array = rows[Mesh.ARRAY_TEX_UV]
			var last := 0  # 첫 줄은 물길을 한 번 가로지른다
			while last < uv.size() - 1 and uv[last].x < 0.999:
				last += 1
			var span := points[last] - points[0]
			var low := INF
			var high := -INF
			for p in points:
				low = minf(low, p.y)
				high = maxf(high, p.y)
			var sum := Vector3.ZERO
			var count := 0
			for p in points:
				if p.y < low + 2.0:
					sum += p
					count += 1
			across = Vector2(span.x, span.z).normalized()
			half = 0.6 * Vector2(span.x, span.z).length()
			foot = Vector3(sum.x / count, low, sum.z / count)
			brink = high


func _read_ground() -> void:
	var land = stage.ground
	var size: Vector2i = land.size
	heights = ImageTexture.create_from_image(Image.create_from_data(
			size.x, size.y, false, Image.FORMAT_RF, land.heights.to_byte_array()))
	field_map = Vector3(land.origin.x, land.origin.y, 1.0 / land.cell)


# 재질 적시기 ---------------------------------------------------------------

func _dress(node: Node) -> void:
	if not node is GeometryInstance3D or player.is_ancestor_of(node):
		return
	_soak(node.material_override)
	var mesh: Mesh = null
	if node is MeshInstance3D:
		mesh = node.mesh
		for i in node.get_surface_override_material_count():
			_soak(node.get_surface_override_material(i))
	elif node is MultiMeshInstance3D and node.multimesh:
		mesh = node.multimesh.mesh
	if mesh:
		for i in mesh.get_surface_count():
			_soak(mesh.surface_get_material(i))


func _soak(material: Material) -> void:
	var ink := material as ShaderMaterial
	if ink == null or ink.shader == null or ink.shader.has_meta(&"rain"):
		return
	var source := ink.shader
	if not wet.has(source):
		wet[source] = _rewrite(source)
	if wet[source] == null:
		return
	var kept := {}
	for uniform in source.get_shader_uniform_list():
		var value = ink.get_shader_parameter(uniform.name)
		if value != null:
			kept[uniform.name] = value
	ink.shader = wet[source]
	for key in kept:
		ink.set_shader_parameter(key, kept[key])
	var title := source.resource_path.get_file().get_basename()
	tally[title] = tally.get(title, 0) + 1


## 원래 코드에 젖은 채색을 끼운 셰이더. 끼울 자리가 없으면 null이고 그 재질은 원래대로 둔다.
func _rewrite(source: Shader) -> Shader:
	var title := source.resource_path.get_file().get_basename()
	var code := _unfold(source.code, source.resource_path.get_base_dir())
	var light := RegEx.create_from_string("(\\w+)\\s*=\\s*ss_direct\\s*\\(\\s*(\\w+)\\s*,\\s*(\\w+)\\s*\\)\\s*;")
	var found := light.search(code)
	if found:
		code = code.insert(found.get_end(), SOAK % [KINDS.get(title, 0), found.get_string(2), found.get_string(1)])
	elif FLAT.has(title):
		var end := _fragment_end(code)
		if end < 0:
			return null
		code = code.insert(end, FLAT[title])
	else:
		return null
	# 길 지도를 가진 땅 재질만 바닥 붓질이 길의 자리를 읽는다.
	var mapped: bool = ["sampler2D site", "sampler2D wash_field", "vec4 path_bounds", "bool wall"].all(
			func(part: String) -> bool: return code.contains("uniform " + part))
	code = code.insert(_fragment_start(code), ("\n#define RN_PATHS" if mapped else "") + wash)
	var made := Shader.new()
	made.code = code
	made.set_meta(&"rain", true)
	return made


## 끼울 자리가 인클루드 안에 있을 수 있어 모두 펼친다. 주석은 괄호를 세는 데 걸리므로 뺀다.
func _unfold(code: String, folder: String) -> String:
	var out := PackedStringArray()
	for line in code.split("\n"):
		var bare := line.strip_edges()
		if bare.begins_with("#include"):
			var path := bare.get_slice("\"", 1)
			if path.is_relative_path():
				path = folder.path_join(path)
			out.append(_unfold((load(path) as ShaderInclude).code, path.get_base_dir()))
		else:
			out.append(line.get_slice("//", 0))
	return "\n".join(out)


func _fragment_start(code: String) -> int:
	return RegEx.create_from_string("void\\s+fragment\\s*\\(").search(code).get_start()


func _fragment_end(code: String) -> int:
	var depth := 0
	for i in range(code.find("{", _fragment_start(code)), code.length()):
		if code[i] == "{":
			depth += 1
		elif code[i] == "}":
			depth -= 1
			if depth == 0:
				return i
	return -1


# 하늘과 빛 -----------------------------------------------------------------

func _overcast() -> void:
	for node in stage.get_node("Sky").get_children():
		if node is WorldEnvironment:
			var air: Environment = node.environment
			var clouds := ShaderMaterial.new()
			clouds.shader = load(home.path_join("sky.gdshader"))
			clouds.set_shader_parameter("paper", load(PAPER))
			air.sky.sky_material = clouds
			air.fog_light_color = Color(0.80, 0.85, 0.875)
			air.ambient_light_color = Color(0.90, 0.95, 1.0)
			air.ambient_light_energy = 0.80
		elif node is DirectionalLight3D:
			# 해가 구름 뒤로 들었다. 방향과 그림자 설정은 두고 세기만 낮춘다.
			node.light_energy *= 0.58
			node.light_color = Color(0.93, 0.97, 1.0)


# 비, 튀는 물, 물안개 --------------------------------------------------------

func _pour() -> void:
	var rain := Node3D.new()
	rain.name = "Rain"
	stage.add_child(rain)
	rods.append(_sow(rain, "Near", "rain", 4, _scatter(4600, 11)))
	var veil := _sow(rain, "Veil", "rain", 3, _scatter(9000, 29))  # 깊이를 알리는 먼 비
	for row in [["box", Vector3(84, 56, 84)], ["lead", 30.0], ["span", Vector2(13, 52)],
			["exposure", 0.13], ["strength", 0.26], ["pixels", 1.0]]:
		veil.set_shader_parameter(row[0], row[1])
	rods.append(veil)
	_sow(rain, "Splash", "splash", 2, _scatter(520, 47))
	_sow(rain, "Mist", "mist", 1, _lay_mist(83))


## 자리는 상자 안의 0~1이다. 셰이더가 카메라 둘레에 편다.
func _scatter(count: int, key: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = key
	var out := []
	for i in count:
		out.append([Vector3(rng.randf(), rng.randf(), rng.randf()), Color(rng.randf(), rng.randf(), rng.randf(), 1.0)])
	return out


## 폭포가 떨어지는 자리에서 옆으로 넓게 눕히고, 몇 겹만 물줄기 곁에 세운다.
func _lay_mist(key: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = key
	var side := Vector3(across.x, 0.0, across.y)
	var out := Vector3(-across.y, 0.0, across.x)
	var rows := []
	for i in 40:
		var at := foot + side * clampf(rng.randfn(0.0, 13.0), -30.0, 30.0) + out * rng.randf_range(4.0, 17.0)
		at.y = foot.y + rng.randf_range(0.8, 4.6)
		rows.append([at, Color(rng.randf(), rng.randf_range(5.0, 11.0), rng.randf_range(1.7, 3.6), rng.randf_range(0.10, 0.18))])
	for i in 12:
		var at := foot + side * (half + rng.randf_range(0.5, 4.0)) * (1.0 if i % 2 else -1.0) + out * 3.5
		at.y = foot.y + rng.randf_range(6.0, 40.0)
		rows.append([at, Color(rng.randf(), rng.randf_range(2.5, 4.5), rng.randf_range(8.0, 14.0), rng.randf_range(0.07, 0.11))])
	return rows


func _sow(parent: Node3D, title: String, shader: String, order: int, rows: Array) -> ShaderMaterial:
	var ink := ShaderMaterial.new()
	ink.shader = load(home.path_join(shader + ".gdshader"))
	ink.render_priority = order
	ink.set_shader_parameter("paper", load(PAPER))
	ink.set_shader_parameter("field", heights)
	ink.set_shader_parameter("field_map", field_map)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 2, 1, 3])
	var card := ArrayMesh.new()
	card.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = card
	many.instance_count = rows.size()
	for i in rows.size():
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, rows[i][0]))
		many.set_instance_custom_data(i, rows[i][1])

	var drawn := MultiMeshInstance3D.new()
	drawn.name = title
	drawn.multimesh = many
	drawn.material_override = ink
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drawn.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)  # 꼭짓점은 셰이더가 놓는다
	parent.add_child(drawn)
	return ink
