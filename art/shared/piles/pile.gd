extends Node3D
## 마당에 있던 지물의 그림만 입힌다. 밑면과 낱장, 눈자락은 원래 지면을 따른다.
const Built = preload("res://art/shared/season/built.gd")
const Ink = preload("res://art/shared/season/ink.gd")
const Foliage = preload("leaves.gd")
const MOUND = preload("mound.gdshader")
const LEAF = preload("leaf.gdshader")
const WASH = preload("wash.gdshader")
const PAPER = preload("res://art/shared/hanji.png")
const BED_SIZE := Vector2(.649, .588)
const WIND := Vector2(.904, .427)  # frost/heap.gdshaderinc와 같은 골바람

var _rng := RandomNumberGenerator.new()
var _ground: RefCounted
var _snow: bool
var _phase: float
var _height: float


func _ready() -> void:
	var prop := get_parent()
	var stage: Node = prop.map
	_ground = stage.ground
	_snow = prop.row.kind == "snow"
	_rng.seed = hash(prop.id)
	_phase = _rng.randf_range(0., TAU)
	_height = _rng.randf_range(.49, .574) if _snow else _rng.randf_range(.398, .433)
	var core := _view("Mound", _bank() if _snow else _bed(), MOUND)
	if _snow:
		Ink.new().trace(core, "boulder")
	else:
		_view("Leaves", Foliage.new().scatter(_rng, _surface, _floor_at), LEAF)
	var wash := _view("Wash", _footprint(), WASH)
	wash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wash.material_override.render_priority = -6
	await Built.settle(stage, self)


func _view(label: String, mesh: ArrayMesh, shader: Shader) -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("paper", PAPER)
	if shader != LEAF:
		mat.set_shader_parameter("snow", _snow)
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = mesh
	view.material_override = mat
	add_child(view)
	return view


func _floor_at(at: Vector2) -> float:
	var p := to_global(Vector3(at.x, 0., at.y))
	return _ground.height(p.x, p.z) - p.y


func _footprint() -> ArrayMesh:
	var pad := PlaneMesh.new()
	pad.size = Vector2(2.42, 2.42)
	pad.subdivide_width = 20
	pad.subdivide_depth = 20
	var arrays := pad.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i].y = .012 + _floor_at(Vector2(points[i].x, points[i].z))
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# 눌린 속잎은 낮은 바탕으로 잇고 겉잎만 접는다. 두 겹이 같은 높이 함수를 읽는다.
func _surface(at: Vector2) -> float:
	var q := (at - .024 * WIND) / BED_SIZE
	var rise := maxf(0., 1. - q.length_squared())
	var wrinkle := .014 * sin(11. * at.x + _phase) + .011 * sin(13. * at.y - 6. * at.x)
	return _floor_at(at) + pow(rise, 1.41) * (_height + wrinkle)


func _bed() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 속잎의 바깥 한 겹은 겉잎보다 안쪽에서 땅속으로 접어 넣는다.
	for k in 9:
		for j in 28:
			var a := TAU*j/28.
			var radius := (.927 + .034 * sin(7.*a + _phase)) if k == 8 else k / 8.
			var at := .024 * WIND + Vector2.from_angle(a) * BED_SIZE * radius
			var y := _floor_at(at) - .035 if k == 8 else _surface(at) - .012
			tool.set_uv(Vector2(k / 8., 0.))
			tool.add_vertex(Vector3(at.x, y, at.y))
	_faces(tool, 9, 28, 0)
	return _finish(tool)


# 바람을 따라 부푼 마루와 밑에 접히는 그늘을 한 겹의 단면으로 빚는다.
# 단면은 반경, 높이 순이다. 어깨가 겹쳐도 낱덩이가 둥근 공으로 보이지 않도록 낮게 누른다.
const BANK := [Vector2(0.,1.), Vector2(.22,.986), Vector2(.40,.933), Vector2(.56,.837),
		Vector2(.68,.696), Vector2(.733,.565), Vector2(.758,.46),
		Vector2(.842,.31), Vector2(.938,.154), Vector2(1.,.04), Vector2(1.03,-.065)]


func _bank() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var first := _drift(tool, 0, Vector2.ZERO, Vector2(.69, .565), _height, 44)
	var side := -WIND.orthogonal()
	for sign_ in [-1., 1.]:
		var at: Vector2 = WIND * _rng.randf_range(-.26,.19) + side * (.329 * sign_)
		first = _drift(tool, first, at, Vector2(.406, .317), _rng.randf_range(.17, .245), 24)
	_drift(tool, first, -.455 * WIND, Vector2(.357,.33), .166, 24)
	return _finish(tool)


func _drift(tool: SurfaceTool, first: int, center: Vector2, width: Vector2, tall: float, steps: int) -> int:
	var seed := _rng.randf_range(0., TAU)
	for ring: Vector2 in BANK:
		for j in steps:
			var a := j * TAU / steps
			var wave := .086 * sin(3. * a + seed) + .042 * sin(5. * a - seed) + .014 * cos(8. * a + seed)
			var r := Vector2.from_angle(a) * width * ring.x * (1. + wave)
			var roll := smoothstep(.33, .57, ring.y) * (1. - smoothstep(.59, .84, ring.y))
			r.x += width.x * (.263 * ring.y + .098 * roll * maxf(0., cos(a)))
			var p := center + WIND * r.x - WIND.orthogonal() * r.y
			var rel := ring.y + ring.x * (.034 * sin(4.*a+seed) + .043 * sin(a-seed))
			var y := _floor_at(p) + tall * rel - .013
			tool.set_uv(Vector2(rel, tall))
			tool.add_vertex(Vector3(p.x, y, p.y))
	_faces(tool, BANK.size(), steps, first)
	return first + BANK.size() * steps


static func _faces(tool: SurfaceTool, rings: int, sides: int, start: int) -> void:
	for i in range(1, rings):
		for j in sides:
			var a := start + (i-1)*sides + j
			var b := start + (i-1)*sides + (j+1)%sides
			for v in [a, a+sides, b+sides]:
				tool.add_index(v)
			if i > 1:
				for v in [a, b+sides, b]:
					tool.add_index(v)


static func _finish(tool: SurfaceTool) -> ArrayMesh:
	tool.generate_normals()
	return tool.commit()
