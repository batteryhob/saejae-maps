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
	_height = _rng.randf_range(.69, .755) if _snow else _rng.randf_range(.398, .433)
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


# 눈은 마루를 높게, 어깨를 나직하게 쌓는다. 작은 덩이는 옆으로 흐르지 않게 둥근 단면을 쓴다.
# 단면은 반경, 높이 순이다.
const BANK := [Vector2(0.,1.), Vector2(.178,.986), Vector2(.335,.925), Vector2(.46,.831),
		Vector2(.555,.718), Vector2(.618,.611), Vector2(.713,.458), Vector2(.82,.324),
		Vector2(.928,.186), Vector2(.987,.076), Vector2(1.,-.054)]
const CLUMP := [Vector2(0.,1.), Vector2(.34,.953), Vector2(.648,.777), Vector2(.848,.561),
		Vector2(.97,.3), Vector2(1.,.092), Vector2(.994,-.075)]


func _bank() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var first := _drift(tool, 0, Vector2.ZERO, Vector2(.576, .519), _height, 44)
	var side := -WIND.orthogonal()
	for sign_ in [-1., 1.]:
		var at: Vector2 = WIND * _rng.randf_range(-.21,.19) + side * (.306 * sign_)
		first = _drift(tool, first, at, Vector2(.30, .253), _rng.randf_range(.239, .316), 24)
	first = _drift(tool, first, -.382 * WIND, Vector2(.272,.265), .212, 24)
	# 양옆에 두 덩이와 세 덩이. 눈발처럼 작은 조각을 바닥 전체에 뿌리지 않는다.
	for group in 2:
		var ray := Vector2.from_angle(_phase + group * 2.85)
		var offset := ray * _rng.randf_range(.626,.689)
		for j in 2 + group:
			var stride: float = [0., .206, -.172][j]
			var spot := offset + ray.orthogonal() * stride
			var radius: float = [.156, .10, .069][j] * _rng.randf_range(.92,1.08)
			spot += ray * (.089 if j > 0 else 0.)
			first = _drift(tool, first, spot, Vector2(radius, radius*.92), radius * 1.05, 16)
	return _finish(tool)


func _drift(tool: SurfaceTool, first: int, center: Vector2, width: Vector2, tall: float, steps: int) -> int:
	var seed := _rng.randf_range(0., TAU)
	var small := tall < .42
	var profile := CLUMP if small else BANK
	for ring: Vector2 in profile:
		for j in steps:
			var a := j * TAU / steps
			var wave := .069 * sin(3. * a + seed) + .037 * sin(5. * a - seed)
			var r := Vector2.from_angle(a) * width * ring.x * (1. + wave)
			var roll := smoothstep(.33, .57, ring.y) * (1. - smoothstep(.59, .84, ring.y))
			r.x += width.x * (.084 if small else .235) * ring.y + .029 * roll * maxf(0., cos(a)) * width.x
			var p := center + WIND * r.x - WIND.orthogonal() * r.y
			var rel := ring.y + ring.x * (.022 * sin(4.*a+seed) + .034 * sin(a-seed))
			var y := _floor_at(p) + tall * rel - .013
			tool.set_uv(Vector2(rel, tall))
			tool.add_vertex(Vector3(p.x, y, p.y))
	_faces(tool, profile.size(), steps, first)
	return first + profile.size() * steps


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
