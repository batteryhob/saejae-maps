extends RefCounted
## 회색 검수용 수면. 실제 물가 쌍과 낙차 단면을 읽는다. 물리와 조작은 전혀 갖지 않는다.
## 지면 Skin과 함께 지워지며, 아트가 대신 들어오면 이 면을 만들지 않는다.

const Water := preload("res://src/geo/water.gd")
const COLUMNS := 16
const FACE_STEP := 0.25
const FACE_CLEARANCE := 0.17
const FACE_TOUCH := 0.02  # 칸의 가운데에서 벽이 물막에 이보다 가까우면 그 칸의 다른 데는 이미 뚫린 것으로 본다
var _verts := PackedVector3Array()
var _tones := PackedColorArray()
var _indices := PackedInt32Array()


func build(map: Node3D) -> MeshInstance3D:
	var water := Water.of(map)
	for river: Dictionary in water.rivers():
		for id: String in river["reaches"]:
			_channel(water.sections(id))
	for fall: Dictionary in water.falls():
		_drop(map, water, fall)
	var instance := MeshInstance3D.new()
	if _verts.is_empty():
		return instance
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_COLOR] = _tones
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	instance.mesh = mesh
	instance.material_override = mat
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


func _vertex(pos: Vector3, value: float) -> void:
	_verts.append(pos)
	_tones.append(Color(value, value, value))


## water.gd의 _inside와 같은 대각선으로 자른다. 양안 사이에 떠오른 바위는 깊이 검사로 드러난다.
func _connect(count: int) -> void:
	var start := _verts.size() - count * 2
	for a: int in range(start, start + count - 1):
		_indices.append_array(PackedInt32Array([a, a + 1, a + count + 1, a, a + count + 1, a + count]))


func _channel(rows: Array) -> void:
	for n: int in rows.size():
		var cut: Dictionary = rows[n]
		var tone := _level(cut)
		for edge: String in ["left", "right"]:
			var pos: Vector3 = cut[edge]
			pos.y = cut["surface"]
			_vertex(pos, tone)
		if n > 0:
			_connect(2)


func _level(cut: Dictionary) -> float:
	return lerpf(0.52, 0.26, smoothstep(0.08, 0.8, cut["depth"]))


## 벽의 중심선에서 양옆으로 같은 폭의 평판을 세우면 요철에 묻힌다.
## 낙수 단면마다 실제 벽을 따라가며 가운데를 기준으로 물막의 바깥쪽에만 얇은 여유를 둔다.
func _drop(map: Node3D, water: RefCounted, fall: Dictionary) -> void:
	var top: Dictionary = water.sections(fall["from"])[-1]
	var lower: Dictionary = water.sections(fall["to"])[0]
	var line: Array = fall["line"]
	var wall: RefCounted = map.walls.get(fall["wall"])
	var axis: float = fall["axis"]
	var side: Vector3 = top["left"].direction_to(top["right"])
	side.y = 0.0
	side = side.normalized()
	var forward: Vector3 = top["center"].direction_to(lower["center"])
	forward.y = 0.0
	forward = forward.normalized()
	if wall != null:
		var y: float = line[1]["pos"].y
		var along: Vector3 = wall.point(axis - 0.5, y).direction_to(wall.point(axis + 0.5, y))
		if along.dot(side) < 0:
			side = -side
	var prev: Vector3 = line[0]["pos"]
	var prev_half: float = fall["width"] * 0.5
	var start := _verts.size()
	var rows := PackedVector2Array()  # 줄마다 (물의 반폭, 높이)
	for n: int in line.size():
		var center: Vector3 = line[n]["pos"]
		var half: float = fall["width"] * 0.5
		var wet: Array = line[n]["wet"]
		if wet.size() == 2:
			half = minf(half, wet[0].distance_to(wet[1]) * 0.47)
			# wet은 손이 안 붙는 바위의 폭이다. 벼랑 끝의 목에서만 물을 모으고, 그 아래 톱니의 뾰족한 끝에서는 벌어진 물이 도로 좁아지지 않는다.
			if n > 1:
				half = maxf(half, prev_half)
		# 1 m 단면만 이으면 비스듬한 암벽의 삼각형 모서리가 물막을 뚫는다.
		# 물길의 공개 표본은 그대로 두고 검수용 면만 더 촘촘히 자른다.
		var slices := maxi(1, ceili(absf(prev.y - center.y) / FACE_STEP)) if wall != null and n > 1 else 1
		for k: int in range(1, slices + 1):
			var t := float(k) / slices
			var mid := prev.lerp(center, t)
			var radius := lerpf(prev_half, half, t)
			rows.append(Vector2(radius, mid.y))
			var shift := Vector3.ZERO
			if wall != null and n > 0:
				shift = forward * FACE_CLEARANCE
				if n == line.size() - 1:
					shift += (center - wall.point(axis, center.y)) * t
			for j: int in COLUMNS + 1:
				var u := float(j) * 2.0 / COLUMNS - 1.0
				var pos := mid + side * radius * u
				var tone := lerpf(0.98, 0.78, absf(u))
				if wall != null and n > 0:
					pos = wall.point(axis + radius * u, mid.y) + shift
				elif n == 0:
					tone = _level(top)
				_vertex(pos, tone)
			if n > 0:
				_connect(COLUMNS + 1)
		prev = center
		prev_half = half
	if wall != null:
		_clear(wall, axis, forward, start, rows)


## 턱이 선 칸에서는 네 점이 모두 벽 앞에 있어도 그 사이로 바위 모서리가 나온다. 턱의 높이는 칸을 잘게 잘라도 줄지 않는다.
## 벽이 물막에 닿은 칸만 네 점을 그 칸에서 가장 나온 데까지 내민다. 물이 넘어오는 두 줄과 소에 닿는 끝 줄은 움직이지 않는다.
func _clear(wall: RefCounted, axis: float, forward: Vector3, start: int, rows: PackedVector2Array) -> void:
	var count := COLUMNS + 1
	# 물이 나가는 쪽은 벽의 법선과 어긋날 수 있다(A 22°). 그쪽으로 밀면 점이 옆 칸으로 새므로 낙수 면 전체의 법선을 쓴다.
	var along := Vector3.ZERO
	for n: int in range(2, rows.size() - 1):
		along += _verts[start + n * count + COLUMNS] - _verts[start + n * count]
	var out := along.cross(Vector3.UP).normalized()
	if out.dot(forward) < 0.0:
		out = -out
	var far := PackedFloat64Array()
	var push := PackedFloat64Array()
	for n: int in range(start, _verts.size()):
		far.append(_verts[n].dot(out))
		push.append(0.0)
	for n: int in range(2, rows.size() - 2):
		var mid := rows[n].lerp(rows[n + 1], 0.5)
		for j: int in COLUMNS:
			var a := n * count + j
			var b := a + count
			var front := maxf(maxf(far[a], far[a + 1]), maxf(far[b], far[b + 1]))
			var middle := (far[a] + far[b + 1]) * 0.5  # 두 삼각형이 함께 쓰는 대각선의 가운데
			if front - middle <= FACE_CLEARANCE * 0.5:  # 네 점의 벽이 모두 가운데의 물막보다 여유의 절반 넘게 뒤에 있다
				continue
			var u := (j + 0.5) * 2.0 / COLUMNS - 1.0
			var rock: float = wall.point(axis + mid.x * u, mid.y).dot(out)
			if rock < middle - FACE_TOUCH:
				continue
			front = maxf(front, rock + FACE_CLEARANCE)
			for k: int in [a, a + 1, b, b + 1]:
				push[k] = maxf(push[k], front - far[k])
	for n: int in push.size():
		if push[n] > 0.0:
			_verts[start + n] += out * push[n]
