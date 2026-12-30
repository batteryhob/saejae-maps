extends Node3D
## 사당은 지도에 남는다. 돌을 들고 떠나거나 다른 맵에 내려놓아도 원래 사당은 비어 있어야 한다.

const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const HOUSE = preload("res://seonghwang/shrine.glb")


func _ready() -> void:
	var level := get_parent()
	while level and not level.is_in_group(&"map"):
		level = level.get_parent()
	if not level:
		return
	var ink := Ink.new()
	for row: Dictionary in level.data.props:
		if row.kind != "stone":
			continue
		var point: Vector3 = level.on_floor(row.id, level.where(row))
		var front := _approach(level, point, row.id)
		var house := HOUSE.instantiate() as Node3D
		house.name = row.id
		add_child(house)
		house.global_transform = Transform3D(Basis.looking_at(-front), point)
		for part: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
			ink.trace(part, "boulder")
		Pigments.paint(house)


# 돌을 가져갈 첫 길목 쪽으로 문을 연다. 그쪽이 낭떠러지면 돌아설 수 있는 쪽을 고른다.
func _approach(level: Node, point: Vector3, id: String) -> Vector3:
	var prefer := Vector3.BACK
	for route: Dictionary in level.data.routes:
		if route.kind == "carry" and route.via.size() >= 2 and route.via[0] == id:
			var toward: Vector3 = level.anchor(route.via[1]) - point
			toward.y = 0.0
			if toward.length() > 0.25:
				prefer = toward.normalized()
			break
	var best := prefer
	var high := -INF
	for i in 16:
		var dir := prefer.rotated(Vector3.UP, i * TAU / 16.0)
		var score := 1.5 * dir.dot(prefer)
		for distance: float in [1.2, 2.4, 4.0, 6.0]:
			var p := point + dir * distance
			var grade := absf(level.ground.height(p.x, p.z) - p.y) / distance
			if grade > 0.42 or not level.has_floor(p):
				break
			score += (1.0 - grade) * 4.0 / distance
		if score > high:
			high = score
			best = dir
	return best
