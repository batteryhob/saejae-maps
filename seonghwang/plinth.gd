extends Node3D
## 굴 앞의 넓적한 서낭돌. 이 스테이지에서 쌓은 수만큼만 올린다.
const Wish = preload("res://seonghwang/stone.gd")
const Built = preload("res://art/shared/season/built.gd")
const Fringe = preload("res://art/shared/season/fringe.gd")
const Ink = preload("res://art/shared/season/ink.gd")
const BASE = preload("res://art/d/stone/slab_0.res")
const STONE = preload("res://art/d/stone/stone.tres")
# 물돌 모양, 폭, 높이, 회전각
const LAYERS := [
	Vector4(1, 0.77, 0.26, 13),
	Vector4(0, 0.61, 0.24, -23),
	Vector4(2, 0.48, 0.21, 32),
	Vector4(0, 0.39, 0.18, 5),
]
const SIZE := Vector3(1.51, 1.68, 1.68)
const WAIST := 0.06  # 돌 그물에서 가장 넓은 허리의 높이. 그 밑은 안으로 접힌다


func _ready() -> void:
	var base := MeshInstance3D.new()
	base.name = "Seonang"
	base.mesh = BASE
	base.scale = SIZE
	var stone := STONE.duplicate() as ShaderMaterial
	Ink.new().back(stone)
	base.material_override = stone
	add_child(base)
	var stack := Node3D.new()
	stack.name = "Stones"
	add_child(stack)
	var top := 0.41
	for layer: Vector4 in LAYERS:
		var rock := Wish.pebble(int(layer.x), layer.y, layer.z)
		rock.name = "Wish%d" % (stack.get_child_count() + 1)
		rock.position.y += top
		rock.rotation_degrees.y = layer.w
		stack.add_child(rock)
		top += layer.z - 0.038
	var stage := get_parent()
	while stage and not stage.is_in_group(&"map"):
		stage = stage.get_parent()
	if not stage:
		return  # 단독 검수
	base.mesh = _bedded(stage.ground)
	await Built.settle(stage, self)
	Fringe.sow(stage, self, _tufts(stage))


# 넓적돌은 허리 밑이 접혀 있어 평지에 놓으면 둘레가 뜬다. 허리부터는 그 자리의 땅 밑으로 내려 묻고 윗면은 그대로 둔다.
func _bedded(ground: RefCounted) -> ArrayMesh:
	var arrays := BASE.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var low := BASE.get_aabb().position.y
	for i in points.size():
		if points[i].y > WAIST:
			continue
		var at := to_global(points[i] * SIZE)
		var sink := lerpf(0.16, 0.025, inverse_lerp(low, WAIST, points[i].y))
		points[i].y = (ground.height(at.x, at.z) - sink - global_position.y) / SIZE.y
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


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
