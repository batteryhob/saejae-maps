extends RefCounted
## 홍예 위의 박석과 두 줄의 갓돌. 길이축 X, 너비축 Z. 다리와 함께 기울며 판정은 만들지 않는다.
const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const Solids = preload("res://src/geo/solids.gd")
const FLAGS = preload("res://hongye/paving.gdshader")

var _tool := SurfaceTool.new()
var _rim := SurfaceTool.new()
var _cheeks := SurfaceTool.new()
var _rng := RandomNumberGenerator.new()
var _end: float
var _width: float
var _inner: float
var _slope: float


# 윗돌이 원래의 거친 면을 뚫지 않도록 깔리는 구간만 낮춘다. 원본과 홍예 안쪽은 그대로 둔다.
static func bed(part: MeshInstance3D, length_m: float, width_m: float) -> void:
	var source := part.mesh
	var arrays := source.surface_get_arrays(0)
	var pts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in pts.size():
		var p := pts[i]
		if p.y <= -0.37:
			continue
		var tip := absf(p.x) - length_m * 0.5
		var edge := absf(p.z) - width_m * 0.5
		var belt := 1.0 - smoothstep(0.19, 0.35, edge)
		var deck := 1.0 - smoothstep(-0.18, 0.02, tip)
		# 들목과 갓돌이 만나는 네 귀만 계속 눌러 밑돌이 비치지 않게 한다.
		var corner := smoothstep(-0.19, 0.0, edge) * (1.0 - smoothstep(0.23, 0.57, tip))
		var limit := maxf(0.0, p.y + 0.05 + Solids.TOE_GRADE * maxf(tip, 0.0))
		var seat := minf(limit, 0.075) * corner
		pts[i].y -= lerpf(seat, maxf(0.0, p.y + 0.05) * 0.77, deck) * belt
	arrays[Mesh.ARRAY_VERTEX] = pts
	var bed_mesh := ArrayMesh.new()
	bed_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	bed_mesh.surface_set_material(0, source.surface_get_material(0))
	part.mesh = bed_mesh


func lay(bridge: Node3D, length_m: float, width_m: float, rise: float) -> void:
	_end = length_m * 0.5
	_width = width_m * 0.5
	_inner = _width - clampf(width_m * 0.10, 0.22, 0.30)
	_slope = rise / length_m
	_rng.seed = roundi(length_m * 1000.0)
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tool.set_smooth_group(-1)
	_rim.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cheeks.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cheeks.set_smooth_group(-1)
	_flags()
	_coping(-1)
	_coping(1)
	_apron(-1)
	_apron(1)
	_tool.generate_normals()
	_tool.index()
	var course := MeshInstance3D.new()
	course.name = "Paving"
	var mesh := _tool.commit()
	_cheeks.generate_normals()
	_cheeks.index()
	_cheeks.commit(mesh)
	course.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = FLAGS
	mat.set_shader_parameter("paper", Pigments.INK_PAPER)
	mat.set_shader_parameter("bristle", Pigments.BRISTLE)
	mat.set_shader_parameter("half_span", Vector2(_end, _width))
	course.set_surface_override_material(0, mat)
	# 갓돌의 수직면과 석축이 안료, 눈과 시간대까지 같은 재질을 따른다.
	var arch := bridge.get_node(^"Masonry/Arch") as MeshInstance3D
	course.set_surface_override_material(1, arch.get_surface_override_material(0))
	# 실루엣을 뽑는 먹판에는 양옆 갓돌만 올린다. 석축과 한 몸이라 벽 앞에는 서지 않고, 붓은 따로 쥐어 석축의 선은 그대로다.
	var line := Ink.new().trace(course, "boulder", false, bridge, _rim.commit())
	line.material_override.set_shader_parameter("stroke_scale", 0.53)
	line.material_override.set_shader_parameter("more", Vector2(-0.15, -0.55))
	bridge.add_child(course)


# 중심 사이의 수직이등분선으로 나눈다. 옆줄의 돌이 두 돌 사이에 물리도록 줄마다 간격을 달리한다.
func _flags() -> void:
	var centers := PackedVector2Array()
	var lanes := maxi(1, roundi(_inner * 2.0 / 0.57))
	var pitch := _inner * 2.0 / lanes
	for lane in lanes:
		var count := roundi(_end * 2.0 / _rng.randf_range(0.65, 0.93))
		for i in count:
			var x := _end * (2.0 * (i + _rng.randf_range(0.25, 0.75)) / count - 1.0)
			var z := pitch * (lane + _rng.randf_range(0.22, 0.78)) - _inner
			centers.append(Vector2(x, z))
	for p in centers:
		var a := maxf(-_end, p.x - 1.5)
		var b := minf(_end, p.x + 1.5)
		var poly := PackedVector2Array([Vector2(a, -_inner), Vector2(b, -_inner), Vector2(b, _inner), Vector2(a, _inner)])
		for q in centers:
			if p == q or p.distance_squared_to(q) > 4.0:
				continue
			poly = _clip(poly, (p + q) * 0.5, q - p)
		_stone(poly, false)


static func _clip(poly: PackedVector2Array, through: Vector2, axis: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var prev := poly[-1]
	var a := (prev - through).dot(axis)
	for p in poly:
		var b := (p - through).dot(axis)
		if (a < 0.0) != (b < 0.0):
			out.append(prev.lerp(p, a / (a - b)))
		if b < 0.0:
			out.append(p)
		prev = p
		a = b
	return out


# 큰 돌의 짧은 변은 조금씩 엇갈린다. 낮은 들목에서 옆 비탈로 내려가는 판정을 넘지 않게 끝을 접는다.
func _coping(side: int) -> void:
	var count := roundi(_end * 2.0 / 0.96)
	var a := Vector2(-_end, -_end)
	for i in range(1, count + 1):
		var b := Vector2(_end, _end)
		if i < count:
			b.x = _end * (2.0 * (i + _rng.randf_range(-0.19, 0.19)) / count - 1.0)
			b.y = b.x + _rng.randf_range(-0.12, 0.12)
		var outer := _width + _rng.randf_range(0.195, 0.226)
		var poly := PackedVector2Array([Vector2(a.x, side * _inner), Vector2(b.x, side * _inner),
			Vector2(b.y, side * outer), Vector2(a.y, side * outer)])
		if side < 0:
			poly.reverse()
		_stone(poly, true)
		a = b


# 들목에서 밑돌과 지면이 만나는 짧은 비탈에도 같은 박석을 잇는다.
func _apron(end: int) -> void:
	var count := roundi(_width * 2.0 / 0.62)
	var edge := _width + (0.24 if end * _slope < 0.0 else 0.14)
	var a := Vector2(-edge, -edge)
	var x := end * _end
	for i in range(1, count + 1):
		var b := Vector2(edge, edge)
		if i < count:
			b.x = edge * (2.0 * (i + _rng.randf_range(-0.2, 0.2)) / count - 1.0)
			b.y = b.x + _rng.randf_range(-0.10, 0.10)
		var toe := x + end * _rng.randf_range(0.73, 0.88)
		var poly := PackedVector2Array([Vector2(x, a.x), Vector2(toe, a.y), Vector2(toe, b.y), Vector2(x, b.x)])
		if end < 0:
			poly.reverse()
		_stone(poly, false)
		a = b


func _height(p: Vector2) -> float:
	var low := _end + signf(_slope) * p.x
	var reach := minf(Solids.SHOULDER, absf(_slope) * _end * 2.0)
	var out := maxf(0.0, absf(p.y) - _width)
	var fall := minf(Solids.TOE_GRADE, sqrt(maxf(0.0, Solids.TOE_STEEP ** 2 - _slope ** 2)))
	var approach := maxf(0.0, absf(p.x) - _end)
	var front := -approach * (Solids.TOE_GRADE + signf(p.x) * _slope)
	# 높은 쪽은 어깨 없이 두 방향으로 기운 삼각면이 지면까지 이어진다.
	if approach > 0.0 and low > _end:
		return front - Solids.TOE_GRADE * out
	return front - fall * out * (1.0 - smoothstep(reach, reach + 1.0, low))


# 같은 높이의 줄눈에서 양쪽 돌의 면을 따로 깎는다. 붓 농담, 모서리 음영, 갓돌 여부는 정점색에 싣는다.
func _stone(poly: PackedVector2Array, border: bool) -> void:
	var center := Vector2.ZERO
	for p in poly:
		center += p / poly.size()
	var rim := PackedVector2Array()
	for i in poly.size():
		var p := poly[i]
		var cut := _rng.randf_range(0.022, 0.083)
		for q in [poly[i - 1], poly[(i + 1) % poly.size()]]:
			rim.append(p.move_toward(q, minf(cut, p.distance_to(q) * 0.27)))
	var tone := _rng.randf_range(0.18, 0.85)
	var apron := absf(center.x) > _end
	var top := _rng.randf_range(0.047, 0.055) if border or apron else _rng.randf_range(0.020, 0.036)
	var deep := _rng.randf_range(0.29, 0.37) if border else 0.147 + 0.066 * tone
	var layers: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	for p in rim:
		var q := p.lerp(center, _rng.randf_range(0.07, 0.14))
		var y := _height(q) + top - _rng.randf_range(0.001, 0.009)
		layers[0].append(Vector3(q.x, y, q.y))
		layers[1].append(Vector3(p.x, _height(p) - 0.005, p.y))
		var base := p.lerp(center, _rng.randf_range(0.03, 0.09))
		var bottom := (_height(base) if apron else 0.0) - deep + _rng.randf_range(-0.019, 0.019)
		layers[2].append(Vector3(base.x, bottom, base.y))
	var level := _height(center) if apron else 0.0
	var middle := Vector3(center.x, level + top, center.y)
	var mark := Color(tone, 0.0, float(border), 0.0)
	# 알파는 갓돌 모따기가 끝나는 모서리 좌표다. 위아래 면이 같은 선에서 만난다.
	var arris := Color(tone, 0.0, float(border), float(border))
	for i in rim.size():
		var j := (i + 1) % rim.size()
		_put(middle, mark, 0.0)
		_put(layers[0][i], mark, 0.14)
		_put(layers[0][j], mark, 0.14)
		_band(layers[0], layers[1], i, j, mark, arris, 0.14, 0.86)
		if border:
			_cheek(layers[1][i], layers[1][j], layers[2][i], layers[2][j], tone)
		else:
			_band(layers[1], layers[2], i, j, mark, mark, 0.45, 0.94)
		_put(Vector3(center.x, level - deep, center.y), mark, 1.0)
		_put(layers[2][j], mark, 1.0)
		_put(layers[2][i], mark, 1.0)


func _band(upper: PackedVector3Array, lower: PackedVector3Array, i: int, j: int,
		head: Color, foot: Color, light: float, dark: float) -> void:
	_put(upper[i], head, light)
	_put(lower[i], foot, dark)
	_put(lower[j], foot, dark)
	_put(upper[i], head, light)
	_put(lower[j], foot, dark)
	_put(upper[j], head, light)


# tools/hongye/fit.py와 같은 화강암 투영. 돌의 밑동에만 접촉 음영을 남긴다.
func _cheek(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tone: float) -> void:
	var value := 0.94 + 0.11 * (tone - 0.5)
	for p: Vector3 in [a, c, d, a, d, b]:
		var shade := pow(value - (0.12 if p == c or p == d else 0.0), 1.85)
		_cheeks.set_color(Color(shade, shade, shade))
		_cheeks.set_uv(Vector2(p.x + 0.50 * p.z, p.y + 0.91 * p.z) / Vector2(3.4, 4.5))
		_cheeks.add_vertex(p)
		_rim.add_vertex(p)


func _put(p: Vector3, mark: Color, pressure: float) -> void:
	if mark.b > 0.5:
		_rim.add_vertex(p)
	mark.g = pressure
	_tool.set_color(mark)
	_tool.add_vertex(p)
