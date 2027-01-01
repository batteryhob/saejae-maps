extends MultiMeshInstance3D
## 2스테이지(D–F)의 낙화와 봄볕. 세 맵의 공중 꽃잎은 이것 하나가 띄운다. 땅에 떨어진 꽃잎은 field.gd와 landscape.gd가 깐다.
## 심은 벚나무 자리를 읽어 그 둘레와 바람이 가는 쪽에 짙게 날린다. 움직임은 셰이더가 맡고 매 프레임 할 일은 없다.
## art/{d,e,f}/ground.tscn에서 나무를 심는 마디 다음에 놓는다. 충돌, 시야 판정, 저장과 무관하다.

const Landscape := preload("res://art/shared/season/landscape.gd")
const Wind := preload("res://art/shared/season/wind.gd")
const PAINT := preload("res://art/shared/season/firstlight/flying_petals.gdshader")
const PAPER := preload("res://art/shared/hanji.png")
const ROOM := Vector3(44.0, 15.0, 44.0)  # 꽃잎이 도는 상자(m). 카메라가 가운데다
const COUNT := 8800  # 땅과 벼랑이 화면을 거의 막는 골이라 트인 공기에는 이 가운데 수십 장만 보인다
const BESIDE := Vector3(20.0, 9.0, 20.0)  # 걷는 이의 곁을 지나는 꽃잎의 상자(m)
const NEAR := 2100  # 그 상자의 꽃잎. 모양과 뒤집힘이 보이는 거리라 날린다는 느낌은 이 수가 정한다
const CELL := 4.0  # bloom 한 칸(m)
const SPREAD := 11.0  # 한 그루의 꽃잎이 퍼지는 폭(m)
const LEE := Wind.WAY * 6.0  # 바람에 밀린 만큼(m)
const EVERYWHERE := 0.62  # 벚나무가 멀어도 날리는 몫
const ROOF := 4.2  # 기도굴 안으로는 날아들지 않는다(m)

# 사람과 지물에 닿는 볕과 그늘의 빛깔. 칠한 산수는 제 셰이더가 빛깔을 정하므로 반응하지 않는다.
const SUN := Color(1.000, 0.931, 0.779)
const SHADE := Color(0.856, 0.897, 1.000)

@export var grove: NodePath  # 심은 나무를 tree_rows로 들고 있는 마디

@onready var _grove := get_node(grove)


func _ready() -> void:
	top_level = true
	transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -4096.0, Vector3.ONE * 8192.0)  # 자리는 셰이더가 정한다


func _process(_delta: float) -> void:
	if _grove.tree_rows.is_empty():
		return  # 아직 심는 중이다
	set_process(false)
	var paint := ShaderMaterial.new()
	paint.shader = PAINT
	paint.set_shader_parameter("paper", PAPER)
	paint.set_shader_parameter("room", ROOM)
	paint.set_shader_parameter("beside", BESIDE)
	paint.set_shader_parameter("near_count", NEAR)
	_bloom(paint)
	var stage := get_parent()
	while not stage.is_in_group(&"map"):
		stage = stage.get_parent()
	paint.set_shader_parameter("roofs", _roofs(stage))
	material_override = paint
	multimesh = _flight()
	_warm(stage)


func _roofs(stage: Node) -> PackedVector4Array:
	var roofs := PackedVector4Array()
	for part: Node3D in stage.get_node(^"Pieces").get_children():
		if part.get_meta("kind", "") == "cave":
			var heart: Vector3 = stage.anchor(part.get_meta("id"))
			roofs.append(Vector4(heart.x, heart.y + 1.6, heart.z, ROOF))
	roofs.resize(4)
	return roofs


func _warm(stage: Node) -> void:
	for node: Node in stage.get_node(^"Sky").get_children():
		if node is WorldEnvironment:
			node.environment.ambient_light_color = SHADE
			node.environment.ambient_light_energy *= _full(SHADE)
		elif node is DirectionalLight3D:
			var tint := SUN if node.shadow_enabled else SHADE
			node.light_color = tint
			node.light_energy *= _full(tint)


## 빛깔을 입혀 줄어드는 빛의 양을 되돌리는 배율. 사람이 전보다 어두워지지 않게 한다.
static func _full(tint: Color) -> float:
	return 1.0 / tint.srgb_to_linear().get_luminance()


func _flight() -> MultiMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("saejae-blossom")
	var flight := MultiMesh.new()
	flight.transform_format = MultiMesh.TRANSFORM_3D
	flight.use_custom_data = true
	flight.mesh = Landscape.petal()
	flight.instance_count = NEAR + COUNT
	for i in flight.instance_count:
		var turn := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.048, 0.084))
		var spot := Vector3(rng.randf(), rng.randf(), rng.randf()) * (BESIDE if i < NEAR else ROOM)
		flight.set_instance_transform(i, Transform3D(turn, spot))
		flight.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	return flight


func _bloom(paint: ShaderMaterial) -> void:
	var stands := PackedVector2Array()
	for rows: Dictionary in _grove.tree_rows.values():
		for model: String in rows:
			if model.begins_with("cherry_"):
				for pose: Transform3D in rows[model]:
					stands.append(Vector2(pose.origin.x, pose.origin.z) + LEE)
	if stands.is_empty():
		push_error("blossom: 벚나무가 없어 꽃잎을 띄우지 않는다")
		return
	var area := Rect2(stands[0], Vector2.ZERO)
	for at: Vector2 in stands:
		area = area.expand(at)
	area = area.grow(SPREAD * 3.0)
	var size := Vector2i((area.size / CELL).ceil())
	area.size = Vector2(size) * CELL
	var heap := PackedFloat32Array()
	heap.resize(size.x * size.y)
	for at: Vector2 in stands:
		var heart := (at - area.position) / CELL
		var reach := SPREAD * 2.2 / CELL
		for z in range(maxi(int(heart.y - reach), 0), mini(int(heart.y + reach) + 1, size.y)):
			for x in range(maxi(int(heart.x - reach), 0), mini(int(heart.x + reach) + 1, size.x)):
				var far := (Vector2(x, z) + Vector2.ONE * 0.5 - heart).length() * CELL / SPREAD
				heap[z * size.x + x] += exp(-far * far)
	var map := Image.create(size.x, size.y, false, Image.FORMAT_RF)
	for z in size.y:
		for x in size.x:
			map.set_pixel(x, z, Color(1.0 - (1.0 - EVERYWHERE) * exp(-heap[z * size.x + x]), 0.0, 0.0))
	paint.set_shader_parameter("bloom", ImageTexture.create_from_image(map))
	paint.set_shader_parameter("bloom_bounds", Vector4(area.position.x, area.position.y, area.size.x, area.size.y))
