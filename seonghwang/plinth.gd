extends Node3D
## 굴 앞에 세 겹으로 포갠 서낭돌. 이 스테이지에서 쌓은 수만큼만 올린다.
const Wish = preload("res://seonghwang/stone.gd")
const Built = preload("res://art/shared/season/built.gd")
const Fringe = preload("res://art/shared/season/fringe.gd")
const Ink = preload("res://art/shared/season/ink.gd")
const Frost = preload("res://art/shared/season/frost/frost.gd")
const Pigments = preload("res://jeongja/paint.gd")
const CAIRN = preload("res://seonghwang/cairn.glb")
const EARTH = preload("res://seonghwang/earth.gdshader")
const GRAVEL = preload("res://art/d/stone/gravel_1.res")
const STONE = preload("res://art/d/stone/stone.tres")
# 물돌 모양, 폭, 높이, 회전각
const LAYERS := [
	Vector4(1, 0.77, 0.26, 13),
	Vector4(0, 0.61, 0.24, -23),
	Vector4(2, 0.48, 0.21, 32),
	Vector4(0, 0.39, 0.18, 5),
]
# 윗돌 한가운데에 물돌 밑면을 1cm 물린다.
const SEAT := 0.62


func _ready() -> void:
	var stage := get_parent()
	while stage and not stage.is_in_group(&"map"):
		stage = stage.get_parent()
	var cairn := CAIRN.instantiate()
	var base := cairn.get_node(^"Seonang") as MeshInstance3D
	cairn.remove_child(base)
	cairn.free()
	add_child(base)
	if stage:
		base.mesh = _bedded(base.mesh, stage.ground)
	Ink.new().trace(base, "boulder")
	Pigments.paint(self)
	var granite := base.get_surface_override_material(0) as ShaderMaterial
	granite.set_shader_parameter("cairn", true)
	var stack := Node3D.new()
	stack.name = "Stones"
	add_child(stack)
	var top := SEAT - 0.01
	for layer: Vector4 in LAYERS:
		var rock := Wish.pebble(int(layer.x), layer.y, layer.z)
		rock.name = "Wish%d" % (stack.get_child_count() + 1)
		rock.position.y += top
		rock.rotation_degrees.y = layer.w
		stack.add_child(rock)
		top += layer.z - 0.038
	if not stage:
		return  # 단독 검수
	_foot(stage.ground)
	# 한겨울에는 자갈이 눈 밑에 묻힌다. 자갈 무더기의 낱알마다 두꺼운 눈기둥이 서지 않게 한다.
	if not stage.data.map in Frost.SNOW:
		_gravel(stage.ground)
	await Built.settle(stage, self)
	Fringe.sow(stage, self, _tufts(stage))


# 아래 돌만 비탈을 따라 묻고, 윗돌과 돌을 놓는 자리는 수평으로 둔다.
func _bedded(source: Mesh, ground: RefCounted) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		var p := points[i]
		if p.y >= 0.0:
			continue
		var at := to_global(p)
		var level: float = ground.height(at.x, at.z) - global_position.y
		# 내리막에도 밑면 전체를 2cm 이상 묻고, 오르막은 본래 돌 옆면을 덮게 둔다.
		points[i].y += minf(level, 0.0) - 0.02
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, source.surface_get_material(0))
	return mesh


# 발길에 드러난 흙과 잔돌. 기도굴 돌바닥과 같은 간격으로 실제 지면을 따른다.
func _foot(ground: RefCounted) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.6, 2.2)
	plane.subdivide_width = 21
	plane.subdivide_depth = 17
	var arrays := plane.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		var at := to_global(points[i])
		points[i].y = ground.height(at.x, at.z) - at.y + 0.016
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var paint := ShaderMaterial.new()
	paint.shader = EARTH
	paint.render_priority = -7
	paint.set_shader_parameter("paper", Pigments.INK_PAPER)
	var soil := MeshInstance3D.new()
	soil.name = "WornEarth"
	soil.mesh = mesh
	soil.material_override = paint
	soil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(soil)


func _gravel(ground: RefCounted) -> void:
	# X, Z, 너비. 고르게 두르지 않고 세 군데에 모은다.
	var spots := [Vector3(-0.75, 0.24, 0.39), Vector3(-0.81, 0.03, 0.21),
			Vector3(0.52, 0.52, 0.32), Vector3(0.39, 0.66, 0.19), Vector3(0.68, -0.39, 0.28)]
	var chips := MultiMesh.new()
	chips.transform_format = MultiMesh.TRANSFORM_3D
	chips.mesh = GRAVEL
	chips.instance_count = spots.size()
	for i in spots.size():
		var spot: Vector3 = spots[i]
		var at := to_global(Vector3(spot.x, 0.0, spot.y))
		at.y = ground.height(at.x, at.z) - 0.008 * spot.z
		chips.set_instance_transform(i, Transform3D(Basis(Vector3.UP, 2.4 * i).scaled(Vector3.ONE * spot.z), to_local(at)))
	var gravel := MultiMeshInstance3D.new()
	gravel.name = "Gravel"
	gravel.multimesh = chips
	gravel.material_override = STONE.duplicate()
	gravel.visibility_range_end = 42.0
	add_child(gravel)


# 돌을 쌓으러 다가서는 쪽은 비우고 굴의 바위 쪽으로 돌 옆을 짧은 풀이 잡는다.
func _tufts(stage: Node) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:%s" % [stage.data.map, name])
	var yard := Vector3.FORWARD
	for prop: Dictionary in stage.data.props:
		if prop.kind == "prayer":
			yard = (stage.where(prop) - global_position).slide(Vector3.UP).normalized()
	var rows := []
	for i in 13:
		var turn := TAU * (i + rng.randf_range(-0.3, 0.3)) / 13.0
		var way := Vector3(sin(turn), 0.0, cos(turn))
		if way.dot(yard) > 0.42:
			continue
		var local := global_basis.inverse() * way
		var rim := 1.0 / Vector2(local.x / 0.76, local.z / 0.62).length()
		var spot := global_position + way * (rim + rng.randf_range(0.02, 0.24))
		var foot = Fringe.root(stage, spot.x, spot.z)
		if foot != null:
			rows.append([Fringe.pick(stage, rng), foot, rng.randf_range(0.42, 0.66), rng.randf() * TAU])
	return rows


func on_state(state: String) -> void:
	var count := int(state)
	for rock: Node3D in $Stones.get_children():
		rock.visible = rock.get_index() < count
