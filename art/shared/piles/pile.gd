extends Node3D
## 마당 지물의 밑면과 낱장, 눈자락은 원래 지면을 따른다.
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
	# 마당의 기준점은 그대로 두고, 겉잎·작은 눈덩이·바림까지 한 비율로 맞춘다.
	scale = Vector3.ONE * (.92 if _snow else 1.08)
	_rng.seed = hash(prop.id)
	_phase = _rng.randf_range(0., TAU)
	_height = _rng.randf_range(.704, .742) if _snow else _rng.randf_range(.398, .433)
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


func _floor_at(at: Vector2, lift: float = 0.) -> float:
	var p := to_global(Vector3(at.x, 0., at.y))
	# 지형의 높이 차와 바림의 이격은 월드 단위다. 비탈 자체가 함께 커지지 않게 한다.
	return (_ground.height(p.x, p.z) - p.y + lift) / global_basis.y.y


func _footprint() -> ArrayMesh:
	var pad := PlaneMesh.new()
	pad.size = Vector2(2.42, 2.42)
	pad.subdivide_width = 20
	pad.subdivide_depth = 20
	var arrays := pad.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i].y = _floor_at(Vector2(points[i].x, points[i].z), .012)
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


# 눈마루는 밑동과 꼭대기가 같은 축 위에 선다. 단면은 반경, 높이 순이다.
const BANK := [
	Vector2(0.,1.), Vector2(.137,.992), Vector2(.268,.966), Vector2(.393,.918),
	Vector2(.51,.845), Vector2(.618,.75), Vector2(.703,.637), Vector2(.777,.506),
	Vector2(.843,.372), Vector2(.904,.235), Vector2(.963,.107), Vector2(.997,.039), Vector2(1.,-.052),
]
const CLUMP := [
	Vector2(0.,1.), Vector2(.255,.969), Vector2(.496,.869), Vector2(.71,.71),
	Vector2(.879,.5), Vector2(.975,.264), Vector2(1.,.075), Vector2(.999,-.066),
]


func _bank() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var width := _height * .826
	var first := _drift(tool, 0, Vector2.ZERO, width, _height, 48, BANK)
	# 양옆에 두 덩이와 세 덩이. 큰 것은 밑동에 살짝 묻고, 작은 것만 비껴 둔다.
	for group in 2:
		var ray := Vector2.from_angle(_phase + group * 2.64)
		var offset := ray * (width + _rng.randf_range(-.034,.015))
		var scale_ := _rng.randf_range(.94,1.055)
		var arcs := [Vector3(0.,0.,.177), Vector3(.186,.194,.104)] if group == 0 else [
				Vector3(0.,0.,.205), Vector3(-.211,.107,.126), Vector3(.11,.232,.076)]
		for mark: Vector3 in arcs:
			var spot := offset + (ray.orthogonal() * mark.x + ray * mark.y) * scale_
			var radius := mark.z * scale_
			first = _drift(tool, first, spot, radius, radius * 1.03, 20, CLUMP)
	return _finish(tool)


func _drift(tool: SurfaceTool, first: int, center: Vector2, width: float, tall: float, steps: int, profile: Array) -> int:
	# 비탈에서도 아랫단만 땅을 따라가고, 위는 수평으로 쌓인다.
	var foot := _floor_at(center)
	for ring: Vector2 in profile:
		var settle := 1. - smoothstep(.08, .39, ring.y)
		for j in steps:
			var p := center + Vector2.from_angle(TAU*j/steps) * width * ring.x
			var base := lerpf(foot, _floor_at(p), settle) if settle > 0. else foot
			tool.set_uv(Vector2(ring.y, tall))
			tool.add_vertex(Vector3(p.x, base + tall*ring.y - .009, p.y))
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
