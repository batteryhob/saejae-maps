extends Node3D
## 관문 앞길 양옆에 늘어세운 석등. F·I·L이 함께 쓴다. 관문과 같은 화강암 안료와 먹을 쓴다.
## 불은 켜지 않고, 보행과 카메라를 막는 판정도 만들지 않는다.
const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const Footprint = preload("res://art/shared/footprint.gd")
const SCULPT = preload("res://seokdeung/lantern.glb")
const FOOT := 0.95  # 기단 둘레에서 풀을 걷는 반지름(m)
# 관문 좌표(x 오른쪽, z 다가오는 쪽, m). 한 줄이 마주 선 한 쌍 [왼쪽, 오른쪽]이고 문에서 가까운 쌍부터 적는다.
const ROWS := {
	"f": [
		[Vector2(-6.5, 10.6), Vector2(6.2, 10.6)],
		[Vector2(-6.5, 16.8), Vector2(5.8, 16.8)],
		[Vector2(-6.5, 23.0), Vector2(5.6, 23.0)],
		[Vector2(-6.6, 29.2), Vector2(5.4, 29.2)],
	],
	"i": [
		[Vector2(-7.2, 12.0), Vector2(8.6, 12.0)],
		[Vector2(-3.5, 19.0), Vector2(9.5, 15.0)],
		[Vector2(3.0, 25.5), Vector2(14.5, 19.5)],
		[Vector2(11.0, 31.5), Vector2(21.0, 24.0)],
	],
	"l": [
		[Vector2(-7.9, 12.0), Vector2(7.9, 12.0)],
		[Vector2(-7.9, 15.8), Vector2(7.9, 15.8)],
		[Vector2(-7.9, 19.5), Vector2(7.9, 19.5)],
	],
}


func _ready() -> void:
	var ink := Ink.new()
	var gate := get_parent()
	var stage := gate.get_parent()
	var rows: Array = ROWS[gate.key]
	for pair in rows.size():
		for side in 2:
			var lantern := SCULPT.instantiate() as Node3D
			lantern.name = ("Left" if side == 0 else "Right") + str(pair + 1)
			var at: Vector2 = rows[pair][side]
			var foot := Vector3(at.x, 0.0, at.y)
			# 기단만 땅속까지 내렸다. 저마다 발밑 높이를 따르되 석등은 수직으로 세운다.
			if stage and "map" in stage and stage.map:
				var p := to_global(foot)
				foot.y = stage.map.ground.height(p.x, p.z) - global_position.y
			lantern.position = foot
			ink.trace(lantern.get_node(^"Stone"), "boulder")
			Pigments.paint(lantern)
			add_child(lantern)


# 꽃과 풀이 기단과 불집을 뚫지 않게 발치만 비운다.
func clear_floor_plants(tables: Dictionary, starts: Dictionary, removed: Dictionary, tile := Rect2()) -> void:
	var feet := PackedVector2Array()
	for lantern: Node3D in get_children():
		if Footprint.near(tile, lantern.global_position, FOOT):
			feet.append(Vector2(lantern.global_position.x, lantern.global_position.z))
	if not feet.is_empty():
		Footprint.thin(tables, starts, removed, func(root: Vector3) -> bool:
			for foot in feet:
				if foot.distance_squared_to(Vector2(root.x, root.z)) < FOOT * FOOT:
					return true
			return false)
