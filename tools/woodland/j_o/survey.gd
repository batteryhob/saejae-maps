extends "../placement/runtime/survey.gd"
## 공통 표본기에 해질녘의 수관만 더한다. 단풍과 황엽은 dusk/crown.gdshader가 잎 뭉치를 안팎으로 밀어낸다.
## 나머지 재질은 turn.gd의 사본까지 파일 이름이 한낮과 같아 solve.cpp가 알아본다. 모르는 재질이면 멈춘다.
const LEAVES := preload("res://art/d/looks/light/leaves.gdshader")
const KNOWN: Array[String] = ["leaves.gdshader", "grove.gdshader", "birch.gdshader", "birch_bark.gdshader", "wood.gdshader", "weathered.gdshader"]
const RUFFLE := .42  # dusk/crown.gdshader의 vertex()가 잎을 미는 가장 먼 거리(모델 단위)
var proxies := {}


func survey_instance(key: String, mesh: Mesh, pose: Transform3D, data: Color, stone: bool, crest := false, locked := false):
	# groves 표가 벽 윗면으로 올린 소나무는 발밑의 벽이 받친다.
	var perched: bool = not stone and pose.origin.y > current_scene.ground.height(pose.origin.x, pose.origin.z) + 1.2
	super(key, mesh if stone or not out else _daylight(mesh), pose, data, stone, crest or perched, locked)


## 올린 소나무가 세 거리 단계 모두에서 그 자리에 서는가. 공통 검사는 벽 윗면 표시가 선 줄을 세지 않는다.
func check_moves(layout) -> bool:
	var seen := {}
	for row in rows:
		if not row[4] and not row[6]:
			seen[row[2].origin] = seen.get(row[2].origin, 0) | (1 << int(row[0].get_slice("_", 1)))
	for dest: Vector3 in layout.moves.values():
		if seen.get(dest, 0) != 7:
			push_error("Missing LOD for grove target " + str(dest))
			return false
	print("RELOCATED ", layout.moves.size(), " verified at all three LODs")
	return true


## 검사기가 아는 이름의 재질을 입힌 사본. 접지 음영은 원래 크기로 굽도록 상자를 그대로 둔다.
func _daylight(mesh: Mesh) -> Mesh:
	if proxies.has(mesh):
		return proxies[mesh]
	var proxy := ArrayMesh.new()
	var changed := false
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as ShaderMaterial
		var arrays := mesh.surface_get_arrays(i)
		var shader := mat.shader
		if shader.resource_path.ends_with("/dusk/crown.gdshader"):
			changed = true
			shader = LEAVES
			proxy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _ruffled(arrays))
			proxy.surface_set_material(proxy.get_surface_count() - 1, _paint(shader))
		elif not shader.resource_path.get_file() in KNOWN:
			push_error("Unknown tree material on " + str(mat.resource_path) + " " + shader.resource_path)
			quit(7)
			return mesh
		proxy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		proxy.surface_set_material(proxy.get_surface_count() - 1, _paint(shader))
	proxy.custom_aabb = mesh.get_aabb()
	proxies[mesh] = proxy if changed else mesh
	return proxies[mesh]


func _paint(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


## 잎 뭉치가 가장 멀리 나온 모양. 안쪽 모양은 원래 면이 함께 맡는다.
func _ruffled(arrays: Array) -> Array:
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in at.size():
		var v := at[i]
		at[i] = v + (Vector3(v.x, .4 * (v.y - 4.6), v.z) + Vector3.ONE * .001).normalized() * RUFFLE
	var out := arrays.duplicate()
	out[Mesh.ARRAY_VERTEX] = at
	return out
