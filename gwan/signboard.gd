extends RefCounted
## 앞면은 문루의 +Z. 글판과 둘레 턱은 한 나무로 깎고, 윗변을 처마 쪽으로 기울인다.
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


static func mount(tower: Node3D, key: String) -> MeshInstance3D:
	var fit := SUMMIT if key == "o" else GWAN
	var board := MeshInstance3D.new()
	board.name = "Signboard"
	board.rotation.x = PI / 4.0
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
