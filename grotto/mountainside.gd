extends RefCounted
## 굴에서 뒷산으로 이어지는 암반의 그림. 산등성이와 바위의 자리는 판정(bank.gd)에서 읽기만 하고, 바위 모양과 먹은 여기서 정한다.
## 여기나 art/d/stone을 고쳐도 몸과 카메라가 닿는 면은 그대로다. 둘이 벌어졌는지는 test_journey.gd가 본다.

const Bank = preload("res://grotto/bank.gd")
# 맵에 쓰인 너덜바위와 판암. 순서는 bank_rocks.tres의 면과 같다.
const STONES: Array[Mesh] = [
	preload("res://art/d/stone/talus_0.res"),
	preload("res://art/d/stone/bedrock_0.res"),
	preload("res://art/d/stone/talus_2.res"),
	preload("res://art/d/stone/bedrock_2.res"),
]


static func build(bank: Bank, ground: RefCounted) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _ridge(bank, ground))
	for rock in bank.rocks:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _boulder(rock))
	return mesh


# 뒷산과 하나가 된 만큼 실제 비탈의 법선을 따라가 이음매를 지운다.
static func _ridge(bank: Bank, ground: RefCounted) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in bank.points.size():
		var v := bank.points[i]
		var shadow := smoothstep(-.8, 1.12, v.y) * (1.0 - smoothstep(1.15, 3.9, v.y))
		var ink := 1.0 - .28 * shadow - .08 * (1.0 - bank.merge[i])
		st.set_color(Color(ink, ink, ink))
		st.add_vertex(v)
	for i in bank.order():
		st.add_index(i)
	# 점이 처음 쓰인 순서로 다시 선다. 앞의 두 줄만 섞이는데 거기서는 merge가 0이라 아래의 번호가 어긋나지 않는다.
	st.generate_normals()
	var arrays := st.commit_to_arrays()
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in normals.size():
		var at := bank.place * bank.points[i]
		var slope: Vector3 = bank.place.basis.inverse() * ground.normal(at.x, at.z)
		normals[i] = normals[i].lerp(slope, bank.merge[i] * .92).normalized()
	arrays[Mesh.ARRAY_NORMAL] = normals
	return arrays


static func _boulder(rock: Bank.Rock) -> Array:
	var source := STONES[rock.shape]
	var bounds := source.get_aabb()
	var arrays := source.surface_get_arrays(0)
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colours := PackedColorArray()
	for i in pos.size():
		var v := (pos[i] - bounds.position) / bounds.size - Vector3(.5, 0, .5)
		pos[i] = rock.seat(v)
		# 묻으며 바꾼 비율과 기울기만큼 법선도 돌린다.
		var n := normals[i] * bounds.size / rock.size
		n.x /= rock.breadth(v)
		n.y += n.x * rock.taper * rock.arm(v) / rock.size.y
		normals[i] = n.normalized()
		var ink := lerpf(.48, .92, smoothstep(-.22, 1.18, pos[i].y))
		colours.append(Color(ink, ink, ink))
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = normals
	return arrays
