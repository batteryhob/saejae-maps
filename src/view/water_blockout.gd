extends RefCounted
## 회색 검수용 수면. 실제 물가 쌍과 낙차 단면을 읽는다. 물리와 조작은 전혀 갖지 않는다.
## 지면 Skin과 함께 지워지며, 아트가 대신 들어오면 이 면을 만들지 않는다.

const Water := preload("res://src/geo/water.gd")
const COLUMNS := 16
const FACE_STEP := 0.25
const FACE_CLEARANCE := 0.17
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
	for n: int in line.size():
		var center: Vector3 = line[n]["pos"]
		var half: float = fall["width"] * 0.5
		var wet: Array = line[n]["wet"]
		if wet.size() == 2:
			half = minf(half, wet[0].distance_to(wet[1]) * 0.47)
		# 1 m 단면만 이으면 비스듬한 암벽의 삼각형 모서리가 물막을 뚫는다.
		# 물길의 공개 표본은 그대로 두고 검수용 면만 더 촘촘히 자른다.
		var slices := maxi(1, ceili(absf(prev.y - center.y) / FACE_STEP)) if wall != null and n > 1 else 1
		for k: int in range(1, slices + 1):
			var t := float(k) / slices
			var mid := prev.lerp(center, t)
			var radius := lerpf(prev_half, half, t)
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
