extends RefCounted
## 낙수가 물에 드는 자리에서 튀는 흰 물. 낮고 짧은 갈필 자국을 때리는 줄을 따라 앞뒤 세 줄로 놓는다. 아랫자락이 수면 앞으로 내려와, 낙수와
## 소가 가로금 하나로 잘리지 않는다. 여기서는 자리와 크기만 놓고 일고 꺼지는 때와 붓은 surf.gdshader가 맡는다.
## 자리는 drop.gd가 잰 때리는 줄에서, 크기는 낙차에서 온다. 밀려 나간 끝까지 물 위인 자리에만 놓는다. 둑에 걸리는 장은 좁히고, 그래도
## 걸리면 뺀다. 바위를 세우거나 지형, 충돌, 판정, 카메라를 건드리지 않는다.
##
## UV       장의 귀(-1..1)
## UV2      반너비와 반높이(m)
## CUSTOM0  한살이 동안 밀리는 길(x, z), 한살이(s), 제비

const SHADER := preload("res://art/shared/hydro/surf.gdshader")
const CORNERS: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
const SHOAL := 0.03  # 이보다 얕은 물은 둑으로 친다(m)
# 뒤에서 앞으로 세 줄. 때리는 줄에서 나온 거리(튀는 높이에 곱한다), 높이, 너비. 앞줄일수록 낮고 길게 눕는다
const ROWS: Array[Vector3] = [Vector3(0.05, 1.0, 1.0), Vector3(0.55, 0.62, 1.25), Vector3(1.25, 0.36, 1.5)]

var _points := PackedVector3Array()
var _tex := PackedVector2Array()
var _extra := PackedVector2Array()
var _notes := PackedFloat32Array()
var _indices := PackedInt32Array()


## 폭포 하나. landing은 drop.gd의 hang()이 준 [foot 가운데, side 오른쪽, out 나가는 쪽, half 반폭, spread 앞뒤로 퍼진 반경], water는 물길의 측량이다.
func heap(drop: float, landing: Dictionary, water: RefCounted, salt: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	var tall := clampf(0.115 * sqrt(drop), 0.24, 1.1)
	var half: float = landing["half"]
	var side: Vector3 = landing["side"]
	var out: Vector3 = landing["out"]
	for row: Vector3 in ROWS:
		var size := Vector2((0.08 + 0.50 * tall) * row.z, 0.50 * tall * row.y)
		var count := maxi(3, ceili(2.0 * half / (1.05 * size.x)))
		for k: int in count:
			var s := lerpf(-1.0, 1.0, (k + rng.randf()) / count)
			var taper := 1.0 - 0.55 * smoothstep(0.70, 1.0, absf(s))  # 물줄기의 양 끝에서 잦아든다
			var p: Vector3 = landing["foot"] + side * half * s
			# 낮은 낙수에서도 세 줄이 한 띠로 뭉치지 않게 반 미터는 벌린다
			p += out * (landing["spread"] * row.y + maxf(tall, 0.5) * (row.x + rng.randf_range(0.0, 0.45)))
			var path := side * s * rng.randf_range(0.02, 0.16) * tall + out * rng.randf_range(0.10, 0.45) * tall
			var card := size * taper * rng.randf_range(0.72, 1.28) * Vector2(1.0, rng.randf_range(0.70, 1.15))
			var life := lerpf(1.3, 3.0, smoothstep(0.2, 1.1, tall)) * rng.randf_range(0.8, 1.3)
			var lot := rng.randf()
			var level := _level(water, p + path)
			for fit: float in [1.0, 0.7, 0.45]:
				if level < INF and _level(water, p + path + side * signf(s) * card.x * fit) < INF:
					_card(Vector3(p.x, level, p.z), card * Vector2(fit, 1.0), Vector2(path.x, path.z), life, lot)
					break


## p 자리의 수면. 소에서 흘러 내려간 만큼 낮아진다. 마른 땅이면 INF다.
func _level(water: RefCounted, p: Vector3) -> float:
	var cut: Dictionary = water.at(p.x, p.z)
	if not cut.get("wet", false) or cut.ground > p.y - SHOAL:
		return INF
	return minf(p.y, cut.surface)  # 낙수가 드리운 자리의 surface는 윗물의 높이다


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
