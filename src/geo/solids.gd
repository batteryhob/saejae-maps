extends RefCounted
## solids와 links 한 행의 충돌. 미술이 들어오기 전까지 자리와 부피를 맡는 중립 덩어리다.
##
## 모든 모양은 바깥을 보는 삼각면(ConcavePolygonShape3D)이다. 벽과 지면을 읽는 방법 그대로 읽을 수 있다.
## 앞은 yaw가 보는 쪽(-z)이다. 굴의 입구와 집의 마루가 앞에 있다.

const BURY := 0.4  # 고르지 않은 땅에서 밑이 뜨지 않게 바닥 아래로 묻는 깊이
const DECK := 0.5  # 다리의 두께
const TOE := 1.25  # 다리 끝의 자락이 끝점 아래로 내려가는 깊이. schema는 끝점보다 1 m 낮은 바닥까지 받는다
const TOE_GRADE := 0.5  # 자락이 1 m 나가며 내려가는 높이. 27도이고, 앞과 옆이 겹친 귀퉁이는 35도다
const TOE_STEEP := 0.72  # 상판의 경사까지 더한 자락의 한계. tan 36도라 바닥 한계 40도 안에서 여유가 남는다
const SHOULDER := 2.0  # 낮은 쪽 끝에서 자락이 상판의 곁을 감싸는 길이. a_f3의 가운데 줄이 a_l1의 끝에서 1.6 m 안쪽까지 지난다
const NECK := 0.3  # 자락의 뒤가 상판 밑으로 파고드는 거리


## 맵 원점에 놓인 빈 조각에 물체 "solid"를 붙인다. at이 여럿이어도 물체는 하나다.
## 소나무의 수관은 물체 "crown"으로 따로 두고 레이어를 비운다. 부피는 보이지만 몸과 카메라를 막지 않는다.
static func build(row: Dictionary, piece: Node3D) -> void:
	var id: String = row["id"]
	if row.has("from"):
		_attach(piece, "solid", 1, id, "link", _bridge(row["from"], row["to"], row["w"]))
		return
	var kind: String = row["kind"]
	var size: Vector3 = row["size"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var solid := PackedVector3Array()
	var crown := PackedVector3Array()
	for at: Array in row["at"]:
		var place := pose(at)
		match kind:
			"boulder":
				solid.append_array(place * _boulder(size, rng))
			"pine":
				solid.append_array(place * _trunk(size, rng))
				crown.append_array(place * _crown(size, rng))
			"house":
				solid.append_array(place * _house(size, rng))
			"cave":
				solid.append_array(place * _cave(size, rng))
	_attach(piece, "solid", 1, id, kind, solid)
	if not crown.is_empty():
		_attach(piece, "crown", 0, id, kind, crown)


## at의 한 줄 [x, y, z, yaw]가 가리키는 자리. 교체 장면과 그림도 이것으로 같은 자리에 선다.
static func pose(at: Array) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(at[3]))), Vector3(float(at[0]), float(at[1]), float(at[2])))


# 아랫부분이 땅에 깊이 묻힌 모난 바위
static func _boulder(size: Vector3, rng: RandomNumberGenerator) -> PackedVector3Array:
	return _lump(size, [Vector2(-0.35, 0.78), Vector2(0.12, 1.0), Vector2(0.5, 0.92), Vector2(0.82, 0.62), Vector2(1.0, 0.26)], 7, rng)


static func _trunk(size: Vector3, rng: RandomNumberGenerator) -> PackedVector3Array:
	var thick := clampf(size.y * 0.07, 0.32, 0.8)
	var tall := size.y * 0.66
	return _lump(Vector3(thick, tall, thick), [Vector2(-BURY / tall, 1.3), Vector2(0.12, 1.0), Vector2(1.0, 0.65)], 6, rng)


# 줄기 위쪽 절반에 얹힌 우산 모양 부피
static func _crown(size: Vector3, rng: RandomNumberGenerator) -> PackedVector3Array:
	return _lump(size, [Vector2(0.5, 0.3), Vector2(0.62, 1.0), Vector2(0.8, 0.8), Vector2(1.0, 0.2)], 8, rng)


# 앞쪽 처마 밑을 비운 몸채와 네 방향으로 흐르는 낮은 지붕
static func _house(size: Vector3, rng: RandomNumberGenerator) -> PackedVector3Array:
	var w := size.x
	var h := size.y
	var d := size.z
	var faces := _stack([Rect2(-0.4 * w, -0.26 * d, 0.8 * w, 0.66 * d), Rect2(-0.4 * w, -0.26 * d, 0.8 * w, 0.66 * d)],
			[-BURY, 0.55 * h], 0.0, rng)
	faces.append_array(_stack([
		Rect2(-0.46 * w, -0.46 * d, 0.92 * w, 0.92 * d),
		Rect2(-0.5 * w, -0.5 * d, w, d),
		Rect2(-0.36 * w, -0.3 * d, 0.72 * w, 0.6 * d),
		Rect2(-0.2 * w, -0.06 * d, 0.4 * w, 0.12 * d),
	], [0.5 * h, 0.57 * h, 0.84 * h, h], 0.0, rng))
	return faces


# 앞이 트인 바위 굴. 안으로 기운 양 옆과 뒤를 두꺼운 지붕 바위가 덮는다. 안은 걸어 들어갈 수 있다.
static func _cave(size: Vector3, rng: RandomNumberGenerator) -> PackedVector3Array:
	var w := size.x
	var h := size.y
	var d := size.z
	var side := clampf(w * 0.2, 0.7, 1.6)
	var back := clampf(d * 0.2, 0.7, 1.6)
	var faces := _stack([
		Rect2(-0.5 * w, -0.5 * d, side, d),
		Rect2(-0.47 * w, -0.43 * d, side * 1.35, 0.9 * d),
	], [-BURY, 0.72 * h], 0.12, rng)
	faces.append_array(_stack([
		Rect2(0.5 * w - side, -0.45 * d, side, 0.95 * d),
		Rect2(0.48 * w - side * 1.25, -0.4 * d, side * 1.25, 0.86 * d),
	], [-BURY, 0.74 * h], 0.12, rng))
	faces.append_array(_stack([
		Rect2(-0.5 * w, 0.5 * d - back, w, back),
		Rect2(-0.43 * w, 0.5 * d - back * 1.2, 0.86 * w, back * 1.1),
	], [-BURY, 0.8 * h], 0.12, rng))
	faces.append_array(_stack([
		Rect2(-0.48 * w, -0.46 * d, 0.97 * w, 0.95 * d),
		Rect2(-0.4 * w, -0.37 * d, 0.82 * w, 0.84 * d),
		Rect2(-0.18 * w, -0.15 * d, 0.4 * w, 0.5 * d),
	], [0.64 * h, 0.84 * h, h], 0.12, rng))
	return faces


# from과 to를 잇는 돌다리. 상판의 윗면은 두 점을 그대로 지나고, 양 끝은 바위 자락이 땅까지 이어 준다.
static func _bridge(from: Vector3, to: Vector3, width: float) -> PackedVector3Array:
	var span := Vector2(to.x - from.x, to.z - from.z).length()
	var ahead := Vector3(to.x - from.x, 0.0, to.z - from.z) / span
	var right := ahead.cross(Vector3.UP)
	var half := width * 0.5
	var slope := (to.y - from.y) / span
	var points := PackedVector3Array()
	for spot: Vector3 in [from, to]:
		points.append(spot + right * half)
		points.append(spot - right * half)
		points.append(spot - right * half * 0.7 + Vector3.DOWN * DECK)
		points.append(spot + right * half * 0.7 + Vector3.DOWN * DECK)
	var faces := _loft(points, 4)
	faces.append_array(Transform3D(Basis(-ahead, Vector3.UP, -right), from) * _toe(half, slope, span))
	faces.append_array(Transform3D(Basis(ahead, Vector3.UP, right), to) * _toe(half, -slope, span))
	return faces


# 다리 끝의 자락. 끝점이 원점이고 x는 다리 바깥, z는 옆이다. climb은 상판이 안쪽으로 1 m 가는 동안 오르는 높이다.
# 바닥이 끝점보다 낮으면 드러난 비탈을 걸어 오르고, 높이가 같으면 모두 묻힌다. 끝점보다 높은 바닥은 이어 주지 못한다.
# 높은 쪽 끝은 벼랑 가장자리라 바깥 45도까지만 펼쳐 허공에 걸리지 않는다. 낮은 쪽 끝은 아래 바닥에 내려앉아 옆에서도
# 다가오므로 상판의 곁까지 감싼다. 감싸는 길이는 다리가 내려온 높이를 넘지 않는다. 평평한 다리는 낮은 쪽도 벼랑 가장자리다.
static func _toe(half: float, climb: float, span: float) -> PackedVector3Array:
	var run := TOE / TOE_GRADE
	var crest := Vector3(0.0, 0.0, half)
	var foot := Vector3(run, -TOE, half)
	var top := crest
	var wide := Vector3(run * 0.5, -TOE, half + run * 0.5)
	var flank := PackedVector3Array([crest, foot, wide])
	var keel := PackedVector3Array([crest, foot])
	if climb > 0.0:
		var back := minf(SHOULDER, climb * span)
		var fall := minf(TOE_GRADE, sqrt(TOE_STEEP * TOE_STEEP - climb * climb))
		var beside := Vector3(0.0, -TOE, half + TOE / fall)
		top = Vector3(-back, climb * back, half)
		wide = Vector3(-back, -TOE, half + (TOE + climb * back) / fall)
		flank = PackedVector3Array([crest, foot, beside, top, crest, beside, top, beside, wide])
		keel.append(beside)
	var neck := Vector3(top.x - NECK, climb * (NECK - top.x) - DECK, half * 0.7)
	flank.append_array(PackedVector3Array([top, wide, neck]))
	keel.append_array(PackedVector3Array([wide, neck]))
	var flip := Vector3(1.0, 1.0, -1.0)
	var faces := PackedVector3Array()
	for i in range(0, flank.size(), 3):  # 양 옆
		var a := flank[i]
		var b := flank[i + 1]
		var c := flank[i + 2]
		faces.append_array(PackedVector3Array([a, b, c, a * flip, c * flip, b * flip]))
	for i in keel.size() - 1:  # 앞 비탈에서 묻히는 밑면을 지나 상판 밑까지
		var a := keel[i]
		var b := keel[i + 1]
		faces.append_array(PackedVector3Array([a * flip, b * flip, b, a * flip, b, a]))
	return faces


# 둘레가 고르지 않은 덩어리. profile의 x는 높이, y는 반지름이며 size에 대한 비율이다.
static func _lump(size: Vector3, profile: Array[Vector2], sides: int, rng: RandomNumberGenerator) -> PackedVector3Array:
	var outline := PackedVector2Array()
	for i in sides:
		var angle := TAU * (i + rng.randf_range(-0.22, 0.22)) / sides
		outline.append(Vector2(cos(angle) * size.x, sin(angle) * size.z) * 0.5 * rng.randf_range(0.9, 1.0))
	var points := PackedVector3Array()
	for ring in profile:
		for p in outline:
			var r := ring.y * rng.randf_range(0.94, 1.0)
			points.append(Vector3(p.x * r, (ring.x + rng.randf_range(-0.03, 0.0)) * size.y, p.y * r))
	return _loft(points, sides)


# (x, z) 평면의 네모를 높이대로 쌓은 덩어리. 귀퉁이를 wobble 안에서 흔든다.
static func _stack(slabs: Array[Rect2], heights: Array[float], wobble: float, rng: RandomNumberGenerator) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in slabs.size():
		var low := slabs[i].position
		var high := slabs[i].end
		for corner: Vector2 in [low, Vector2(high.x, low.y), high, Vector2(low.x, high.y)]:
			points.append(Vector3(
					corner.x + rng.randf_range(-wobble, wobble), heights[i], corner.y + rng.randf_range(-wobble, wobble)))
	return _loft(points, 4)


# 점 수가 같은 고리를 차례로 이어 닫힌 덩어리를 만든다. 고리는 마지막 고리 쪽에서 돌아볼 때 시계 방향이다.
static func _loft(points: PackedVector3Array, sides: int) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for i in points.size() - sides:
		var next := i - i % sides + (i + 1) % sides
		faces.append_array(PackedVector3Array([points[next], points[next + sides], points[i + sides]]))
		faces.append_array(PackedVector3Array([points[next], points[i + sides], points[i]]))
	var last := points.size() - sides
	for i in range(1, sides - 1):
		faces.append_array(PackedVector3Array([points[0], points[i + 1], points[i]]))
		faces.append_array(PackedVector3Array([points[last], points[last + i], points[last + i + 1]]))
	return faces


static func _attach(piece: Node3D, title: String, layers: int, id: String, kind: String, faces: PackedVector3Array) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var body := StaticBody3D.new()
	body.name = title
	body.collision_layer = layers
	body.collision_mask = 0
	body.set_meta("id", id)
	body.set_meta("kind", kind)
	body.add_child(holder)
	piece.add_child(body)
