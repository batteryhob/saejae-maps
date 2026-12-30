extends Node3D
## 관문 바깥의 석등. 관문과 같은 화강암 안료와 먹을 쓴다.
const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const SCULPT = preload("res://seokdeung/lantern.glb")
const Gate = preload("res://gwan/gate.gd")
const FOOT := 0.95  # 기단 둘레에서 풀을 걷는 반지름(m)

# 관문 가운데에서 좌우로 띄울 거리와, 길 쪽으로 물릴 거리(m).
@export var offset: Vector2


func _ready() -> void:
	var ink := Ink.new()
	var gate := get_parent().get_parent()
	for side in [-1, 1]:
		var lantern := SCULPT.instantiate() as Node3D
		lantern.name = "Left" if side < 0 else "Right"
		var foot := Vector3(side * offset.x, 0.0, offset.y)
		# 기단만 땅속까지 내렸다. 양쪽 지면 높이를 각각 따르되 석등은 수직으로 세운다.
		if gate and "map" in gate and gate.map:
			var p := to_global(foot)
			foot.y = gate.map.ground.height(p.x, p.z) - global_position.y
		lantern.position = foot
		ink.trace(lantern.get_node(^"Stone"), "boulder")
		Pigments.paint(lantern)
		add_child(lantern)


# 꽃과 풀이 기단과 불집을 뚫지 않게 발치만 비운다.
func clear_floor_plants(tables: Dictionary, starts: Dictionary, removed: Dictionary, tile := Rect2()) -> void:
	var feet: Array[Vector3] = [$Left.global_position, $Right.global_position]
	if tile.has_area() and not feet.any(func(at: Vector3) -> bool: return tile.grow(FOOT).has_point(Vector2(at.x, at.z))):
		return
	Gate.thin(tables, starts, removed, func(root: Vector3) -> bool:
		return feet.any(func(at: Vector3) -> bool: return Vector2(root.x - at.x, root.z - at.z).length() < FOOT))
