extends Node3D
## 초의 좌표는 건물 로컬이다. 초를 든 건물만 밝히고 문·창을 통과한 빛은 실제 지면 위에 얹는다.
## 성황당과 석등은 +Z가 앞, 기도굴은 -Z가 앞이다. 문루의 초는 마루에 세우며 어느 곳도 판정은 없다.

const Ink = preload("res://art/shared/season/ink.gd")
const SHELF = preload("res://art/d/stone/slab_1.res")
const STONE = preload("res://art/d/stone/stone.tres")
const PAPER = preload("res://art/shared/hanji.png")
const FLAME = preload("res://grotto/flame.gdshader")
const REFLECT = preload("res://grotto/reflect.gdshader")
const SPILL = preload("res://grotto/spill.gdshader")
const DEEP := 1.34  # 굴 안 받침돌의 깊이(m). 걸어 들어가는 자리는 1.1 m에서 끝난다.
const WICK := 0.012
const SPAN := 0.72
# x, 초 몸통 높이, z (m)
const SHRINE := [Vector3(-0.350, 0.16, 0.09), Vector3(0.350, 0.16, 0.09)]
const LANTERN := [Vector3(0.0, 0.105, 0.0)]
const CAVE := [Vector3(-0.21, 0.15, DEEP + 0.02), Vector3(0.02, 0.23, DEEP + 0.07),
		Vector3(0.165, 0.10, DEEP + 0.045)]
# 문루의 아래층 마루. 앞 난간 안쪽, 가운데 두 살 사이에 놓는다.
const MARU := [Vector3(-0.20, 0.435, 0.016), Vector3(0.01, 0.574, -0.035), Vector3(0.185, 0.38, 0.04)]
enum Site { SHRINE_BOX = 1, STONE_LAMP, GROTTO, GATE_HALL }

var _lit := true
var _flames: Array[MeshInstance3D] = []
var _coats: Dictionary[ShaderMaterial, Vector4] = {}  # 채색할 부재마다 심지의 로컬 좌표를 기억한다.
var _bounce: ShaderMaterial
var _spill: MeshInstance3D
var _lamp: OmniLight3D


## 한 건물의 초를 함께 켠다. 촛대와 받침돌은 남기고, 돌을 집었다 놓아도 같은 반사광을 쓴다.
func set_lit(on: bool) -> void:
	_lit = on
	for fire in _flames:
		fire.visible = on
	if _spill:
		_spill.visible = on
	if _lamp:
		_lamp.visible = on
	for coat in _coats:
		coat.set_shader_parameter("candle", _coats[coat] if on else Vector4.ZERO)
	if _bounce:
		_bounce.set_shader_parameter("count", _flames.size() if on else 0)


func is_lit() -> bool:
	return _lit


static func shrine(house: Node3D, stage: Node, seat: float) -> void:
	var candles := new()
	candles._place(house, stage, Site.SHRINE_BOX, SHRINE, seat)


static func lantern(lamp: Node3D, stage: Node) -> void:
	var candles := new()
	candles._place(lamp, stage, Site.STONE_LAMP, LANTERN, 1.638)


## 세 자루가 마루와 현판에 드리우는 빛의 중심은 세 심지의 평균이다.
static func maru(tower: Node3D, board: MeshInstance3D) -> void:
	var candles := new()
	candles.name = "Candles"
	tower.add_child(candles)
	candles.position = Vector3(0, 14.536, 4.91)
	candles.scale = Vector3(1.75, 1.0, 1.75)
	candles._stand(MARU, 0.0, null)
	var center := Vector3.ZERO
	for fire in candles._flames:
		center += candles.transform * fire.position
	center = center / candles._flames.size() + Vector3.UP * 0.04
	for part: MeshInstance3D in [tower.get_node(^"Maru"), tower.get_node(^"Rails"), board]:
		var tip := part.transform.affine_inverse() * center
		var paint := part.get_surface_override_material(0) as ShaderMaterial
		candles._coats[paint] = Vector4(tip.x, tip.y, tip.z, Site.GATE_HALL)
	candles._finish()


static func cave(den: Node3D, stage: Node, floor_y: float) -> void:
	var candles := new()
	candles._place(den, stage, Site.GROTTO, CAVE, floor_y + 0.18)
	# A~C의 FirstLight만 인물까지 비춘다. 같은 맵에서 모닥불과 함께 등 네 개를 나눠 쓴다.
	if stage and stage.has_node(^"Pieces/ground/Skin/FirstLight"):
		var lamp := OmniLight3D.new()
		lamp.omni_range = 6.0
		lamp.light_energy = 0.7
		lamp.light_specular = 0.0
		lamp.position = Vector3(0.0, floor_y + 0.75, DEEP - 0.42)
		var at := den.global_position
		lamp.set_meta(&"den", Vector4(at.x, at.y, at.z, den.global_rotation.y))
		candles._lamp = lamp
		candles.add_child(lamp)


func _place(host: Node3D, stage: Node, site: Site, sticks: Array, seat: float) -> void:
	name = "Candles"
	host.add_child(self)
	var bed := _shelf(seat) if site == Site.GROTTO else null
	_stand(sticks, seat, bed)
	if bed:
		$Shelf.material_overlay = reflection()
	var flame: Vector3 = $Flame2.position if bed else $Flame1.position
	var wick := Vector4(absf(flame.x), flame.y + 0.04, flame.z, site)
	# 불과 같은 좌표계에서 채색하는 부재만 받는다. 바깥 산, 처마 위, 돌을 집은 뒤의 빈 자리에는 번지지 않는다.
	var parts: Array
	match site:
		Site.SHRINE_BOX: parts = [host.get_node(^"Timber"), host.get_node(^"Maru")]
		Site.STONE_LAMP: parts = [host.get_node(^"Stone")]
		Site.GROTTO: parts = [host.get_node(^"Granite/Rock")]
	for part: MeshInstance3D in parts:
		_coats[part.get_surface_override_material(0) as ShaderMaterial] = wick
	if stage:
		_pool(stage, site)
	_finish()


func _finish() -> void:
	for part: GeometryInstance3D in get_children():
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = 70.0
	set_lit(_lit)
	add_to_group(&"fire_sources")


func _shelf(seat: float) -> TriangleMesh:
	var shelf := MeshInstance3D.new()
	shelf.name = "Shelf"
	shelf.mesh = SHELF
	var box := SHELF.get_aabb()
	shelf.scale = Vector3(0.86, 0.30, 0.38) / box.size
	shelf.position = -box.get_center() * shelf.scale + Vector3(0.0, seat - 0.15, DEEP)
	var stone := STONE.duplicate() as ShaderMaterial
	Ink.new().back(stone)
	shelf.material_override = stone
	shelf.set_meta(&"indoors", true)
	add_child(shelf)
	# 촛농의 원점에서 본 받침돌 표면. 세 초가 서로 다른 높이와 기울기에 놓인다.
	var surface := TriangleMesh.new()
	surface.create_from_faces(shelf.transform.translated(Vector3.DOWN * seat) * SHELF.get_faces())
	return surface


# 가장 가까운 돌 두 종류에만 실제 심지 위치를 넘긴다. 돌이 선반을 떠나면 반사광을 뗀다.
func reflection() -> ShaderMaterial:
	if _bounce:
		return _bounce
	var lights := PackedVector3Array()
	for fire in _flames:
		lights.append(fire.global_position + Vector3.UP * 0.04)
	_bounce = ShaderMaterial.new()
	_bounce.shader = REFLECT
	_bounce.set_shader_parameter("count", lights.size() if _lit else 0)
	lights.resize(3)
	_bounce.set_shader_parameter("wicks", lights)
	return _bounce


static func _height(bed: TriangleMesh, x: float, z: float) -> float:
	if not bed:
		return 0.0
	var hit := bed.intersect_ray(Vector3(x, 0.08, z), Vector3.DOWN)
	return hit.position.y


func _stand(sticks: Array, seat: float, bed: TriangleMesh) -> void:
	var wax := MeshInstance3D.new()
	wax.name = "Wax"
	wax.mesh = _sticks(sticks, bed)
	wax.position.y = seat
	var tallow := StandardMaterial3D.new()
	tallow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tallow.vertex_color_use_as_albedo = true
	tallow.vertex_color_is_srgb = true
	tallow.disable_fog = true
	wax.material_override = tallow
	add_child(wax)

	# 불꽃과 바닥빛은 발광색을 직접 쓴다. 그물에 붙여 계절별 표면 채색과 분리한다.
	var glow := ShaderMaterial.new()
	glow.shader = FLAME
	var card := QuadMesh.new()
	card.size = Vector2(SPAN, SPAN)
	card.material = glow
	for i in sticks.size():
		var stick: Vector3 = sticks[i]
		var fire := MeshInstance3D.new()
		fire.name = "Flame%d" % (i + 1)
		fire.mesh = card
		fire.extra_cull_margin = SPAN * 0.5
		fire.position = Vector3(stick.x, seat + _height(bed, stick.x, stick.z) + stick.y + WICK, stick.z)
		add_child(fire)
		_flames.append(fire)


# 바닥빛은 건물의 열린 쪽으로만 뻗고, 기도굴의 돌바닥 위와 먹선 아래에 그린다.
func _pool(stage: Node, site: Site) -> void:
	var plane := PlaneMesh.new()
	var center := 0.0
	match site:
		Site.SHRINE_BOX:
			plane.size = Vector2(3.6, 2.8)
			center = 1.4
		Site.STONE_LAMP:
			plane.size = Vector2(5.4, 5.4)
		Site.GROTTO:
			plane.size = Vector2(6.6, 7.6)
			center = -2.0
	plane.subdivide_width = ceili(plane.size.x * 6.0)
	plane.subdivide_depth = ceili(plane.size.y * 6.0)
	var arrays := plane.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i].z += center
		var p := to_global(points[i])
		points[i].y = stage.ground.height(p.x, p.z) - p.y + 0.027
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var paint := ShaderMaterial.new()
	paint.shader = SPILL
	paint.render_priority = -6
	paint.set_shader_parameter("paper", PAPER)
	paint.set_shader_parameter("site", int(site))
	# 굴의 밤빛은 FirstLight가 이미 땅을 물들인다.
	var night := stage.has_node(^"Pieces/ground/Skin/FirstLight")
	var gain := 1.0 if stage.data.map in "jkl" else 0.66
	if night:
		gain = 0.40 if site == Site.GROTTO else 1.12
	paint.set_shader_parameter("strength", gain)
	mesh.surface_set_material(0, paint)
	_spill = MeshInstance3D.new()
	_spill.name = "Spill"
	_spill.mesh = mesh
	add_child(_spill)


# 한 받침의 초와 심지를 한 그물로 짓는다. 윗동은 꿀빛, 밑동은 굳은 촛농이다.
static func _sticks(sticks: Array, bed: TriangleMesh) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 12
	var n := 0
	for stick: Vector3 in sticks:
		var bottom := _height(bed, stick.x, stick.z)
		var rings := [
			Vector2(0.047, 0.0), Vector2(0.034, 0.014), Vector2(0.027, 0.035),
			Vector2(0.026, stick.y - 0.006), Vector2(0.022, stick.y), Vector2(0.003, stick.y - 0.004),
			Vector2(0.002, stick.y + WICK), Vector2(0.0, stick.y + WICK),
		]
		for ring: Vector2 in rings:
			var warm := smoothstep(0.0, 1.0, ring.y / stick.y)
			for i in SIDES:
				var way := Vector2.from_angle(TAU * i / SIDES)
				var tint := Color(0.58, 0.37, 0.23).lerp(Color(1.0, 0.88, 0.63), warm)
				if ring.x <= 0.003:
					tint = Color(0.25, 0.10, 0.04)
				st.set_color(tint)
				var v := Vector3(stick.x + way.x * ring.x, bottom + ring.y, stick.z + way.y * ring.x)
				if bed and ring.y == 0.0:
					v.y = _height(bed, v.x, v.z) - 0.002
				st.add_vertex(v)
		for r in rings.size() - 1:
			for i in SIDES:
				var a := n + r * SIDES + i
				var b := n + r * SIDES + (i + 1) % SIDES
				for k: int in [a, b, a + SIDES, b, b + SIDES, a + SIDES]:
					st.add_index(k)
		n += rings.size() * SIDES
	return st.commit()
