extends RefCounted
## 먹선을 두를 큰 형태를 고른다. 산, 벼랑, 큰 바위, 줄기, 수관이며 풀, 꽃, 잔돌은 넣지 않는다.
## 같은 형태를 조금 크게 한 번 더 건다. 이 장은 붓을 댈 수 있는 자리만 알리고, 선은 그 안에서 뒤가 비는
## 가장자리에만 선다. 굵기는 sansu.gdshaderinc의 ss_brush(), 설 자리는 ss_meok()가 정한다.
## 그림에만 더한다. 지형, 충돌, 심은 자리와 수는 읽기만 한다.

const LAND := preload("res://art/shared/season/ink_land.gdshader")
const PAPER := preload("res://art/shared/hanji.png")
const LOW := [3, 6, 7]  # leaves.gdshader의 억새, 진달래, 고사리. 낮은 풀꽃이라 두르지 않는다
# 먹을 더 싣는 몫. x는 가까이, y는 멀리. 산맥과 암벽에만 싣는다. 지면은 멀어져 능선이 된 곳만 따르고, 여기 없는 바위와 굴은 그대로다.
const MORE := {"wall": Vector2(0.18, 0.18), "sky": Vector2(0.18, 0.18), "ground": Vector2(0.0, 0.18)}

var _lands := {}  # 조각의 종류 → 땅과 바위의 먹
var _pulls := {}  # 셰이더 → SS_BACK을 켠 먹 사본


## 땅과 바위의 선. kind는 조각의 종류이고 경계 밖의 산은 "sky"다. 벽과 바위 그물은 면마다 법선이 갈라져 있으므로 한 껍질로 잇는다.
## 한 장으로 그린 물체의 일부만 둘러야 하면 그 조각의 면을 outline에 준다.
func trace(surface: MeshInstance3D, kind: String, outline: Mesh = null) -> MeshInstance3D:
	var source := outline if outline else surface.mesh
	var line := MeshInstance3D.new()
	line.name = "Meok"
	line.mesh = source if kind in ["ground", "sky"] else _weld(source)
	line.material_override = _land(kind)
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.add_child(line)
	return line


## 나무와 돌의 선. 재질의 셰이더가 SS_BACK을 알면 같은 셰이더를 먹으로 돌려 다음 장으로 건다.
## 셰이더를 간 뒤 다시 부르면 그 셰이더로 새로 건다.
func back(mat: ShaderMaterial) -> ShaderMaterial:
	if mat.get_shader_parameter("species") in LOW or not mat.shader.code.contains("SS_BACK"):
		mat.next_pass = null
		return null
	if not _pulls.has(mat.shader):
		_pulls[mat.shader] = _pull(mat.shader)
	var ink := mat.next_pass as ShaderMaterial
	if ink == null:
		ink = ShaderMaterial.new()
		ink.render_priority = -4
		mat.next_pass = ink
	ink.shader = _pulls[mat.shader]
	for uniform in mat.shader.get_shader_uniform_list():
		var value = mat.get_shader_parameter(uniform.name)
		if value != null:
			ink.set_shader_parameter(uniform.name, value)
	return ink


func _land(kind: String) -> ShaderMaterial:
	if not _lands.has(kind):
		var ink := ShaderMaterial.new()
		ink.shader = LAND
		ink.set_shader_parameter("paper", PAPER)
		ink.set_shader_parameter("more", MORE.get(kind, Vector2.ZERO))
		ink.set_shader_parameter("boulder", kind == "boulder")
		ink.render_priority = -4
		_lands[kind] = ink
	return _lands[kind]


func _pull(source: Shader) -> Shader:
	var code := source.code.replace("shader_type spatial;", "shader_type spatial;\n#define SS_BACK")
	# 사본에는 경로가 없어 곁의 파일을 찾지 못한다. 짧은 경로를 온전히 적는다.
	var near := RegEx.create_from_string("#include \"(?!res://|/)([^\"]+)\"")
	code = near.sub(code, "#include \"" + source.resource_path.get_base_dir() + "/$1\"", true)
	var ink := Shader.new()
	ink.code = code
	return ink


# 같은 자리의 점을 하나로 묶고 둘레 면의 법선을 넓이대로 모은다. 그래야 모서리에서 선이 벌어지지 않는다.
static func _weld(source: Mesh) -> ArrayMesh:
	var spots := {}
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var order := PackedInt32Array()
	for s in source.get_surface_count():
		var rows := source.surface_get_arrays(s)
		var at: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
		var own := PackedInt32Array()
		own.resize(at.size())
		for i in at.size():
			var key := Vector3i((at[i] * 200.0).round())
			if not spots.has(key):
				spots[key] = points.size()
				points.append(at[i])
				normals.append(Vector3.ZERO)
			own[i] = spots[key]
		var index: PackedInt32Array = rows[Mesh.ARRAY_INDEX] if rows[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(at.size()))
		for i in range(0, index.size() - 2, 3):
			var a := own[index[i]]
			var b := own[index[i + 1]]
			var c := own[index[i + 2]]
			if a == b or b == c or c == a:
				continue
			order.append_array([a, b, c])
			var face := (points[c] - points[a]).cross(points[b] - points[a])
			normals[a] += face
			normals[b] += face
			normals[c] += face
	for i in normals.size():
		normals[i] = normals[i].normalized() if normals[i].length_squared() > 1e-12 else Vector3.UP
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
