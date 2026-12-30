extends Node3D
## pieces/의 A 다리 판정. 지도가 세우는 원본 판정은 그대로 두고, 보이는 홍예가 그보다 낮고 넓은 물가 쪽 어깨만 더 막는다.
## 원본 상판은 밑으로 갈수록 좁아 어깨의 양옆이 비어 있었다. 밑길에서 걸어 들어가면 돌이 머리에 최대 약 0.10 m, 몸의 충돌 캡슐에 최대 0.32 m 들어왔다.
const Solids = preload("res://src/geo/solids.gd")
# 홍예의 밑면. (from에서 잰 수평 거리, 상판에서 내려온 깊이)이고 a.glb에서 쟀다.
# 머리가 8.2쯤에서 이미 밑면에 닿으므로 첫 점은 그 앞에 둔다. 8.49부터 막으면 겹침이 남는다.
# 그 대신 다리 밑의 가장 좁은 폭이 5.625 m에서 5.50 m로 준다.
const SOFFIT: Array[Vector2] = [Vector2(7.9, 0.53), Vector2(8.49, 0.615), Vector2(9.0, 0.76), Vector2(9.3, 0.965), Vector2(9.6, 1.31)]
const HALF := 1.03  # 홍예 몸통의 반폭
const LID := 0.1  # 윗면은 이만큼 내려 원본 상판 속에 둔다. 다리 위에서는 닿지 않는다

@export var map_source: GDScript:
	set(value):
		map_source = value
		if value == null or has_node(^"solid"):
			return
		var data: Dictionary = value.get_script_constant_map()["DATA"]
		for row: Dictionary in data.links:
			if row.id == "a_l1":
				Solids.build(row, self)
				Solids._attach(self, "shoulder", 1, row.id, "link", _stone(row.from, row.to, row.w))


# 단면의 위 두 점은 원본 상판의 옆면에 붙어 턱이 생기지 않는다. 끝은 원본 자락 속에 묻힌다.
static func _stone(from: Vector3, to: Vector3, width: float) -> PackedVector3Array:
	var along := (to - from) / Vector2(to.x - from.x, to.z - from.z).length()
	var right := along.cross(Vector3.UP).normalized()
	var edge := width * 0.5 * lerpf(1.0, 0.7, LID / Solids.DECK)
	var points := PackedVector3Array()
	for cut in SOFFIT:
		var top := from + along * cut.x
		points.append(top + right * edge + Vector3.DOWN * LID)
		points.append(top - right * edge + Vector3.DOWN * LID)
		points.append(top - right * HALF + Vector3.DOWN * cut.y)
		points.append(top + right * HALF + Vector3.DOWN * cut.y)
	return Solids._loft(points, 4)
