extends RefCounted
## 골마다 제 바닥의 높이를 적은 낮은 지도. 안개가 맵 전체의 한 고도가 아니라 그 골의 발치에 고인다.
## 지면을 읽기만 한다. 지형, 충돌, 저장 데이터는 바꾸지 않는다.

const STEP := 12.0
const REACH := 5  # 격자 칸. 60 m 안에서 가장 낮은 자리가 그 골의 바닥이다
const LEE := 3  # 산 그늘을 잴 때 한 칸(12 m)을 나누는 수. 그늘의 가장자리는 4 m로 잰다


## R 바닥 높이(m), G 그 둘레의 높낮이(m), B 추운 정도. 높낮이가 없는 고원에는 안개가 고이지 않는다.
static func build(ground, bounds: Rect2, frost: float) -> Dictionary:
	var nx: int = ceili(bounds.size.x / STEP) + 1
	var nz: int = ceili(bounds.size.y / STEP) + 1
	var high := PackedFloat32Array()
	high.resize(nx * nz)
	for z: int in nz:
		for x: int in nx:
			high[z * nx + x] = ground.height(bounds.position.x + x * STEP, bounds.position.y + z * STEP)
	var low := _soft(_spread(high, nx, nz, false), nx, nz)
	var top := _soft(_spread(high, nx, nz, true), nx, nz)
	var image := Image.create(nx, nz, false, Image.FORMAT_RGBAH)
	for z: int in nz:
		for x: int in nx:
			var i: int = z * nx + x
			image.set_pixel(x, z, Color(low[i], maxf(top[i] - low[i], 0.0), frost, 1.0))
	return {
		"map": ImageTexture.create_from_image(image),
		"bounds": Vector4(bounds.position.x - STEP * 0.5, bounds.position.y - STEP * 0.5, nx * STEP, nz * STEP),
	}


## 산 그늘. vale의 A에 그 자리에서 빛이 비로소 닿는 높이(m)를 적는다. 빛 쪽 끝에서부터 한 칸씩 물러나며 앞 칸의 땅과
## 그 그늘 가운데 높은 쪽을 빛의 기울기만큼 낮춰 넘긴다. 지면을 읽기만 한다.
static func lee(vale: Dictionary, ground, key: Vector3) -> Dictionary:
	var image: Image = vale.map.get_image()
	var frame: Vector4 = vale.bounds
	var size := Vector2i(image.get_width(), image.get_height()) * LEE
	image.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
	var cell := frame.z / size.x
	# 빛이 더 많이 기운 축을 따라 물러난다. 0은 x, 1은 z
	var run := 0 if absf(key.x) > absf(key.z) else 1
	var side := 1 - run
	var way := Vector2(key.x, key.z)
	var from := size[run] - 1 if way[run] > 0.0 else 0
	var back := -1 if way[run] > 0.0 else 1
	var slip := way[side] / absf(way[run])
	var fall := cell * key.y / absf(way[run])
	var land := PackedFloat32Array()
	var edge := PackedFloat32Array()
	for i in size[run]:
		var here := PackedFloat32Array()
		var next := PackedFloat32Array()
		here.resize(size[side])
		next.resize(size[side])
		for k in size[side]:
			var p := Vector2i.ZERO
			p[run] = from + back * i
			p[side] = k
			here[k] = ground.height(frame.x + (p.x + 0.5) * cell, frame.y + (p.y + 0.5) * cell)
			next[k] = here[k] - 60.0
			if i > 0:
				var at := clampf(k + slip, 0.0, size[side] - 1.0)
				var a := int(at)
				var b := mini(a + 1, size[side] - 1)
				next[k] = maxf(lerpf(land[a], land[b], at - a), lerpf(edge[a], edge[b], at - a)) - fall
			var c := image.get_pixelv(p)
			c.a = next[k]
			image.set_pixelv(p, c)
		land = here
		edge = next
	return {"map": ImageTexture.create_from_image(image), "bounds": frame}


static func dress(mat: Material, vale: Dictionary) -> void:
	if mat is ShaderMaterial and not vale.is_empty():
		mat.set_shader_parameter("vale", vale.map)
		mat.set_shader_parameter("vale_bounds", vale.bounds)


## 나무와 물처럼 따로 만들어지는 가지까지 한 번에 입힌다.
static func dress_tree(root: Node, vale: Dictionary) -> void:
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		dress(node.material_override, vale)
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = node.mesh
			for i: int in node.get_surface_override_material_count():
				dress(node.get_surface_override_material(i), vale)
		elif node is MultiMeshInstance3D and node.multimesh:
			mesh = node.multimesh.mesh
		if mesh and not node.material_override:  # 덮개에 가린 재질은 그려지지 않고, 다른 맵도 함께 쓰는 원본일 수 있다
			for i: int in mesh.get_surface_count():
				dress(mesh.surface_get_material(i), vale)


static func _spread(from: PackedFloat32Array, nx: int, nz: int, up: bool) -> PackedFloat32Array:
	var side := PackedFloat32Array()
	side.resize(from.size())
	for z: int in nz:
		for x: int in nx:
			var best: float = from[z * nx + x]
			for k: int in range(maxi(x - REACH, 0), mini(x + REACH, nx - 1) + 1):
				var h: float = from[z * nx + k]
				best = maxf(best, h) if up else minf(best, h)
			side[z * nx + x] = best
	var out := PackedFloat32Array()
	out.resize(from.size())
	for z: int in nz:
		for x: int in nx:
			var best: float = side[z * nx + x]
			for k: int in range(maxi(z - REACH, 0), mini(z + REACH, nz - 1) + 1):
				var h: float = side[k * nx + x]
				best = maxf(best, h) if up else minf(best, h)
			out[z * nx + x] = best
	return out


static func _soft(from: PackedFloat32Array, nx: int, nz: int) -> PackedFloat32Array:
	var out := from
	for _pass: int in 2:
		var next := PackedFloat32Array()
		next.resize(out.size())
		for z: int in nz:
			for x: int in nx:
				var sum: float = 0.0
				for dz: int in range(-1, 2):
					for dx: int in range(-1, 2):
						sum += out[clampi(z + dz, 0, nz - 1) * nx + clampi(x + dx, 0, nx - 1)]
				next[z * nx + x] = sum / 9.0
		out = next
	return out
