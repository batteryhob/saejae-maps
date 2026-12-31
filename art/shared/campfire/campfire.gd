extends Node3D
## 모닥불의 외형. 발차기 방향과 8초 재점화 판정은 원래 fire 조각이 맡는다.
const Wood = preload("res://art/shared/campfire/wood.gd")
const Ink = preload("res://art/shared/season/ink.gd")
const BARK = preload("res://art/shared/campfire/wood.gdshader")
const ASH = preload("res://art/shared/campfire/ash.gdshader")
const FLAME = preload("res://art/shared/campfire/flame.gdshader")
const SPARK = preload("res://art/shared/campfire/sparks.gdshader")
const PAPER = preload("res://art/shared/hanji.png")
static var _timber: ArrayMesh
var _wood: ShaderMaterial
var _soot: ShaderMaterial
var _fire: Node3D
var _burst: Node3D
var _wave: Tween


func _ready() -> void:
	var prop := get_parent()
	var stage: Node = prop.map if "map" in prop else null
	# 발차기 때 부모가 -Z를 튈 방향으로 돌린다. 장작과 재는 땅에 남고 불씨만 따라간다.
	var stack := Node3D.new()
	stack.name = "Stack"
	add_child(stack)
	stack.top_level = true
	stack.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(19.0)), global_position)
	var up := Vector3.UP
	if stage:
		var p := stack.global_position
		up = stage.ground.normal(p.x, p.z)
		stack.global_position.y = stage.ground.height(p.x, p.z)
	if not _timber:
		_timber = Wood.stack()
	var logs := MeshInstance3D.new()
	logs.name = "Logs"
	logs.mesh = _timber
	_wood = _paint(BARK)
	logs.material_override = _wood
	stack.add_child(logs)
	logs.global_basis = Basis(Quaternion(Vector3.UP, up)) * stack.global_basis
	Ink.new().trace(logs, "boulder")
	_soot = _paint(ASH)
	_soot.render_priority = -6
	_view(stack, "Ash", _bed(stack, stage), _soot)
	_fire = Node3D.new()
	_fire.name = "Fire"
	stack.add_child(_fire)
	var flame := QuadMesh.new()
	flame.size = Vector2(1.70, 1.80)
	_view(_fire, "Flame", flame, _paint(FLAME)).position.y = .225
	_view(_fire, "Cinders", _flecks(14), _paint(SPARK))
	# FirstLight는 처음 등록한 등 하나의 가시성을 읽어 지면과 지물에 빛을 칠한다.
	var lamp := OmniLight3D.new()
	lamp.name = "Light"
	lamp.omni_range = 8.
	lamp.light_energy = .9
	lamp.light_specular = 0.
	lamp.position.y = 1.
	_fire.add_child(lamp)
	_burst = Node3D.new()
	_burst.name = "Sparks"
	_burst.position.y = .12
	_burst.hide()
	add_child(_burst)
	if stage:
		prop.kick_effect.connect(_on_kick)
		var spark := _paint(SPARK)
		spark.set_shader_parameter("kicked", true)
		var mesh := _flecks(1)
		mesh.surface_set_material(0, spark)
		for far: float in [.45, .72, 1.]:
			for side: float in [-1., -.5, 0., .5, 1.]:
				var ember := MeshInstance3D.new()
				ember.mesh = mesh
				ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				ember.extra_cull_margin = .2
				ember.position = Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(side * prop.SPREAD_DEG)) * prop.REACH * far
				_burst.add_child(ember)


func on_state(state: String) -> void:
	_fire.visible = state == "lit"
	_wood.set_shader_parameter("heat", float(_fire.visible))
	_soot.set_shader_parameter("heat", float(_fire.visible))


func _on_kick(active: bool) -> void:
	if _wave:
		_wave.kill()
	if not active:
		_burst.hide()
		return
	_burst.scale = Vector3.ONE
	var space := get_world_3d().direct_space_state
	for fleck: Node3D in _burst.get_children():
		fleck.position.y = 0.
		var at := to_global(fleck.position)
		var reach := Vector3.UP * fleck.position.length()
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + reach, at - reach, 1))
		if not hit.is_empty():
			fleck.position.y = to_local(hit.position).y
	_wave = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_burst.show()
	_wave.tween_property(_burst, ^"scale", Vector3.ONE, .3).from(Vector3.ONE * .05)
	_wave.tween_interval(.9)
	_wave.tween_callback(_burst.hide)


static func _paint(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	if shader != SPARK:
		mat.set_shader_parameter("paper", PAPER)
	return mat


# 계절 명암을 타지 않는 불길과 재는 메시의 자체 재질을 쓴다.
static func _view(parent: Node3D, label: String, mesh: Mesh, paint: ShaderMaterial) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	if mesh is QuadMesh:
		mesh.material = paint
	else:
		mesh.surface_set_material(0, paint)
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.extra_cull_margin = 1.8
	parent.add_child(part)
	return part


static func _bed(stack: Node3D, stage: Node) -> ArrayMesh:
	var plane := PlaneMesh.new()
	# 장작 밑동에서 퍼지는 바림까지 덮고, 비탈에서는 약 10 cm 간격으로 바닥을 따른다.
	plane.size = Vector2(2.56, 2.56)
	plane.subdivide_width = 24
	plane.subdivide_depth = 24
	var arrays := plane.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		var p := stack.to_global(points[i])
		points[i].y = .012 + (stage.ground.height(p.x, p.z) - p.y if stage else 0.)
	arrays[Mesh.ARRAY_VERTEX] = points
	var ash := ArrayMesh.new()
	ash.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return ash


# 떠오르는 작은 불티는 한 번에 그린다. 위치와 소멸 시점은 셰이더가 계산한다.
static func _flecks(count: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		tool.set_uv2(Vector2(fmod((i+1)*.61803,1.), fmod((i+1)*.3441,1.)))
		for corner: Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
			tool.set_uv(corner)
			tool.add_vertex(Vector3(corner.x-.5,corner.y-.5,0.) * .001)
	return tool.commit()
