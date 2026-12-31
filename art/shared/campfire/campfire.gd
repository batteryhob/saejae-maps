extends Node3D
## 마당에 놓는 모닥불. 불을 끄면 지면을 따라 얹은 장작과 재만 남는다.
const Wood = preload("res://art/shared/campfire/wood.gd")
const Ink = preload("res://art/shared/season/ink.gd")
const BARK = preload("res://art/shared/campfire/wood.gdshader")
const ASH = preload("res://art/shared/campfire/ash.gdshader")
const FLAME = preload("res://art/shared/campfire/flame.gdshader")
const SPARK = preload("res://art/shared/campfire/sparks.gdshader")
const PAPER = preload("res://art/shared/hanji.png")
const FIRE_SCALE := Vector3.ONE * 1.05

@export var starts_lit := true

static var _timber: ArrayMesh
var _wood: ShaderMaterial
var _soot: ShaderMaterial
var _fire: Node3D


func _ready() -> void:
	var stage := get_parent()
	while stage and not stage.is_in_group(&"map"):
		stage = stage.get_parent()
	if not stage:
		return
	var p := global_position
	global_position.y = stage.ground.height(p.x, p.z)
	var up: Vector3 = stage.ground.normal(p.x, p.z)
	var stack := Node3D.new()
	stack.name = "Stack"
	stack.rotation.y = deg_to_rad(19.0)
	add_child(stack)
	if not _timber:
		_timber = Wood.stack()
	var logs := MeshInstance3D.new()
	logs.name = "Logs"
	logs.mesh = _timber
	_wood = _paint(BARK)
	logs.material_override = _wood
	stack.add_child(logs)
	logs.global_basis = Basis(Quaternion(Vector3.UP, up)) * stack.global_basis
	logs.scale = FIRE_SCALE
	Ink.new().trace(logs, "boulder")
	_soot = _paint(ASH)
	_soot.render_priority = -6
	_view(stack, "Ash", _bed(stack, stage), _soot)
	_fire = Node3D.new()
	_fire.name = "Fire"
	# 장작과 불길만 함께 키운다. 재는 원래 범위로 지면을 따라간다.
	_fire.scale = FIRE_SCALE
	stack.add_child(_fire)
	var flame := QuadMesh.new()
	flame.size = Vector2(1.70, 1.80)
	_view(_fire, "Flame", flame, _paint(FLAME)).position.y = .225
	_view(_fire, "Cinders", _flecks(), _paint(SPARK))
	# FirstLight는 처음 등록한 등 하나의 가시성을 읽어 지면과 지물에 빛을 칠한다.
	var lamp := OmniLight3D.new()
	lamp.name = "Light"
	lamp.omni_range = 8.
	lamp.light_color = Color(1.0, 0.66, 0.34)
	lamp.light_energy = .9
	lamp.light_specular = 0.
	lamp.position.y = 1.
	_fire.add_child(lamp)
	set_lit(starts_lit)
	add_to_group(&"fire_sources")


func set_lit(on: bool) -> void:
	_fire.visible = on
	_wood.set_shader_parameter("heat", float(on))
	_soot.set_shader_parameter("heat", float(on))


func is_lit() -> bool:
	return _fire.visible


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
		points[i].y = .012 + stage.ground.height(p.x, p.z) - p.y
	arrays[Mesh.ARRAY_VERTEX] = points
	var ash := ArrayMesh.new()
	ash.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return ash


# 떠오르는 작은 불티는 한 번에 그린다. 위치와 소멸 시점은 셰이더가 계산한다.
static func _flecks() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 14:
		tool.set_uv2(Vector2(fmod((i+1)*.61803,1.), fmod((i+1)*.3441,1.)))
		for corner: Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
			tool.set_uv(corner)
			tool.add_vertex(Vector3(corner.x-.5,corner.y-.5,0.) * .001)
	return tool.commit()
