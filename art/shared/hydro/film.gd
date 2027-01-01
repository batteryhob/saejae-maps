extends RefCounted
## 물의 그물 한 장. 가로로 점을 놓은 줄을 상류에서 하류로 차례로 잇는다.
##
## UV       물길: 가로(-1 왼쪽 … 1 오른쪽), 흐른 거리 m             낙수: 가로, 떨어진 몫의 제곱근
## UV2      물길: 수심 m, 유속 m/s                                  낙수: 반폭 m, 바닥까지 떨어지는 시간 s
## CUSTOM0  물길: 그쪽 물가까지의 반폭 m, 흰 물, 입술까지 진행한 몫, 지울 몫      낙수: 가운데에서 오른쪽으로 m, 바위에 부딪힌 흰 물, 내려온 높이 m, 입술에서 떨어진 거리 m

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
	join(points.size() - 2 * (bands + 1), bands)


## 방금 놓은 줄을 첫 꼭짓점이 first인 줄과 잇는다.
func join(first: int, bands: int) -> void:
	var next := points.size() - bands - 1
	for n: int in bands:
		var a := first + n
		var b := next + n
		indices.append_array(PackedInt32Array([a, b, b + 1, a, b + 1, a + 1]))


## 폭포로 넘기는 물은 강의 마지막 줄과 칸 수가 다르다. 그 줄을 다시 찍지 않고
## 두 줄 사이의 짧은 대각선을 따라 한 칸씩 삼각형을 놓는다.
func stitch(first: int, last: int, bands: int) -> void:
	var a := first
	var b := points.size() - bands - 1
	var end := points.size() - 1
	while a < last or b < end:
		indices.append(a)
		indices.append(b)
		if a < last and (b == end or points[a + 1].distance_squared_to(points[b]) < points[a].distance_squared_to(points[b + 1])):
			a += 1
			indices.append(a)
		else:
			b += 1
			indices.append(b)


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
