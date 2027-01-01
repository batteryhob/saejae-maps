extends RefCounted
## 앞면은 문루의 +Z. 글판과 둘레 턱은 한 나무로 깎고, 윗변을 처마 쪽으로 기울인다.
const Candles = preload("res://grotto/candles.gd")
const LETTERS = preload("res://art/shared/inscriptions.png")
# tools/lettering.py에서 읽는 행 순서. 현판은 문루 이름을, 이정표는 지명을 쓴다.
const NAMES := {"f": "주흘관", "i": "조곡관", "l": "조령관", "o": "운학문"}
# 폭, 높이, 뒤판 아래쪽의 Y·Z. 보와 처마 사이에 문루와 독립적으로 건다.
const GWAN := Vector4(4.746, 1.848, 19.41, 4.73)
const SUMMIT := Vector4(4.746, 1.848, 18.708, 4.73)
# 높이를 1로 본 안쪽 거리, 뒤판에서의 깊이, 안료 구분(목재·뇌록·석황·청먹), 명도.
const MOULDING := [
	Vector4(0.012, 0.000, 0.00, 0.61),
	Vector4(0.000, 0.014, 0.00, 0.77),
	Vector4(0.000, 0.102, 0.00, 0.84),
	Vector4(0.014, 0.116, 0.50, 0.94),
	Vector4(0.024, 0.116, 0.25, 1.00),
	Vector4(0.053, 0.116, 0.25, 0.76),
	Vector4(0.060, 0.103, 0.75, 0.65),
	Vector4(0.065, 0.103, 0.50, 0.92),
	Vector4(0.073, 0.109, 0.50, 0.88),
	Vector4(0.080, 0.109, 0.00, 0.52),
	Vector4(0.088, 0.089, 1.00, 1.00),
]


# 현판에 달린 두 개의 작은 놋촛대. 촛농이 닿는 바닥과 심지 위치를 같은 단면에서 잡는다.
const TILT := PI / 4.0
const CANDLE_X := 1.68
const SEAT := Vector2(-0.49, 0.30)
# 위·아래 고리의 반지름, 높이, 앞쪽 거리, 명도. 맨 위 고리는 뒤판 밑면 속에 들어간다.
const CUP := [
	Vector4(0.042, -0.624, SEAT.y, 0.51),
	Vector4(0.061, -0.590, SEAT.y, 0.36),
	Vector4(0.114, -0.540, SEAT.y, 0.65),
	Vector4(0.129, -0.505, SEAT.y, 0.82),
	Vector4(0.137, -0.498, SEAT.y, 1.00),
	Vector4(0.137, -0.482, SEAT.y, 0.86),
	Vector4(0.115, -0.478, SEAT.y, 0.60),
	Vector4(0.103, SEAT.x, SEAT.y, 0.75),
]
const ARM := [
	Vector4(0.032, -0.583, 0.29, 0.35),
	Vector4(0.036, -0.557, 0.16, 0.48),
	Vector4(0.038, -0.491, 0.08, 0.39),
	Vector4(0.034, -0.418, 0.06, 0.40),
	Vector4(0.035, -0.173, 0.06, 0.50),
	Vector4(0.061, -0.150, 0.06, 0.67),
	Vector4(0.061, -0.129, 0.06, 0.41),
	Vector4(0.045, -0.120, 0.06, 0.43),
	Vector4(0.045,  0.011, 0.06, 0.43),
]


static func mount(tower: Node3D, key: String) -> MeshInstance3D:
	var fit := SUMMIT if key == "o" else GWAN
	var board := MeshInstance3D.new()
	board.name = "Signboard"
	board.rotation.x = TILT
	board.position = Vector3(0, fit.z, fit.w) + board.basis.y * ((0.5 - MOULDING[0].x) * fit.y)
	board.set_meta(&"title", NAMES[key])
	board.set_meta(&"width", fit.x)
	board.set_meta(&"height", fit.y)
	# 가로보에 이미 쓰인 소나무 안료를 공유한다.
	var frame := tower.get_node(^"Frame") as MeshInstance3D
	var panel := _panel(Vector2(fit.x, fit.y))
	for i in frame.mesh.get_surface_count():
		var timber := frame.mesh.surface_get_material(i)
		if timber.resource_name == &"Pine":
			panel.surface_set_material(0, timber)
			break
	board.mesh = panel
	tower.add_child(board)
	return board


static func _panel(size: Vector2) -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev := PackedVector3Array()
	var paint: Color
	for section: Vector4 in MOULDING:
		var x := size.x * 0.5 - section.x * size.y
		var y := size.y * (0.5 - section.x)
		var z := size.y * section.y
		var c := size.y * (0.044 - 0.28 * section.x)
		var ring := PackedVector3Array([
			Vector3(-x, -y+c, z), Vector3(-x, y-c, z), Vector3(-x+c, y, z), Vector3(x-c, y, z),
			Vector3(x, y-c, z), Vector3(x, -y+c, z), Vector3(x-c, -y, z), Vector3(-x+c, -y, z),
		])
		if prev.is_empty():
			for j in range(1, 7):
				_face(mesh, size, Color(0.58, 0, 0.7), ring[0], ring[j+1], ring[j])
		else:
			for i in 8:
				var j := (i + 1) % 8
				_face(mesh, size, paint, prev[i], prev[j], ring[j])
				_face(mesh, size, paint, prev[i], ring[j], ring[i])
		prev = ring
		paint = Color(0.79, section.z, section.w)
	for j in range(1, 7):
		_face(mesh, size, paint, prev[0], prev[j], prev[j+1])
	for x: float in [-CANDLE_X, CANDLE_X]:
		_bronze(mesh, size, x, CUP)
		_bronze(mesh, size, x, ARM)
	mesh.index()
	return mesh.commit()


static func _face(mesh: SurfaceTool, size: Vector2, paint: Color, a: Vector3, b: Vector3, c: Vector3) -> void:
	mesh.set_normal((c - a).cross(b - a).normalized())
	mesh.set_color(paint)
	for p: Vector3 in [a, b, c]:
		mesh.set_uv(Vector2(p.x, p.y + p.z) * Vector2(0.28, 0.74))
		# 글씨는 앞면에만. 판 모서리와 다른 행의 획 사이에 여백을 둔다.
		mesh.set_uv2(Vector2(p.x, -p.y) / (size * Vector2(0.841, 0.775)) + Vector2(0.5, 0.5))
		mesh.add_vertex(p)


static func light(board: MeshInstance3D) -> void:
	var foot := Vector3.DOWN * (0.5 * float(board.get_meta(&"height")))
	Candles.plaque(board, Transform3D(Basis(Vector3.RIGHT, -TILT), foot), CANDLE_X, SEAT)


static func _bronze(mesh: SurfaceTool, size: Vector2, x: float, profile: Array) -> void:
	const N := 12
	var previous := PackedVector3Array()
	var axis := Basis(Vector3.RIGHT, -TILT)
	for step: Vector4 in profile:
		var middle := Vector3.DOWN * (0.5 * size.y) + axis * Vector3(x, step.y, step.z)
		var gold := Color(0.74, 0.50, step.w)
		var ring := PackedVector3Array()
		for i in N:
			var v := Vector2.from_angle(i * TAU / N) * step.x
			ring.append(middle + axis * Vector3(v.x, 0, v.y))
		for i in N:
			var j := (i + 1) % N
			if previous.is_empty():
				_face(mesh, size, gold, middle, ring[j], ring[i])
			else:
				_face(mesh, size, gold, previous[i], previous[j], ring[i])
				_face(mesh, size, gold, previous[j], ring[j], ring[i])
			if step == profile.back():
				_face(mesh, size, gold, middle, ring[i], ring[j])
		previous = ring
