extends RefCounted
## 낙수가 물에 드는 자리에서 부푸는 흰 포말. 원화의 폭포 발치처럼 낮고 둥근 덩이를 물줄기보다 조금 넓게 겹쳐 놓는다. 아랫자락이 수면 앞으로
## 내려와, 낙수와 소가 가로금 하나로 잘리지 않는다. 여기서는 자리와 크기만 놓고 부풀고 꺼지는 때와 붓은 surf.gdshader가 맡는다.
## 자리는 drop.gd가 잰 때리는 줄에서, 크기는 낙차에서 온다. 바위를 세우거나 지형, 충돌, 판정, 카메라를 건드리지 않는다.
##
## UV       장의 귀(-1..1)
## UV2      반너비와 반높이(m)
## CUSTOM0  한살이 동안 밀리는 길(x, z), 한살이(s), 제비

const SHADER := preload("res://art/shared/hydro/surf.gdshader")
const CORNERS: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
const WIDE := 1.32  # 물줄기의 반폭보다 더 나가는 배수
# 뒤에서 앞으로 세 줄. 때리는 줄에서 나온 거리(덩이의 높이에 곱한다), 높이, 너비
const ROWS: Array[Vector3] = [Vector3(0.05, 1.0, 1.0), Vector3(0.55, 0.72, 1.1), Vector3(1.15, 0.46, 1.25)]

var _points := PackedVector3Array()
var _tex := PackedVector2Array()
var _extra := PackedVector2Array()
var _notes := PackedFloat32Array()
var _indices := PackedInt32Array()


## 폭포 하나. landing은 drop.gd의 hang()이 준 [foot 가운데, side 오른쪽, out 나가는 쪽, half 반폭, spread 앞뒤로 퍼진 반경]이다.
func heap(drop: float, landing: Dictionary, salt: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	var tall := clampf(0.27 * sqrt(drop), 0.36, 2.6)
	var half: float = landing["half"]
	var side: Vector3 = landing["side"]
	var out: Vector3 = landing["out"]
	for row: Vector3 in ROWS:
		var size := Vector2(0.62 * tall * row.z, 0.50 * tall * row.y)
		var count := maxi(3, ceili(2.0 * WIDE * half / (0.80 * size.x)))
		for k: int in count:
			var s := (lerpf(-1.0, 1.0, (k + rng.randf()) / count)) * WIDE
			var low := 1.0 - 0.55 * smoothstep(0.75, WIDE, absf(s))  # 물줄기를 벗어나며 낮아진다
			var p: Vector3 = landing["foot"] + side * half * s
			p += out * (landing["spread"] * row.y + tall * (row.x + rng.randf_range(0.0, 0.45)))
			var path := side * s * rng.randf_range(0.05, 0.35) * tall + out * rng.randf_range(0.10, 0.45) * tall
			_card(p, size * rng.randf_range(0.78, 1.22) * Vector2(1.0, low), Vector2(path.x, path.z), lerpf(1.3, 3.0, smoothstep(0.4, 2.4, tall)) * rng.randf_range(0.8, 1.3), rng.randf())


func _card(p: Vector3, size: Vector2, path: Vector2, life: float, lot: float) -> void:
	var n := _points.size()
	for corner: Vector2 in CORNERS:
		_points.append(p)
		_tex.append(corner)
		_extra.append(size)
		_notes.append_array(PackedFloat32Array([path.x, path.y, life, lot]))
	_indices.append_array(PackedInt32Array([n, n + 2, n + 3, n, n + 3, n + 1]))


func emit(mesh: ArrayMesh) -> void:
	if _indices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_TEX_UV] = _tex
	arrays[Mesh.ARRAY_TEX_UV2] = _extra
	arrays[Mesh.ARRAY_CUSTOM0] = _notes
	arrays[Mesh.ARRAY_INDEX] = _indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_name(mesh.get_surface_count() - 1, "surf")
