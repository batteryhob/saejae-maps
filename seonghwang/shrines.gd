extends Node3D
## 사당은 지도에 남는다. 돌을 들고 떠나거나 다른 맵에 내려놓아도 원래 사당은 비어 있어야 한다.

const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const HOUSE = preload("res://seonghwang/shrine.glb")
const Built = preload("res://art/shared/season/built.gd")
const Fringe = preload("res://art/shared/season/fringe.gd")
const Wish = preload("res://seonghwang/stone.gd")
const PAD = preload("res://art/d/stone/bedrock_0.res")
const STONE = preload("res://art/d/stone/stone.tres")
const POSTS := [Vector2(-0.487, 0.252), Vector2(0.485, 0.252), Vector2(-0.487, -0.251), Vector2(0.485, -0.251)]  # 네 기둥의 가운데
# 길목 쪽으로 열면 돌을 알아볼 자리(beats의 see)에서 앞기둥과 옆판이 돌을 덮는 사당. 문이 볼 방위를 정해 준다. 0도가 +z, 90도가 +x.
const DOORS := {"i_stone1": -55.0}  # i_b8(-30도)과 길목(-90도) 사이. 두 쪽 모두 돌이 기둥 사이로 온전히 보인다
# 벼랑 위에서 내려다보고 찾는 돌은 지붕이 덮으면 안 된다. 그 사당만 문 뒤로 이만큼(m) 물리고 돌은 제자리에서 돌제단이 받친다.
# 1 m를 넘기면 돌과 사당이 남남으로 보인다. 문의 방향과 돌을 집는 자리는 다른 사당과 같다.
const SET_BACK := {"f_stone2": 0.9}
# 제단의 고임돌 둘과 판돌. 그물, 배율, 선반 높이에 놓인 돌의 밑에서 잰 자리(m), 방위(도). 고임돌은 허리까지 묻어 땅에서 바로 솟는다.
const ALTAR := [
	[preload("res://art/d/stone/slab_1.res"), Vector3(0.34, 2.08, 0.66), Vector3(-0.29, -0.910, 0.0), 8.0],
	[preload("res://art/d/stone/slab_2.res"), Vector3(0.34, 3.18, 0.98), Vector3(0.29, -0.840, 0.0), 170.0],
	[preload("res://art/d/stone/slab_0.res"), Vector3(1.02, 0.58, 1.0), Vector3(-0.09, -0.139, 0.04), -6.0],
]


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
		var site := point
		if SET_BACK.has(row.id):
			site = level.on_floor(row.id, point - front * SET_BACK[row.id])
		house.global_transform = Transform3D(Basis.looking_at(-front), site)
		for part: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
			ink.trace(part, "boulder")
		Pigments.paint(house)
		house.add_child(_pads(level, house, pad))
		if site != point:
			house.add_child(_altar(house.to_local(point), pad))
	await Built.settle(level, self)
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


# 물린 사당의 문 앞에서 돌을 받치는 제단. 판돌의 윗면이 선반과 같은 높이라 돌은 다른 사당에서처럼 놓인다.
func _altar(at: Vector3, coat: Material) -> Node3D:
	var altar := Node3D.new()
	altar.name = "Altar"
	altar.position = at + Vector3.UP * Wish.SHELF
	for row: Array in ALTAR:
		var rock := MeshInstance3D.new()
		rock.mesh = row[0]
		rock.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(row[3])) * Basis.from_scale(row[1]), row[2])
		rock.material_override = coat
		altar.add_child(rock)
	return altar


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
	var altar := house.get_node_or_null(^"Altar") as Node3D
	for i in (4 if altar else 0):  # 제단은 양옆의 뒤쪽만 짧은 풀이 잡는다
		var at := altar.to_global(Vector3((1.0 if i % 2 else -1.0) * rng.randf_range(0.50, 0.66), 0.0, rng.randf_range(-0.34, 0.02)))
		var foot = Fringe.root(level, at.x, at.z)
		if foot != null:
			rows.append([Fringe.pick(level, rng), foot, rng.randf_range(0.34, 0.50), rng.randf() * TAU])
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
