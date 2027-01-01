extends Node3D
## 관문 앞길 양옆에 늘어세운 석등. F·I·L·O가 함께 쓴다. 관문과 같은 화강암 안료와 먹을 쓴다.
## 관문과 다리 모두 초를 켠 채로 시작한다. 보행과 카메라를 막는 판정은 만들지 않는다.
const Wear = preload("res://art/shared/season/ground_wear.gd")
const Candles = preload("res://grotto/candles.gd")
const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const Footprint = preload("res://art/shared/footprint.gd")
const SCULPT = preload("res://seokdeung/lantern.glb")
const FOOT := 0.95  # 기단 둘레에서 풀을 걷는 반지름(m)
# 관문 좌표(x 오른쪽, z 다가오는 쪽, m). 한 줄이 마주 선 한 쌍 [왼쪽, 오른쪽]이고 문에서 가까운 쌍부터 적는다.
# 첫 쌍은 홍예 옆에 서고, 나머지는 길을 직각으로 사이에 둔다. I의 길은 오른쪽으로 굽고 L은 싸움터를 비켜 벌어진다.
const ROWS := {
	"f": [
		[Vector2(-5.9, 10.6), Vector2(5.9, 10.6)],
		[Vector2(-6.4, 19.4), Vector2(4.7, 19.6)],
		[Vector2(-6.7, 28.4), Vector2(4.5, 28.6)],
	],
	"i": [
		[Vector2(-7.2, 11.6), Vector2(7.6, 11.6)],
		[Vector2(2.9, 23.7), Vector2(10.5, 16.1)],
		[Vector2(13.5, 31.4), Vector2(19.0, 22.9)],
	],
	"l": [
		[Vector2(-7.9, 11.9), Vector2(7.9, 11.9)],
		[Vector2(-10.3, 15.8), Vector2(7.4, 17.0)],
		[Vector2(-11.7, 20.2), Vector2(8.1, 21.6)],
	],
	"o": [
		[Vector2(-6.45, 10.5), Vector2(6.45, 10.5)],
		[Vector2(-6.4, 19.5), Vector2(6.4, 19.5)],
		[Vector2(-5.2, 28.0), Vector2(5.25, 28.0)],
	],
}

var _ink := Ink.new()


func _ready() -> void:
	var gate := get_parent()
	var stage := gate.get_parent()
	var level: Node = stage.map if stage and "map" in stage else null
	var rows: Array = ROWS[gate.key]
	for pair in rows.size():
		for side in 2:
			var title := ("Left" if side == 0 else "Right") + str(pair + 1)
			_stand(title, rows[pair][side], level)


# 기단만 땅속까지 내렸다. 저마다 발밑 높이를 따르되 석등은 수직으로 세운다. turn은 창이 도는 각(라디안)이다.
func _stand(title: String, at: Vector2, level: Node, turn := 0.0) -> void:
	var foot := Vector3(at.x, 0.0, at.y)
	if level:
		var p := to_global(foot)
		foot.y = level.ground.height(p.x, p.z) - global_position.y
	var lantern := SCULPT.instantiate() as Node3D
	lantern.name = title
	lantern.transform = Transform3D(Basis(Vector3.UP, turn), foot)
	_ink.trace(lantern.get_node(^"Stone"), "boulder")
	Pigments.paint(lantern)
	add_child(lantern)
	if level:
		Wear.lay(lantern, level.ground.height, Wear.Site.LAMP)
	Candles.lantern(lantern, level)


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
