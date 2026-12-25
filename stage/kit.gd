@tool
extends RefCounted
## 문경새재 1스테이지 그레이박스용 축척 프록시 키트 (Godot 4.7).
## 형태만 만든다. 배치, 충돌, 조명, 게임플레이는 호출자가 맡는다.
##
##   const Kit := preload("kit.gd")
##   add_child(Kit.make("pine", 3))            Node3D 루트 아래 "Mesh" 자식 하나
##   multimesh.mesh = Kit.mesh_of("pine", 3)   수백 그루는 MultiMesh로 배치
##
## 단위 m, Y 위, 바닥 y=0, 정면 +Z. "player"만 -Z를 본다.
## 같은 kind와 seed는 항상 같은 형태다. seed는 VARIANTS개 변형으로 접혀 메시를 공유한다.
## 아트 교체는 루트를 두고 "Mesh" 자식만 바꾼다.
##
## 크기는 폭 x 높이 x 깊이의 AABB다. ~ 표시는 seed에 따라 달라지고 나머지는 고정이다.
## 괄호 안은 충돌을 만들 때 참고할 설계 치수이며 엔진에서 재지 않은 값이다.
##   pine      ~6.0 x 8.0 x ~6.0   (밑동 반지름 0.35, 가장 낮은 솔잎층 약 3.4, 기우는 방위는 seed마다 다름)
##   rock      4.0 x 3.0 x 3.0
##   house     9.0 x 4.5 x 6.0     처마 끝 기준 (벽 7.0 x 2.9, 기단 8.1 x 5.1 x 0.36, 처마 밑 2.3)
##   pavilion  7.0 x 6.0 x 6.0     처마 끝 기준 (기둥열 4.5 x 3.6, 마루 윗면 1.35, 처마 밑 3.5)
##   cairn     ~1.3 x 1.8 x ~1.3
##   fire      1.3 x 1.3 x 1.3
##   reed      ~1.0 x 1.0 x ~1.0
##   tail      ~0.35 x 0.9 x ~0.45
##   wish      0.45 x 0.28 x 0.36  (위아래가 평평해 네 개를 쌓을 수 있다)
##   player    ~0.8 x 1.78 x ~0.6  갓 꼭대기까지
##
## 형태 근거 (m 번호 사진은 docs/sources.md, 관찰용)
##   pine      임시 대역. 줄기가 기울었다 되돌아오고, 꺾인 가지마다 납작한 솔잎층을 얹는다. 층 사이를 비워 능선이 보인다.
##             m59는 트인 초입과 초록 능선의 윤곽만 보여 준다. 줄기와 가지의 각도를 정한 근거가 아니다.
##   rock      m60 암봉. 높이가 다른 네 덩어리, 밑이 파이고 턱이 깎인 지층이 함께 기운다.
##   house     m48 시골집. 벽보다 멀리 나온 둥근 이엉과 새끼줄, 흙벽, 툇마루, 살문, 오른쪽 부엌.
##   pavilion  m41 교귀정. 팔작지붕의 오목한 물매, 안으로 휜 처마선, 들린 추녀, 기왓골, 부챗살 서까래, 트인 마루.
##   cairn     m34 돌탑. 아래가 넓은 병 모양 돌켜. m36의 줄과 종이를 정면에 묶어 이정표로 읽힌다.
##   fire      돌 테두리와 기댄 장작 위로 노랑에서 주홍으로 가는 불꽃. 불꽃만 조명을 받지 않는다.
##   reed      억새 잎과 흰 이삭. tail은 흰 끝이 +Z로 말려 풀숲에서 구분된다.
##   wish      주홍 끈을 두른 금빛 돌. 은은하게 발광한다.
##   player    갓, 쪽빛 쾌자, 흰 소매와 바지, 주홍 띠, 등의 봇짐. 뒤에서도 읽히는 윤곽이다.
##
## 색은 정점에 굽는다. 윗면은 한지색, 아랫면은 먹색으로 물들어 모든 물체가 한 팔레트로 묶인다.

const VARIANTS: int = 12

const SIZES: Dictionary[String, Vector3] = {
	"pine": Vector3(0.0, 8.0, 0.0),
	"rock": Vector3(4.0, 3.0, 3.0),
	"house": Vector3(9.0, 4.5, 6.0),
	"pavilion": Vector3(7.0, 6.0, 6.0),
	"cairn": Vector3(0.0, 1.8, 0.0),
	"fire": Vector3(1.3, 1.3, 1.3),
	"reed": Vector3(0.0, 1.0, 0.0),
	"tail": Vector3(0.0, 0.9, 0.0),
	"wish": Vector3(0.45, 0.28, 0.36),
	"player": Vector3(0.0, 1.78, 0.0),
}

const PAPER := Color(0.93, 0.89, 0.80)
const STONE := Color(0.72, 0.67, 0.59)
const SHADE := Color(0.55, 0.52, 0.48)
const CLAY := Color(0.83, 0.74, 0.60)
const STRAW := Color(0.80, 0.64, 0.37)
const MOSS := Color(0.31, 0.42, 0.35)
const CELADON := Color(0.50, 0.62, 0.54)
const INK := Color(0.13, 0.17, 0.25)
const WOOD := Color(0.23, 0.27, 0.35)
const TILE := Color(0.19, 0.25, 0.35)
const INDIGO := Color(0.19, 0.26, 0.45)
const CINNABAR := Color(0.74, 0.26, 0.18)
const SKIN := Color(0.85, 0.68, 0.54)
const GOLD := Color(0.95, 0.73, 0.28)
const SPARK := Color(1.0, 0.83, 0.45)

enum Layer { MATTE, GLOW, FLAME }

static var _meshes: Dictionary[String, ArrayMesh] = {}
static var _materials: Dictionary[int, StandardMaterial3D] = {}


static func make(kind: String, seed_value: int = 0) -> Node3D:
	var root := Node3D.new()
	var shape: ArrayMesh = mesh_of(kind, seed_value)
	if shape != null:
		root.name = kind.to_pascal_case()
		var body := MeshInstance3D.new()
		body.name = "Mesh"
		body.mesh = shape
		root.add_child(body)
	return root


static func mesh_of(kind: String, seed_value: int = 0) -> ArrayMesh:
	if not SIZES.has(kind):
		push_error("kit.gd: unknown kind '%s'. Expected one of %s" % [kind, str(SIZES.keys())])
		return null
	var key: String = "%s:%d" % [kind, posmod(seed_value, VARIANTS)]
	if not _meshes.has(key):
		var b := Builder.new(key)
		match kind:
			"pine": _pine(b)
			"rock": _rock(b)
			"house": _house(b)
			"pavilion": _pavilion(b)
			"cairn": _cairn(b)
			"fire": _fire(b)
			"reed": _reed(b)
			"tail": _tail(b)
			"wish": _wish(b)
			"player": _player(b)
		_meshes[key] = _commit(b, SIZES[kind])
	return _meshes[key]


## 지정된 축은 그 크기에 맞춰 원점에 두고, 0인 축은 높이 배율을 따른다. y가 음수인 점은 바닥에 눌러 붙인다.
static func _commit(b: Builder, size: Vector3) -> ArrayMesh:
	var lo: Vector3 = b.soup[0]
	var hi: Vector3 = b.soup[0]
	for p: Vector3 in b.soup:
		lo = lo.min(p)
		hi = hi.max(p)
	var factor: Vector3 = Vector3.ONE * (size.y / hi.y)
	var pivot := Vector3.ZERO
	if size.x > 0.0:
		factor.x = size.x / (hi.x - lo.x)
		pivot.x = (hi.x + lo.x) * 0.5
	if size.z > 0.0:
		factor.z = size.z / (hi.z - lo.z)
		pivot.z = (hi.z + lo.z) * 0.5

	var result := ArrayMesh.new()
	for wanted: int in [Layer.MATTE, Layer.GLOW, Layer.FLAME]:
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var colors := PackedColorArray()
		for t: int in range(b.tints.size()):
			if b.layers[t] != wanted:
				continue
			var p0: Vector3 = _settle(b.soup[t * 3], pivot, factor)
			var p1: Vector3 = _settle(b.soup[t * 3 + 1], pivot, factor)
			var p2: Vector3 = _settle(b.soup[t * 3 + 2], pivot, factor)
			var normal: Vector3 = (p1 - p0).cross(p2 - p0)
			if normal.length_squared() < 1e-12:
				continue
			normal = normal.normalized()
			var tint: Color = b.tints[t]
			if wanted != Layer.FLAME:
				tint = tint.lerp(PAPER, 0.24 * normal.y) if normal.y > 0.0 else tint.lerp(INK, -0.40 * normal.y)
			tint = tint.srgb_to_linear()
			vertices.append_array(PackedVector3Array([p0, p2, p1]))
			normals.append_array(PackedVector3Array([normal, normal, normal]))
			colors.append_array(PackedColorArray([tint, tint, tint]))
		if vertices.is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		result.surface_set_material(result.get_surface_count() - 1, _material(wanted))
	return result


static func _settle(p: Vector3, pivot: Vector3, factor: Vector3) -> Vector3:
	return Vector3((p.x - pivot.x) * factor.x, maxf(p.y, 0.0) * factor.y, (p.z - pivot.z) * factor.z)


static func _material(layer: int) -> StandardMaterial3D:
	if not _materials.has(layer):
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.roughness = 1.0
		material.metallic_specular = 0.0
		if layer == Layer.FLAME:
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		elif layer == Layer.GLOW:
			material.emission_enabled = true
			material.emission = GOLD
			material.emission_energy_multiplier = 0.35
		_materials[layer] = material
	return _materials[layer]


static func _at(pos: Vector3, size: Vector3 = Vector3.ONE, euler: Vector3 = Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(euler) * Basis.from_scale(size), pos)


static func _even(count: int, radius: float) -> PackedFloat32Array:
	var radii := PackedFloat32Array()
	radii.resize(count)
	radii.fill(radius)
	return radii


static func _loop(ring: PackedVector3Array, grow: float, lift: float) -> PackedVector3Array:
	var path := PackedVector3Array()
	for p: Vector3 in ring:
		path.append(Vector3(p.x * grow, p.y + lift, p.z * grow))
	path.append(path[0])
	return path


const PEBBLE: Array[Vector2] = [Vector2(0.74, -1.0), Vector2(1.0, 0.05), Vector2(0.70, 1.0)]

## 줄기 중심선. x는 기우는 쪽, y는 높이, z는 옆 흔들림이다.
const PINE_SPINE: Array[Vector3] = [
	Vector3(0.0, -0.1, 0.0), Vector3(0.10, 0.9, 0.02), Vector3(0.46, 2.0, 0.12), Vector3(0.94, 3.1, 0.10),
	Vector3(1.0, 4.2, -0.10), Vector3(0.62, 5.3, -0.22), Vector3(0.44, 6.2, -0.08), Vector3(0.74, 7.1, 0.06),
]
const PINE_GIRTH: Array[float] = [0.35, 0.27, 0.235, 0.205, 0.17, 0.135, 0.10, 0.06]
## 가지. x는 줄기 마디 번호, y는 기우는 쪽에서 잰 방위, z는 뻗는 길이, w는 솔잎층 반지름이다.
const PINE_LIMBS: Array[Vector4] = [
	Vector4(3.0, 0.35, 1.55, 1.05), Vector4(3.6, 3.30, 2.35, 1.25), Vector4(4.5, 1.75, 1.70, 1.00),
	Vector4(5.1, 5.10, 1.75, 1.10), Vector4(5.9, 2.75, 1.25, 0.95),
]
const CLOUD: Array[Vector2] = [Vector2(0.50, -0.55), Vector2(1.0, -0.16), Vector2(0.84, 0.36), Vector2(0.40, 0.86)]
const LOBE: Array[Vector2] = [Vector2(0.58, -0.55), Vector2(1.0, -0.08), Vector2(0.55, 0.72)]


static func _pine(b: Builder) -> void:
	var r: RandomNumberGenerator = b.rng
	var heading: float = r.randf() * TAU
	var sway: float = r.randf_range(0.8, 1.15)
	var bend: float = -1.0 if r.randf() < 0.5 else 1.0
	var spine := PackedVector3Array()
	for p: Vector3 in PINE_SPINE:
		var loose: float = 0.09 * clampf(p.y, 0.0, 1.0)
		var joint := Vector3(p.x * sway + r.randf_range(-loose, loose), p.y, p.z * bend + r.randf_range(-loose, loose))
		spine.append(joint.rotated(Vector3.UP, heading))
	b.tube(spine, PINE_GIRTH, 7, WOOD.darkened(0.12), 0.06, WOOD.lerp(CINNABAR, 0.12))

	for k: int in range(3):
		var away: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, heading + TAU * (float(k) + r.randf_range(-0.2, 0.2)) / 3.0)
		b.tube([Vector3.UP * 0.34, away * 0.42 + Vector3.UP * 0.08, away * 0.85 + Vector3.DOWN * 0.05], [0.16, 0.09, 0.03], 4, WOOD.darkened(0.16))

	var stub: Vector3 = spine[2].lerp(spine[3], 0.4)
	var snag: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, heading + 2.4 * bend)
	b.tube([stub, stub + snag * 0.42 + Vector3.UP * 0.16, stub + snag * 0.60 + Vector3.UP * 0.42], [0.07, 0.045, 0.012], 4, WOOD)

	for limb: Vector4 in PINE_LIMBS:
		var slot: int = int(limb.x)
		var fork: Vector3 = spine[slot].lerp(spine[slot + 1], limb.x - float(slot))
		var angle: float = heading + limb.y * bend + r.randf_range(-0.28, 0.28)
		var out: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, angle)
		var aside: Vector3 = Vector3.UP.cross(out) * r.randf_range(-0.25, 0.25)
		var reach: float = limb.z * r.randf_range(0.88, 1.12)
		var elbow: Vector3 = fork + out * reach * 0.36 + Vector3.UP * 0.40
		var wrist: Vector3 = fork + out * reach * 0.74 + aside + Vector3.UP * 0.44
		var tip: Vector3 = fork + out * reach + aside * 0.4 + Vector3.UP * 0.66
		var needles: Color = MOSS.lerp(CELADON, fork.y / 11.0)
		b.tube([fork, elbow, wrist, tip], [0.12, 0.092, 0.066, 0.036], 5, WOOD)
		_canopy(b, tip + Vector3.UP * 0.10, limb.w, angle, needles, 2)
		if limb.z > 1.72:
			var side_angle: float = angle + 1.05 * bend
			var twig: Vector3 = wrist + Vector3.RIGHT.rotated(Vector3.UP, side_angle) * 0.95 + Vector3.UP * 0.40
			b.tube([wrist, twig], [0.055, 0.028], 4, WOOD)
			_canopy(b, twig + Vector3.UP * 0.08, limb.w * 0.58, side_angle, needles, 1)
	_canopy(b, spine[spine.size() - 1] + Vector3.UP * 0.22, 1.42, heading, MOSS.lerp(CELADON, 0.72), 3)


static func _canopy(b: Builder, center: Vector3, radius: float, angle: float, color: Color, lobes: int) -> void:
	var r: RandomNumberGenerator = b.rng
	var lie := Vector3(r.randf_range(-0.07, 0.07), angle, r.randf_range(-0.07, 0.07))
	b.turned(_at(center, Vector3(1.12, 0.46, 0.86) * radius, lie), CLOUD, 8, color, 0.13)
	for k: int in range(lobes):
		var spot: float = angle + PI * 0.62 + TAU * float(k) / float(lobes) + r.randf_range(-0.3, 0.3)
		var size: float = radius * r.randf_range(0.52, 0.68)
		var offset: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, spot) * radius * r.randf_range(0.80, 0.98)
		offset.y = r.randf_range(-0.14, 0.04)
		b.turned(_at(center + offset, Vector3(1.1, 0.50, 0.9) * size, Vector3(0.0, spot, 0.0)), LOBE, 7, color.darkened(r.randf_range(0.02, 0.10)), 0.14)


static func _rock(b: Builder) -> void:
	_crag(b, Vector3(-0.35, 0.0, -0.30), Vector3(1.30, 3.00, 1.10), 4)
	_crag(b, Vector3(0.95, 0.0, -0.05), Vector3(1.00, 2.05, 1.05), 3)
	_crag(b, Vector3(-1.20, 0.0, 0.40), Vector3(0.80, 1.40, 0.90), 2)
	_crag(b, Vector3(0.30, 0.0, 0.85), Vector3(1.05, 0.72, 0.65), 1)


## 지층마다 밑이 파이고 턱이 깎인다. 축을 비튼 기저 하나로 모든 층이 같은 쪽으로 기운다.
static func _crag(b: Builder, foot: Vector3, bulk: Vector3, strata: int) -> void:
	var r: RandomNumberGenerator = b.rng
	var profile: Array[Vector2] = [Vector2(1.04, -0.35 / bulk.y)]
	var reach: float = 1.0
	var bed: float = 0.0
	for i: int in range(strata):
		var top: float = 1.0 if i == strata - 1 else (float(i + 1) + r.randf_range(-0.2, 0.2)) / float(strata)
		profile.append(Vector2(reach, lerpf(bed, top, 0.20)))
		profile.append(Vector2(reach * 0.97, lerpf(bed, top, 0.84)))
		reach *= r.randf_range(0.74, 0.86)
		profile.append(Vector2(reach * 0.94, top))
		bed = top
	var strike := Basis(
		Vector3(bulk.x, r.randf_range(-0.14, 0.14), 0.0),
		Vector3(r.randf_range(-0.2, 0.2), bulk.y, r.randf_range(-0.15, 0.15)),
		Vector3(0.0, r.randf_range(-0.14, 0.14), bulk.z)
	)
	b.turned(Transform3D(strike, foot), profile, 6 + strata, STONE.darkened(r.randf_range(0.0, 0.07)), 0.15)


## 돌켜. x는 고리 반지름, y는 돌 개수, z는 켜 높이, w는 돌 반깊이다.
const CAIRN_COURSES: Array[Vector4] = [
	Vector4(0.46, 7.0, 0.29, 0.20), Vector4(0.41, 6.0, 0.25, 0.19), Vector4(0.36, 6.0, 0.23, 0.18),
	Vector4(0.30, 5.0, 0.21, 0.18), Vector4(0.24, 4.0, 0.19, 0.18), Vector4(0.17, 3.0, 0.18, 0.17),
	Vector4(0.09, 2.0, 0.17, 0.16), Vector4(0.0, 1.0, 0.16, 0.18), Vector4(0.0, 1.0, 0.22, 0.10),
]


static func _cairn(b: Builder) -> void:
	var r: RandomNumberGenerator = b.rng
	b.turned(_at(Vector3.ZERO), [Vector2(0.50, 0.0), Vector2(0.34, 0.75), Vector2(0.12, 1.50)], 7, INK.lerp(SHADE, 0.45))
	var bed: float = 0.0
	for course: Vector4 in CAIRN_COURSES:
		var count: int = int(course.y)
		var spin: float = r.randf() * TAU
		for k: int in range(count):
			var angle: float = spin + TAU * float(k) / course.y
			var spot: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, angle) * course.x + Vector3.UP * (bed + course.z * 0.5)
			var stone := Vector3(course.w * r.randf_range(0.88, 1.14), course.z * 0.56, maxf(course.w * 0.86, PI * course.x / course.y * 1.12))
			var lie := Vector3(r.randf_range(-0.08, 0.08), angle, r.randf_range(-0.12, 0.12))
			b.turned(_at(spot, stone, lie), PEBBLE, 6, STONE.lerp(SHADE, r.randf() * 0.7), 0.14)
		bed += course.z * 0.93

	var cord := PackedVector3Array()
	for k: int in range(13):
		cord.append(Vector3(0.0, 1.02, 0.44).rotated(Vector3.UP, TAU * float(k) / 12.0))
	b.tube(cord, _even(13, 0.016), 3, CINNABAR)
	for k: int in range(-2, 3):
		var knot: Vector3 = Vector3(0.0, 1.02, 0.46).rotated(Vector3.UP, float(k) * 0.32)
		b.beam([knot, knot + Vector3(0.0, r.randf_range(-0.24, -0.16), 0.03)], 0.06, 0.012, PAPER)


## 불꽃. x와 y는 바닥 위치, z는 높이, w는 굵기다.
const FLAMES: Array[Vector4] = [
	Vector4(0.0, 0.0, 1.20, 0.20), Vector4(0.15, 0.08, 0.86, 0.13), Vector4(-0.14, 0.07, 0.78, 0.12), Vector4(0.03, -0.15, 0.94, 0.13),
]


static func _fire(b: Builder) -> void:
	var r: RandomNumberGenerator = b.rng
	b.turned(_at(Vector3.ZERO), [Vector2(0.50, 0.0), Vector2(0.48, 0.04), Vector2(0.30, 0.09)], 9, INK.lerp(SHADE, 0.3), 0.06)
	for k: int in range(9):
		var angle: float = TAU * (float(k) + r.randf_range(-0.12, 0.12)) / 9.0
		var spot: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, angle) * 0.52 + Vector3.UP * 0.09
		var stone := Vector3(0.13, r.randf_range(0.10, 0.14), 0.19)
		b.turned(_at(spot, stone, Vector3(0.0, angle, r.randf_range(-0.2, 0.2))), PEBBLE, 6, STONE.lerp(SHADE, r.randf()), 0.12)
	for k: int in range(5):
		var lean: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, TAU * (float(k) + 0.3) / 5.0)
		b.tube([lean * 0.40 + Vector3.UP * 0.05, lean * -0.07 + Vector3.UP * r.randf_range(0.56, 0.68)], [0.06, 0.045], 6, WOOD, 0.08)
	b.layer = Layer.FLAME
	for tongue: Vector4 in FLAMES:
		var ember := Vector3(tongue.x, 0.10, tongue.y)
		var drift := Vector3(r.randf_range(-0.07, 0.07), 0.0, r.randf_range(-0.07, 0.07))
		var path := PackedVector3Array([
			ember,
			ember + drift * 0.4 + Vector3.UP * tongue.z * 0.28,
			ember + drift + Vector3.UP * tongue.z * 0.62,
			ember + drift * -0.6 + Vector3.UP * tongue.z,
		])
		b.tube(path, [tongue.w * 0.55, tongue.w, tongue.w * 0.55, 0.0], 6, SPARK, 0.08, CINNABAR.lerp(SPARK, 0.15))


static func _reed(b: Builder) -> void:
	var r: RandomNumberGenerator = b.rng
	for k: int in range(18):
		var plumed: bool = k % 4 == 0
		var out: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, TAU * (float(k) * 0.382 + r.randf_range(-0.05, 0.05)))
		var height: float = r.randf_range(0.86, 1.0) if plumed else r.randf_range(0.50, 0.82)
		var bow: float = r.randf_range(0.10, 0.22) if plumed else r.randf_range(0.18, 0.42)
		var root: Vector3 = out * r.randf_range(0.02, 0.13)
		var knee: Vector3 = root + out * bow * 0.35 + Vector3.UP * height * 0.6
		var tip: Vector3 = root + out * bow + Vector3.UP * height
		b.tube([root, knee, tip], [0.018, 0.014, 0.003], 3, MOSS.lerp(STRAW, r.randf_range(0.25, 0.60)), 0.0, STRAW)
		if plumed:
			b.tube([knee.lerp(tip, 0.40), knee.lerp(tip, 0.72), tip + out * 0.04], [0.006, 0.036, 0.0], 4, PAPER.lerp(STRAW, 0.2))


## 꼬리 중심선. w는 굵기다.
const TAIL: Array[Vector4] = [
	Vector4(0.0, -0.02, 0.0, 0.035), Vector4(0.0, 0.14, -0.05, 0.075), Vector4(0.03, 0.32, -0.07, 0.120),
	Vector4(0.02, 0.50, 0.0, 0.145), Vector4(-0.01, 0.66, 0.09, 0.125), Vector4(0.0, 0.80, 0.15, 0.075), Vector4(0.01, 0.90, 0.13, 0.0),
]


static func _tail(b: Builder) -> void:
	var r: RandomNumberGenerator = b.rng
	var fur: Color = STRAW.lerp(CINNABAR, 0.45)
	var path := PackedVector3Array()
	var girth := PackedFloat32Array()
	for bone: Vector4 in TAIL:
		path.append(Vector3(bone.x, bone.y, bone.z))
		girth.append(bone.w)
	b.tube(path.slice(0, 5), girth.slice(0, 5), 8, fur.darkened(0.14), 0.07, fur)
	for k: int in range(14):
		var along: float = r.randf_range(1.2, 3.9)
		var i: int = int(along)
		var grain: Vector3 = (path[i + 1] - path[i]).normalized()
		var out: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, TAU * float(k) * 0.382)
		var root: Vector3 = path[i].lerp(path[i + 1], along - float(i)) + out * girth[i] * 0.80
		b.tube([root, root + grain * 0.13 + out * 0.035], [0.030, 0.0], 3, fur)
	girth[4] = girth[4] * 1.06
	b.tube(path.slice(4), girth.slice(4), 8, PAPER, 0.06)
	for k: int in range(8):
		var edge: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, TAU * float(k) / 8.0) * girth[4] * 0.90
		b.tube([path[4] + edge, path[4] + edge + (path[3] - path[4]) * 0.6], [0.045, 0.0], 3, PAPER)


const WISH_STONE: Array[Vector2] = [Vector2(0.64, -1.0), Vector2(0.95, -0.5), Vector2(1.0, 0.1), Vector2(0.88, 0.62), Vector2(0.60, 1.0)]


static func _wish(b: Builder) -> void:
	var rings: Array[PackedVector3Array] = b.lathe(_at(Vector3(0.0, 0.14, 0.0), Vector3(0.225, 0.14, 0.18)), WISH_STONE, 9, 0.07)
	b.layer = Layer.GLOW
	b.loft(rings, GOLD)
	b.layer = Layer.MATTE
	b.tube(_loop(rings[2], 1.02, 0.0), _even(10, 0.012), 3, CINNABAR)


## 이엉의 켜. x와 z는 반폭, y는 높이다. 처마 밑에서 바깥으로 나갔다가 용마루까지 둥글게 오른다.
const THATCH: Array[Vector3] = [
	Vector3(3.75, 2.52, 2.30), Vector3(4.36, 2.28, 2.86), Vector3(4.50, 2.42, 3.00), Vector3(4.42, 2.66, 2.92), Vector3(3.98, 3.10, 2.50),
	Vector3(3.38, 3.60, 1.92), Vector3(2.72, 4.02, 1.24), Vector3(2.15, 4.28, 0.62), Vector3(1.85, 4.36, 0.26),
]
const JAR: Array[Vector2] = [Vector2(0.55, 0.0), Vector2(0.96, 0.42), Vector2(1.0, 0.64), Vector2(0.72, 0.90), Vector2(0.82, 0.93), Vector2(0.60, 1.0)]


static func _house(b: Builder) -> void:
	b.block(_at(Vector3.ZERO), Vector3(8.1, 0.36, 5.1), STONE, 0.06)
	b.block(_at(Vector3(-1.17, 0.0, 2.72)), Vector3(1.5, 0.20, 0.46), SHADE, 0.04)
	b.block(_at(Vector3(0.0, 0.34, -0.48)), Vector3(7.0, 2.20, 2.86), CLAY, 0.03)
	b.block(_at(Vector3(-1.17, 0.70, 1.46)), Vector3(4.66, 0.13, 1.02), WOOD.lightened(0.08), 0.02)

	for x: float in [-3.5, -1.17, 1.17, 3.5]:
		b.beam([Vector3(x, 0.34, 0.95), Vector3(x, 2.50, 0.95)], 0.20, 0.20, WOOD)
		b.beam([Vector3(x, 0.34, -1.91), Vector3(x, 2.50, -1.91)], 0.20, 0.20, WOOD)
		b.turned(_at(Vector3(x, 0.42, 1.95), Vector3(0.21, 0.10, 0.21)), PEBBLE, 6, SHADE, 0.10)
		b.beam([Vector3(x, 0.46, 1.95), Vector3(x, 2.50, 1.95)], 0.17, 0.17, WOOD)
	for z: float in [1.95, 0.95, -1.91]:
		b.beam([Vector3(-3.7, 2.44, z), Vector3(3.7, 2.44, z)], 0.16, 0.20, WOOD)
	for s: float in [-1.0, 1.0]:
		for y: float in [0.48, 1.36, 2.44]:
			b.beam([Vector3(3.5 * s, y, -1.91), Vector3(3.5 * s, y, 0.95)], 0.12, 0.15, WOOD)
		b.beam([Vector3(3.5 * s, 2.44, 0.95), Vector3(3.5 * s, 2.44, 1.95)], 0.12, 0.15, WOOD)
	b.beam([Vector3(-3.5, 1.36, -1.91), Vector3(3.5, 1.36, -1.91)], 0.12, 0.15, WOOD)

	_lattice(b, Vector3(-2.33, 0.86, 0.98), 1.20, 1.38)
	_lattice(b, Vector3(0.0, 0.86, 0.98), 1.20, 1.38)
	b.block(_at(Vector3(2.33, 0.36, 0.96)), Vector3(1.36, 1.74, 0.08), INK, 0.01)
	b.beam([Vector3(1.62, 2.12, 0.98), Vector3(3.04, 2.12, 0.98)], 0.12, 0.12, WOOD)
	for x: float in [1.65, 3.01]:
		b.beam([Vector3(x, 0.36, 0.98), Vector3(x, 2.12, 0.98)], 0.12, 0.12, WOOD)
	for jar: Vector3 in [Vector3(0.55, 0.21, 0.52), Vector3(0.08, 0.18, 0.43), Vector3(-0.34, 0.15, 0.34)]:
		b.turned(_at(Vector3(3.80, 0.35, jar.x), Vector3(jar.y, jar.z, jar.y)), JAR, 8, INK.lerp(CINNABAR, 0.28))

	for k: int in range(13):
		var x: float = lerpf(-3.9, 3.9, float(k) / 12.0)
		for s: float in [-1.0, 1.0]:
			b.beam([Vector3(x, 2.53, 1.90 * s), Vector3(x * 1.04, 2.35, 2.72 * s)], 0.10, 0.10, WOOD)
	_thatch(b)


static func _thatch(b: Builder) -> void:
	var sides: int = 24
	var phase: float = b.rng.randf() * TAU
	var rings: Array[PackedVector3Array] = []
	for course: Vector3 in THATCH:
		var ring := PackedVector3Array()
		for k: int in range(sides):
			var angle: float = TAU * (float(k) + 0.5) / float(sides)
			var sag: float = 0.07 * pow(sin(angle * 2.0), 2.0) - 0.03 * sin(angle * 5.0 + phase + course.y * 3.0)
			ring.append(Vector3(course.x * _soften(cos(angle)), course.y - sag, course.z * _soften(sin(angle))))
		rings.append(ring)
	b.loft(rings, STRAW)

	var rope: Color = STRAW.darkened(0.30)
	for k: int in range(0, sides, 2):
		var strand := PackedVector3Array()
		for i: int in range(3, rings.size()):
			strand.append(rings[i][k] + Vector3.UP * 0.025)
		b.tube(strand, _even(strand.size(), 0.024), 3, rope)
	for i: int in [4, 6]:
		b.tube(_loop(rings[i], 1.0, 0.025), _even(sides + 1, 0.024), 3, rope)
	b.tube(
		[Vector3(-2.05, 4.24, 0.0), Vector3(-1.2, 4.34, 0.0), Vector3(0.0, 4.32, 0.0), Vector3(1.2, 4.34, 0.0), Vector3(2.05, 4.24, 0.0)],
		[0.09, 0.16, 0.18, 0.16, 0.09], 6, STRAW.darkened(0.14)
	)


## 원을 모서리가 둥근 사각형으로 부풀린다.
static func _soften(c: float) -> float:
	return signf(c) * pow(absf(c), 0.62)


static func _lattice(b: Builder, foot: Vector3, width: float, height: float) -> void:
	b.block(_at(foot), Vector3(width, height, 0.05), PAPER, 0.01)
	var front: Vector3 = foot + Vector3(0.0, 0.0, 0.035)
	for i: int in range(5):
		var x: float = width * (float(i) / 4.0 - 0.5)
		b.beam([front + Vector3(x, 0.0, 0.0), front + Vector3(x, height, 0.0)], 0.04, 0.045, WOOD)
	for i: int in range(6):
		var y: float = height * float(i) / 5.0
		b.beam([front + Vector3(width * -0.5, y, 0.0), front + Vector3(width * 0.5, y, 0.0)], 0.04, 0.045, WOOD)


const POSTS: Array[Vector2] = [
	Vector2(-2.25, 1.8), Vector2(-0.8, 1.8), Vector2(0.8, 1.8), Vector2(2.25, 1.8), Vector2(-2.25, 0.0),
	Vector2(2.25, 0.0), Vector2(-2.25, -1.8), Vector2(-0.8, -1.8), Vector2(0.8, -1.8), Vector2(2.25, -1.8),
]


static func _pavilion(b: Builder) -> void:
	b.block(_at(Vector3.ZERO), Vector3(6.1, 0.30, 5.2), STONE, 0.06)
	b.block(_at(Vector3(0.0, 1.20, 0.0)), Vector3(5.5, 0.16, 4.6), WOOD.lightened(0.06), 0.03)
	for post: Vector2 in POSTS:
		b.turned(_at(Vector3(post.x, 0.36, post.y), Vector3(0.24, 0.11, 0.24)), PEBBLE, 6, SHADE, 0.08)
		b.tube([Vector3(post.x, 0.40, post.y), Vector3(post.x, 3.62, post.y)], [0.16, 0.13], 8, WOOD)
		b.turned(_at(Vector3(post.x, 3.36, post.y), Vector3(0.30, 0.22, 0.30)), [Vector2(0.55, 0.0), Vector2(1.0, 1.0)], 4, CINNABAR)
	for s: float in [-1.0, 1.0]:
		b.beam([Vector3(-2.55, 3.66, 1.8 * s), Vector3(2.55, 3.66, 1.8 * s)], 0.20, 0.24, WOOD)
		b.beam([Vector3(2.25 * s, 3.66, -2.1), Vector3(2.25 * s, 3.66, 2.1)], 0.20, 0.24, WOOD)
		b.beam([Vector3(-2.25, 3.28, 1.8 * s), Vector3(2.25, 3.28, 1.8 * s)], 0.10, 0.12, CINNABAR)
		b.beam([Vector3(2.25 * s, 3.28, -1.8), Vector3(2.25 * s, 3.28, 1.8)], 0.10, 0.12, CINNABAR)
		b.beam([Vector3(-2.6, 1.10, 1.8 * s), Vector3(2.6, 1.10, 1.8 * s)], 0.18, 0.20, WOOD)
		_railing(b, Vector3(2.66 * s, 1.36, -2.2), Vector3(2.66 * s, 1.36, 2.2))
		_railing(b, Vector3(0.80 * s, 1.36, 2.2), Vector3(2.59 * s, 1.36, 2.2))
		b.beam([Vector3(0.72 * s, 0.08, 2.88), Vector3(0.72 * s, 1.28, 2.30)], 0.07, 0.20, WOOD)
	_railing(b, Vector3(-2.59, 1.36, -2.2), Vector3(2.59, 1.36, -2.2))
	for i: int in range(5):
		var tread := Vector3(0.70, 0.227 * float(i + 1), 2.86 - 0.115 * float(i))
		b.beam([tread, tread * Vector3(-1.0, 1.0, 1.0)], 0.22, 0.06, WOOD.lightened(0.10))
	_hipped_roof(b)


static func _railing(b: Builder, from: Vector3, to: Vector3) -> void:
	b.beam([from + Vector3.UP * 0.62, to + Vector3.UP * 0.62], 0.09, 0.07, CINNABAR)
	b.beam([from + Vector3.UP * 0.16, to + Vector3.UP * 0.16], 0.05, 0.24, WOOD)
	var bays: int = maxi(2, roundi(from.distance_to(to) / 0.6))
	for i: int in range(bays + 1):
		var foot: Vector3 = from.lerp(to, float(i) / float(bays))
		b.beam([foot, foot + Vector3.UP * 0.62], 0.07, 0.07, WOOD)


## 팔작지붕. EAVE는 추녀 끝의 반폭, RIDGE_X는 용마루 반길이, GABLE은 합각이 앉는 물매 위치(0 용마루, 1 처마)다.
const EAVE := Vector2(3.5, 3.0)
const EAVE_Y: float = 3.72
const ROOF_RISE: float = 1.6
const RIDGE_X: float = 1.7
const GABLE: float = 0.52
const EAVE_BOW: float = 0.24
const CORNER_LIFT: float = 0.55


static func _eave_x(z: float) -> float:
	return EAVE.x - EAVE_BOW * (1.0 - pow(absf(z) / EAVE.y, 2.0))


static func _eave_z(x: float) -> float:
	return EAVE.y - EAVE_BOW * (1.0 - pow(absf(x) / EAVE.x, 2.0))


## 앞뒤 면과 옆면이 만나는 추녀선. 휜 처마 때문에 닫힌 식이 없어 반복해 좁힌다.
static func _hip_z(x: float) -> float:
	var z: float = 0.0
	for _i: int in range(6):
		z = _eave_z(x) * (GABLE + (1.0 - GABLE) * (absf(x) - RIDGE_X) / (_eave_x(z) - RIDGE_X))
	return z


static func _hip_x(z: float) -> float:
	var x: float = RIDGE_X
	for _i: int in range(6):
		var fall: float = absf(z) / _eave_z(x)
		x = RIDGE_X + 0.002 + maxf(0.0, fall - GABLE) / (1.0 - GABLE) * (_eave_x(z) - RIDGE_X)
	return x


## 지붕면 전체의 높이를 정하는 단 하나의 식. 기왓골, 마루, 합각, 서까래가 모두 여기서 높이를 얻는다.
static func _tile(x: float, z: float) -> Vector3:
	var fall: float = absf(z) / _eave_z(x)
	if absf(x) > RIDGE_X + 0.001:
		fall = maxf(fall, GABLE + (1.0 - GABLE) * (absf(x) - RIDGE_X) / (_eave_x(z) - RIDGE_X))
	var rest: float = 1.0 - minf(fall, 1.0)
	var y: float = EAVE_Y + ROOF_RISE * (0.62 * rest * rest + 0.38 * rest)
	y += CORNER_LIFT * pow(absf(x) / EAVE.x * absf(z) / EAVE.y, 3.0)
	y += 0.16 * minf(pow(absf(x) / RIDGE_X, 2.0), 1.0) * rest
	return Vector3(x, y, z)


static func _slope(from: Vector2, to: Vector2) -> PackedVector3Array:
	var line := PackedVector3Array()
	for j: int in range(6):
		var p: Vector2 = from.lerp(to, float(j) / 5.0)
		line.append(_tile(p.x, p.y))
	return line


static func _hipped_roof(b: Builder) -> void:
	var gable_z: float = GABLE * _eave_z(RIDGE_X)
	for s: float in [-1.0, 1.0]:
		var face: Array[PackedVector3Array] = []
		for i: int in range(11):
			var x: float = lerpf(-RIDGE_X, RIDGE_X, float(i) / 10.0)
			face.append(_slope(Vector2(x, 0.0), Vector2(x, _eave_z(x) * s)))
		_tiles(b, face, 0)

		var flank: Array[PackedVector3Array] = []
		for i: int in range(17):
			var z: float = lerpf(-EAVE.y, EAVE.y, float(i) / 16.0)
			var line: PackedVector3Array = _slope(Vector2(_hip_x(z) * s, z), Vector2(_eave_x(z) * s, z))
			if absf(z) < gable_z:
				line[0] = line[0] - Vector3(0.24 * s, 0.0, 0.0)
			flank.append(line)
		_tiles(b, flank, 0)

		var gable: Array[PackedVector3Array] = []
		for inset: float in [0.16, 0.26]:
			var ring := PackedVector3Array()
			for j: int in range(-2, 3):
				ring.append(_tile(RIDGE_X * s, gable_z * float(j) / 2.0) - Vector3(inset * s, 0.10, 0.0))
			gable.append(ring)
		b.loft(gable, CINNABAR.lerp(INK, 0.25))

		var crest := PackedVector3Array()
		for i: int in range(5):
			crest.append(_tile(RIDGE_X * s * float(i) / 4.0, 0.0))
		_ridge(b, crest, 0.26)

		for t: float in [-1.0, 1.0]:
			var wing: Array[PackedVector3Array] = []
			var hip := PackedVector3Array()
			var rake := PackedVector3Array()
			for i: int in range(6):
				var x: float = lerpf(RIDGE_X, EAVE.x, float(i) / 5.0)
				wing.append(_slope(Vector2(x * t, _hip_z(x) * s), Vector2(x * t, _eave_z(x) * s)))
				var along: float = lerpf(RIDGE_X, EAVE.x - 0.14, float(i) / 5.0)
				hip.append(_tile(along * t, _hip_z(along) * s))
			for j: int in range(4):
				rake.append(_tile(RIDGE_X * t, gable_z * s * float(j) / 3.0))
			_tiles(b, wing, 1)
			_ridge(b, rake, 0.18)
			_ridge(b, hip, 0.18)


## 물매선 묶음을 지붕판 하나로 잇고, first번째 선부터 기왓골과 서까래를 놓는다. 이웃 판과 겹치는 첫 선은 건너뛴다.
static func _tiles(b: Builder, lines: Array[PackedVector3Array], first: int) -> void:
	var rings: Array[PackedVector3Array] = []
	for i: int in range(lines.size()):
		var line: PackedVector3Array = lines[i]
		var ring: PackedVector3Array = line.duplicate()
		for j: int in range(line.size() - 1, -1, -1):
			ring.append(line[j] + Vector3.DOWN * 0.15)
		rings.append(ring)
		if i < first:
			continue
		var eave: Vector3 = line[line.size() - 1]
		if line[0].distance_to(eave) > 0.1:
			b.tube(line, _even(line.size(), 0.075), 4, TILE)
		var plate := Vector3(clampf(eave.x * 0.72, -2.25, 2.25), 3.82, clampf(eave.z * 0.72, -1.8, 1.8))
		var tail: Vector3 = eave.lerp(plate, 0.10)
		tail.y = eave.y - 0.21
		b.beam([plate, tail], 0.09, 0.09, WOOD)
	b.loft(rings, TILE)


## 마루. 밝은 받침 위에 기와를 얹고 끝을 치켜올린다.
static func _ridge(b: Builder, path: PackedVector3Array, height: float) -> void:
	var foot := PackedVector3Array()
	var cap := PackedVector3Array()
	for p: Vector3 in path:
		foot.append(p + Vector3.UP * 0.05)
		cap.append(p + Vector3.UP * (0.09 + height * 0.5))
	b.beam(foot, 0.26, 0.10, SHADE)
	b.beam(cap, 0.17, height, TILE)
	var tip: Vector3 = cap[cap.size() - 1]
	var out: Vector3 = tip - cap[cap.size() - 2]
	out = Vector3(out.x, 0.0, out.z).normalized()
	b.beam([tip - out * 0.05, tip + out * 0.05 + Vector3.UP * (height * 0.5 + 0.06), tip + out * 0.02 + Vector3.UP * (height * 0.5 + 0.18)], 0.15, 0.12, TILE)


const COAT: Array[Vector2] = [
	Vector2(0.31, 0.46), Vector2(0.30, 0.50), Vector2(0.235, 0.78), Vector2(0.178, 1.03), Vector2(0.21, 1.22), Vector2(0.195, 1.35), Vector2(0.08, 1.45),
]
const HEAD: Array[Vector2] = [Vector2(0.42, -1.0), Vector2(0.86, -0.55), Vector2(1.0, 0.05), Vector2(0.92, 0.60), Vector2(0.55, 1.0)]
const HAT: Array[Vector2] = [Vector2(0.085, 1.628), Vector2(0.285, 1.602), Vector2(0.30, 1.614), Vector2(0.118, 1.650), Vector2(0.098, 1.772), Vector2(0.06, 1.780)]


static func _player(b: Builder) -> void:
	var cloth: Color = PAPER.darkened(0.04)
	var trunk: Transform3D = _at(Vector3.ZERO, Vector3(1.0, 1.0, 0.72))
	for s: float in [-1.0, 1.0]:
		b.block(_at(Vector3(0.105 * s, 0.0, -0.035)), Vector3(0.10, 0.085, 0.27), STRAW.darkened(0.25), 0.02)
		b.tube([Vector3(0.105 * s, 0.06, 0.02), Vector3(0.11 * s, 0.30, 0.02), Vector3(0.12 * s, 0.40, 0.0), Vector3(0.10 * s, 0.88, 0.0)], [0.050, 0.058, 0.100, 0.125], 7, cloth)
		b.tube([Vector3(0.175 * s, 1.36, 0.0), Vector3(0.285 * s, 1.12, 0.03), Vector3(0.315 * s, 0.90, -0.05)], [0.065, 0.082, 0.088], 7, cloth)
		b.turned(_at(Vector3(0.32 * s, 0.86, -0.065), Vector3(0.042, 0.06, 0.05)), PEBBLE, 6, SKIN)
		b.beam([Vector3(0.065 * s, 1.445, -0.055), Vector3(0.035 * s, 1.34, -0.150), Vector3(-0.02, 1.20, -0.162)], 0.035, 0.02, PAPER)
		b.tube([Vector3(0.088 * s, 1.615, -0.02), Vector3(0.072 * s, 1.50, -0.055), Vector3(0.0, 1.455, -0.085)], [0.006, 0.006, 0.008], 3, CINNABAR)
	b.turned(trunk, COAT, 10, INDIGO)
	b.turned(trunk, [Vector2(0.183, 0.985), Vector2(0.198, 1.0), Vector2(0.198, 1.06), Vector2(0.186, 1.075)], 10, CINNABAR)
	b.beam([Vector3(0.05, 1.03, -0.140), Vector3(0.075, 0.80, -0.205), Vector3(0.09, 0.60, -0.240)], 0.055, 0.014, CINNABAR)
	b.beam([Vector3(0.03, 1.03, -0.140), Vector3(0.0, 0.84, -0.195), Vector3(-0.01, 0.70, -0.225)], 0.050, 0.014, CINNABAR.darkened(0.12))

	b.tube([Vector3(0.0, 1.42, 0.0), Vector3(0.0, 1.50, -0.005)], [0.052, 0.048], 7, SKIN)
	b.turned(_at(Vector3(0.0, 1.565, -0.010), Vector3(0.082, 0.105, 0.092)), HEAD, 8, SKIN)
	b.beam([Vector3(0.0, 1.585, -0.096), Vector3(0.0, 1.550, -0.114)], 0.018, 0.020, SKIN)
	b.turned(_at(Vector3(0.0, 1.595, 0.024), Vector3(0.089, 0.085, 0.088)), HEAD, 8, INK)
	b.turned(_at(Vector3.ZERO), HAT, 12, INK)
	b.turned(_at(Vector3.ZERO), [Vector2(0.119, 1.650), Vector2(0.121, 1.656), Vector2(0.117, 1.682), Vector2(0.112, 1.684)], 12, CINNABAR)

	b.tube([Vector3(-0.21, 1.16, 0.20), Vector3(-0.13, 1.19, 0.21), Vector3(0.13, 1.25, 0.21), Vector3(0.21, 1.28, 0.20)], [0.045, 0.088, 0.088, 0.045], 7, STRAW.lerp(PAPER, 0.5))
	b.beam([Vector3(0.13, 1.40, -0.075), Vector3(0.03, 1.28, -0.168), Vector3(-0.12, 1.12, -0.138)], 0.040, 0.014, STRAW.darkened(0.15))


## 닫힌 입체를 삼각형으로 쌓아 두는 작업대. 모든 부재는 고리를 잇는 loft 하나로 만들어진다.
class Builder:
	var rng := RandomNumberGenerator.new()
	var layer: int = 0
	var soup := PackedVector3Array()
	var tints := PackedColorArray()
	var layers := PackedByteArray()

	func _init(key: String) -> void:
		rng.seed = hash(key)

	## 고리들을 잇고 양 끝을 막는다. 부피의 부호로 바깥면을 정하므로 고리의 회전 방향은 상관없다.
	func loft(rings: Array[PackedVector3Array], color: Color, fade: Color = Color.TRANSPARENT) -> void:
		var faces := PackedVector3Array()
		var paint := PackedColorArray()
		var sides: int = rings[0].size()
		var bands: int = rings.size() - 1
		var end: Color = fade if fade.a > 0.0 else color
		for i: int in range(bands):
			var near: PackedVector3Array = rings[i]
			var far: PackedVector3Array = rings[i + 1]
			var base: Color = color.lerp(end, float(i) / maxf(1.0, float(bands - 1)))
			for k: int in range(sides):
				var n: int = (k + 1) % sides
				var tint: Color = _vary(base)
				faces.append_array(PackedVector3Array([near[k], near[n], far[n], near[k], far[n], far[k]]))
				paint.append_array(PackedColorArray([tint, tint]))
		faces.append_array(_cap(rings[0], true))
		faces.append_array(_cap(rings[bands], false))
		for cap_color: Color in [_vary(color), _vary(end)]:
			for _t: int in range(sides - 2):
				paint.append(cap_color)

		var volume: float = 0.0
		for t: int in range(paint.size()):
			var a: Vector3 = faces[t * 3] - faces[0]
			var b: Vector3 = faces[t * 3 + 1] - faces[0]
			var c: Vector3 = faces[t * 3 + 2] - faces[0]
			volume += a.dot(b.cross(c))
		if volume < 0.0:
			faces.reverse()
			paint.reverse()
		soup.append_array(faces)
		tints.append_array(paint)
		for _t: int in range(paint.size()):
			layers.append(layer)

	## profile은 (반지름, 높이) 목록이다. rough는 세로 면마다 반지름을 흔들어 돌과 솔잎층의 결을 만든다.
	func lathe(at: Transform3D, profile: Array[Vector2], sides: int, rough: float) -> Array[PackedVector3Array]:
		var facets := PackedFloat32Array()
		for _k: int in range(sides):
			facets.append(rng.randf_range(-rough, rough))
		var rings: Array[PackedVector3Array] = []
		for p: Vector2 in profile:
			var ring := PackedVector3Array()
			for k: int in range(sides):
				var angle: float = TAU * (float(k) + 0.5) / float(sides)
				var radius: float = p.x * (1.0 + facets[k] + rng.randf_range(-rough, rough) * 0.4)
				ring.append(at * Vector3(cos(angle) * radius, p.y, sin(angle) * radius))
			rings.append(ring)
		return rings

	func turned(at: Transform3D, profile: Array[Vector2], sides: int, color: Color, rough: float = 0.0) -> void:
		loft(lathe(at, profile, sides, rough), color)

	func tube(path: PackedVector3Array, radii: PackedFloat32Array, sides: int, color: Color, rough: float = 0.0, fade: Color = Color.TRANSPARENT) -> void:
		var rings: Array[PackedVector3Array] = []
		var last: int = path.size() - 1
		var side := Vector3.ZERO
		for i: int in range(path.size()):
			var along: Vector3 = (path[mini(i + 1, last)] - path[maxi(i - 1, 0)]).normalized()
			if i == 0:
				side = along.cross(Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.BACK)
			side = (side - along * side.dot(along)).normalized()
			var over: Vector3 = along.cross(side)
			var ring := PackedVector3Array()
			for k: int in range(sides):
				var angle: float = TAU * float(k) / float(sides)
				var radius: float = radii[i] * (1.0 + rng.randf_range(-rough, rough))
				ring.append(path[i] + (side * cos(angle) + over * sin(angle)) * radius)
			rings.append(ring)
		loft(rings, color, fade)

	func beam(path: PackedVector3Array, width: float, height: float, color: Color) -> void:
		var rings: Array[PackedVector3Array] = []
		var last: int = path.size() - 1
		var right := Vector3.BACK
		for i: int in range(path.size()):
			var along: Vector3 = (path[mini(i + 1, last)] - path[maxi(i - 1, 0)]).normalized()
			var level: Vector3 = along.cross(Vector3.UP)
			if not level.is_zero_approx():
				right = level.normalized() * (-1.0 if i > 0 and level.dot(right) < 0.0 else 1.0)
			var wide: Vector3 = right * width * 0.5
			var tall: Vector3 = right.cross(along) * height * 0.5
			rings.append(PackedVector3Array([path[i] + wide + tall, path[i] - wide + tall, path[i] - wide - tall, path[i] + wide - tall]))
		loft(rings, color)

	## 모든 모서리를 깎은 상자. at은 밑면 중심이다.
	func block(at: Transform3D, size: Vector3, color: Color, bevel: float) -> void:
		var rings: Array[PackedVector3Array] = []
		for level: Vector2 in [Vector2(0.0, bevel), Vector2(bevel, 0.0), Vector2(size.y - bevel, 0.0), Vector2(size.y, bevel)]:
			var x: float = size.x * 0.5 - level.y
			var z: float = size.z * 0.5 - level.y
			var ring := PackedVector3Array()
			for corner: Vector2 in [
				Vector2(x, bevel - z), Vector2(x, z - bevel), Vector2(x - bevel, z), Vector2(bevel - x, z),
				Vector2(-x, z - bevel), Vector2(-x, bevel - z), Vector2(bevel - x, -z), Vector2(x - bevel, -z),
			]:
				ring.append(at * Vector3(corner.x, level.x, corner.y))
			rings.append(ring)
		loft(rings, color)

	static func _cap(ring: PackedVector3Array, reversed: bool) -> PackedVector3Array:
		var faces := PackedVector3Array()
		var lo: int = 0
		var hi: int = ring.size() - 1
		while hi - lo > 1:
			faces.append_array(PackedVector3Array([ring[lo], ring[lo + 1], ring[hi]]))
			lo += 1
			if hi - lo > 1:
				faces.append_array(PackedVector3Array([ring[lo], ring[hi - 1], ring[hi]]))
				hi -= 1
		if reversed:
			faces.reverse()
		return faces

	func _vary(color: Color) -> Color:
		var shift: float = rng.randf_range(-0.045, 0.045)
		return color.lightened(shift) if shift > 0.0 else color.darkened(-shift)
