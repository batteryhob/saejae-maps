extends Node3D
## 5스테이지(M–O)에 날리는 눈. 적설과 같은 단계(frost.gd의 level) 하나를 따라 오를수록, 맵을 넘을수록 세진다.
## M은 비껴 내려앉는 함박눈, N은 바람에 쓸려 날리는 눈, O는 옆으로 쓸고 가는 눈보라와 땅을 기는 눈가루다. 눈구름도 함께 닫힌다.
## 눈송이는 세계에 붙어 있고 카메라 둘레의 상자 안에서만 되풀이해 그린다. 지형, 판정, 카메라, HUD는 읽기만 한다.

const Frost := preload("res://art/shared/season/frost/frost.gd")
const Soak := preload("res://art/shared/season/soak.gd")
const Wind := preload("res://art/shared/season/wind.gd")
const FLAKE := preload("res://art/shared/season/frost/flake.gdshader")
const SKIFF := preload("res://art/shared/season/frost/skiff.gdshader")
const VEIL := preload("res://art/shared/season/frost/veil.gdshader")
const PLUME := preload("res://art/shared/season/frost/plume.gdshader")
const PAPER := preload("res://art/shared/hanji.png")
# 단계 1에서 떠 있는 수. 낮은 단계에서는 셰이더가 덜 그리므로 관문 앞뒤가 이어진다
const FLAKES := 8000
const BLOTS := 260  # 렌즈 가까이 스치는 굵고 묽은 송이
const SKIFFS := 280  # 땅을 기는 눈가루. M의 젖은 눈은 마루에서야 조금 날린다
const VEILS := 49  # 벼랑 사이를 지나는 눈발의 장막. 상자 위아래 면 앞에서 스러지는 몫(15%)까지 센 수
const PLUMES := 140  # 마루에서 바람 쪽으로 뜯겨 나가는 눈
const PACE := Vector2(0.9, 11.5)  # 적설 단계 0과 1에서 바람의 빠르기(m/s)
const FALL := Vector2(1.15, 2.6)  # 내려앉는 빠르기(m/s)
const SWAY := Vector2(0.9, 2.1)  # 수관이 흔들리는 폭. 재질의 wind에 넘긴다
const LAID := 1.5  # 풀은 이만큼 누우면 더 눕지 않는다
const CREST_STEP := 9  # 마루를 찾는 칸(m)
const ROOF := 4.2  # 기도굴 안으로는 눈이 들지 않는다(m)
const CLOSE := 0.02  # 눈구름을 다시 칠하는 걸음. 하늘은 바뀔 때마다 새로 구워지므로 드문드문 바꾼다

var gale := 0.0  # 지금 자리의 단계. 걸음보다 천천히 따라간다
var gust := 1.0  # 바람이 몰아쳤다 잦아드는 몫

var _stage: Node3D
var _grove: Node
var _soak: Soak  # 보조광을 받을 그림을 가른다
var _paints: Array[ShaderMaterial] = []
var _boughs: Array[ShaderMaterial] = []
var _herbs: Array[ShaderMaterial] = []
var _known := -1
var _cloud := -1.0
var _blown := Vector3.ZERO
var _time := 0.0


func _ready() -> void:
	set_process(false)
	var node := get_parent()
	while node and not node.is_in_group(&"map"):
		node = node.get_parent()
	_stage = node as Node3D
	if _stage == null or not _stage.data.map in Frost.RISE:
		push_error("flurry: 눈이 오는 맵이 아니다")
		return
	if get_tree().has_method(&"plan_sites"):
		return  # 심을 자리만 재는 도구에는 눈을 뿌리지 않는다
	if not _stage.snapshot().playable:
		await _stage.playable
	if not is_inside_tree():
		return  # 같은 신호를 먼저 받은 쪽이 맵을 떠났다
	_grove = get_parent().get_node(^"SeasonStudy")
	global_transform = Transform3D.IDENTITY
	var map: String = _stage.data.map
	_sow("Flakes", FLAKE, 1, _scatter(FLAKES), 6)
	var blots := _sow("Blots", FLAKE, 1, _scatter(BLOTS), 7)
	for row: Array in [["box", Vector3(11, 7, 11)], ["lead", 4.5], ["grain", 1.0]]:
		blots.set_shader_parameter(row[0], row[1])
	_sow("Skiffs", SKIFF, 9, _scatter(SKIFFS), 4)
	_sow("Veils", VEIL, 6, _scatter(VEILS), 3)
	_sow("Plumes", PLUME, 8, _crests(PLUMES), 2)
	gale = Frost.level(map, _stage.player.global_position.y)
	_soak = Soak.new(_stage)
	set_process(true)
	_process(0.0)


func _process(delta: float) -> void:
	_soak.gather()
	var at: Vector3 = _stage.player.global_position
	gale = lerpf(gale, Frost.level(_stage.data.map, at.y), 1.0 - exp(-0.8 * delta))
	_time += delta
	# 긴 숨 두 개가 겹칠 때만 크게 몰아친다. 단계가 높을수록 숨의 차이가 크다
	var breath := 0.5 + 0.5 * sin(0.61 * _time + 1.2 * sin(0.23 * _time))
	var burst := smoothstep(0.55, 1.0, breath) * (0.6 + 0.4 * sin(0.37 * _time + 2.0))
	gust = 1.0 + gale * (0.62 * burst - 0.24 * (1.0 - breath))
	var speed := lerpf(PACE.x, PACE.y, pow(gale, 1.45)) * gust
	var veer := 0.16 * sin(0.29 * _time) * gale
	var way := Vector3(Frost.BLOW.x, 0.0, Frost.BLOW.y).rotated(Vector3.UP, veer)
	var pace := way * speed + Vector3.DOWN * lerpf(FALL.x, FALL.y, gale)
	_blown += pace * delta
	for paint in _paints:
		paint.set_shader_parameter("blown", _blown)
		paint.set_shader_parameter("pace", pace)
		paint.set_shader_parameter("gale", clampf(gale * gust, 0.0, 1.35))
		paint.set_shader_parameter("traveller", at)
	if not _grove.built:
		return
	_grove.frost.follow(at)
	_shake()
	var cloud := Frost.cloud(gale)
	if absf(cloud - _cloud) > CLOSE:
		_cloud = cloud
		_grove.frost.cover(cloud)


## 가지는 돌풍을 따라 크게 흔들리고 마른 풀은 눕는다. 걷다가 새로 서는 나무와 풀의 재질도 챙긴다.
func _shake() -> void:
	if _grove.paints.size() != _known:
		_known = _grove.paints.size()
		_boughs.clear()
		_herbs.clear()
		for paint: ShaderMaterial in _grove.paints.values():
			if Wind.moves(paint):
				(_herbs if paint.shader.code.contains("meadow.gdshaderinc") else _boughs).append(paint)
	var wind := lerpf(SWAY.x, SWAY.y, gale) * lerpf(1.0, gust, 0.6)
	for paint in _boughs:
		paint.set_shader_parameter("wind", wind)
	for paint in _herbs:
		paint.set_shader_parameter("wind", minf(wind, LAID))


## 상자 안의 0~1. 셰이더가 카메라 둘레에 편다.
func _scatter(count: int) -> PackedVector3Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("saejae-flurry:%d" % count)
	var out := PackedVector3Array()
	for i in count:
		out.append(Vector3(rng.randf(), rng.randf(), rng.randf()))
	return out


## 바람이 넘어가며 뚝 떨어지는 마루. 지면의 높이만 읽어 떨어지는 폭이 큰 자리부터 고른다.
func _crests(count: int) -> PackedVector3Array:
	var ground = _stage.ground
	var bounds: Rect2 = _stage.data.bounds
	var rows := []
	for z in range(int(bounds.position.y) + 12, int(bounds.end.y) - 12, CREST_STEP):
		for x in range(int(bounds.position.x) + 12, int(bounds.end.x) - 12, CREST_STEP):
			var p := Vector2(x, z)
			var y: float = ground.height(p.x, p.y)
			var lee := p + Frost.BLOW * 11.0
			var from := p - Frost.BLOW * 7.0
			var drop: float = y - ground.height(lee.x, lee.y)
			if drop > 7.0 and y > ground.height(from.x, from.y) - 1.5:
				rows.append([drop, Vector3(p.x, y, p.y)])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out := PackedVector3Array()
	for row: Array in rows.slice(0, count):
		out.append(row[1])
	return out


## 바람 쪽으로 cells칸 이어진 띠 한 장. 꼭짓점의 자리는 셰이더가 정한다.
func _card(cells: int) -> ArrayMesh:
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	var order := PackedInt32Array()
	for i in cells + 1:
		for side in 2:
			points.append(Vector3.ZERO)
			uv.append(Vector2(float(i) / cells, side))
		if i < cells:
			var a := i * 2
			order.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var rows := []
	rows.resize(Mesh.ARRAY_MAX)
	rows[Mesh.ARRAY_VERTEX] = points
	rows[Mesh.ARRAY_TEX_UV] = uv
	rows[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, rows)
	return mesh


func _sow(title: String, shader: Shader, cells: int, spots: PackedVector3Array, order: int) -> ShaderMaterial:
	if spots.is_empty():
		return null
	var ground = _stage.ground
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.render_priority = order
	paint.set_shader_parameter("paper", PAPER)
	if shader == SKIFF:
		var size: Vector2i = ground.size
		paint.set_shader_parameter("field", ImageTexture.create_from_image(
				Image.create_from_data(size.x, size.y, false, Image.FORMAT_RF, ground.heights.to_byte_array())))
		paint.set_shader_parameter("field_map", Vector3(ground.origin.x, ground.origin.y, 1.0 / ground.cell))
	elif shader == FLAKE:
		paint.set_shader_parameter("roofs", _roofs())
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("saejae-flurry:" + title)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = _card(cells)
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, spots[i]))
		many.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	var drawn := MultiMeshInstance3D.new()
	drawn.name = title
	drawn.multimesh = many
	drawn.material_override = paint
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drawn.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)  # 꼭짓점은 셰이더가 놓는다
	add_child(drawn)
	_paints.append(paint)
	return paint


func _roofs() -> PackedVector4Array:
	var roofs := PackedVector4Array()
	for part: Node3D in _stage.get_node("Pieces").get_children():
		if part.get_meta("kind", "") == "cave":
			var heart: Vector3 = _stage.anchor(part.get_meta("id"))
			roofs.append(Vector4(heart.x, heart.y + 1.6, heart.z, ROOF))
	roofs.resize(4)
	return roofs
