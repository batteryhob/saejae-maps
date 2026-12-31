extends RefCounted
## 물의 그물 한 장. 가로로 같은 수의 점을 놓은 줄을 상류에서 하류로 차례로 잇는다.
##
## UV       물길: 가로(-1 왼쪽 … 1 오른쪽), 흐른 거리 m             낙수: 가로, 떨어진 몫의 제곱근
## UV2      물길: 수심 m, 유속 m/s(입술로 가는 목은 음수, 입술은 -3)   낙수: 반폭 m, 바닥까지 떨어지는 시간 s
## CUSTOM0  물길: 그쪽 물가까지의 반폭 m, 흰 물, 고인 물, 지울 몫      낙수: 가운데에서 오른쪽으로 m, 바위에 부딪힌 흰 물, 바위에서 뜬 거리 m, 입술에서 내려온 높이 m

const CUSTOM := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT

var points := PackedVector3Array()
var tex := PackedVector2Array()
var extra := PackedVector2Array()
var notes := PackedFloat32Array()
var indices := PackedInt32Array()


func point(p: Vector3, uv: Vector2, uv2: Vector2, note := Vector4.ZERO) -> void:
	points.append(p)
	tex.append(uv)
	extra.append(uv2)
	notes.append(note.x)
	notes.append(note.y)
	notes.append(note.z)
	notes.append(note.w)


## 방금 놓은 줄을 앞줄과 잇는다. 한 줄의 점은 bands + 1개다.
func row(bands: int) -> void:
	var first := points.size() - 2 * (bands + 1)
	for a: int in range(first, first + bands):
		var b := a + bands + 1
		indices.append_array(PackedInt32Array([a, b, b + 1, a, b + 1, a + 1]))


func emit(mesh: ArrayMesh, title: String) -> void:
	if indices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = tex
	arrays[Mesh.ARRAY_TEX_UV2] = extra
	arrays[Mesh.ARRAY_CUSTOM0] = notes
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, CUSTOM)
	mesh.surface_set_name(mesh.get_surface_count() - 1, title)
