extends Node3D
## 사당은 지도에 남는다. 돌을 들고 떠나거나 다른 맵에 내려놓아도 원래 사당은 비어 있어야 한다.

const Wear = preload("res://art/shared/season/ground_wear.gd")
const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const Pavilion = preload("res://jeongja/jeongja_fit.gd")
const Candles = preload("res://grotto/candles.gd")
const Wish = preload("res://seonghwang/stone.gd")
const HOUSE = preload("res://seonghwang/shrine.glb")
const Built = preload("res://art/shared/season/built.gd")
const Fringe = preload("res://art/shared/season/fringe.gd")
const PAD = preload("res://art/d/stone/bedrock_0.res")
const STONE = preload("res://art/d/stone/stone.tres")
const POSTS := [Vector2(-0.487, 0.252), Vector2(0.485, 0.252), Vector2(-0.487, -0.251), Vector2(0.485, -0.251)]  # 네 기둥의 가운데
# 길목 쪽으로 열면 돌을 알아볼 자리(beats의 see)에서 앞기둥과 옆판이 돌을 덮는 사당. 문이 볼 방위를 정해 준다. 0도가 +z, 90도가 +x.
const DOORS := {
	"i_stone1": -55.0,  # i_b8(-30도)과 길목(-90도) 사이. 두 쪽 모두 돌이 기둥 사이로 온전히 보인다
	"l_stone1": 30.0,  # l_b11(69도)과 길목(-6도) 사이. 길목만 보면 l_b11에서 돌이 5%만 남는다
	"l_stone2": 60.0,  # l_b13(36도)과 길목(82도) 사이. 66%에서 99%로 는다
}


func _ready() -> void:
	var level := get_parent()
	while level and not level.is_in_group(&"map"):
		level = level.get_parent()
	if not level:
		return
	var ink := Ink.new()
	var pad := STONE.duplicate() as ShaderMaterial
	ink.back(pad)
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
			if part.name == &"Timber" or part.name in Pavilion.OUTLINED:
				ink.trace(part, "boulder")
		Pigments.paint(house)
		house.add_child(_pads(level, house, pad))
		Wear.lay(house, level.ground.height, Wear.Site.SHRINE)
		Candles.shrine(house, level, Wish.SHELF)
	if not await Built.settle(level, self):
		return
	for house: Node3D in get_children():
		Fringe.sow(level, house, _tufts(level, house))


# 기둥마다 받친 덤벙주초. 윗면이 그 자리의 땅에서 4 cm쯤 나온다. 기둥은 원본대로 21 cm 묻혀 있다.
func _pads(level: Node, house: Node3D, coat: Material) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(house.name)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = PAD
	many.instance_count = POSTS.size()
	for i in POSTS.size():
		var foot := house.to_global(Vector3(POSTS[i].x, 0.0, POSTS[i].y))
		var size := Vector3(0.36, 0.40, 0.44) * rng.randf_range(0.92, 1.12)
		var at := house.to_local(Vector3(foot.x, level.ground.height(foot.x, foot.z), foot.z))
		at.y += 0.04 - PAD.get_aabb().end.y * size.y
		many.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(size), at))
	var view := MultiMeshInstance3D.new()
	view.name = "Pads"
	view.multimesh = many
	view.material_override = coat
	view.set_meta(&"indoors", true)  # 처마 밑이라 눈이 쌓이지 않는다
	return view


# 문 앞은 돌을 집고 돌려놓는 자리라 비운다. 뒤와 옆에는 기둥 가까이 짧은 풀을, 한 걸음 뒤에는 키 큰 것을 드문드문 둔다.
func _tufts(level: Node, house: Node3D) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:tufts" % house.name)
	var rows := []
	for i in 20:
		var near := i < 12
		var spot := Vector3(rng.randf_range(-1.05, 1.05), 0.0, rng.randf_range(-1.0, -0.36))
		if near and i % 3 == 0:
			spot = Vector3((1.0 if i % 2 else -1.0) * rng.randf_range(0.66, 1.05), 0.0, rng.randf_range(-0.4, 0.3))
		elif not near:
			var turn := rng.randf_range(0.42, 1.58) * PI  # 문 쪽(+z)이 0
			spot = Vector3(sin(turn), 0.0, cos(turn)) * rng.randf_range(1.35, 2.7)
		var at := house.to_global(spot)
		var foot = Fringe.root(level, at.x, at.z)
		if foot == null or not level.has_floor(Vector3(at.x, foot.y + 0.05, at.z)):
			continue
		var tall := not near and i % 3 == 0
		rows.append([Fringe.pick(level, rng, tall), foot,
				rng.randf_range(0.62, 0.86) if not near else rng.randf_range(0.40, 0.64), rng.randf() * TAU])
	return rows


# 돌을 가져갈 첫 길목 쪽으로 문을 연다. 그쪽이 낭떠러지면 돌아설 수 있는 쪽을 고른다.
func _approach(level: Node, point: Vector3, id: String) -> Vector3:
	if DOORS.has(id):
		return Vector3.BACK.rotated(Vector3.UP, deg_to_rad(DOORS[id]))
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
