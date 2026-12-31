extends RefCounted
## 골마다 제 바닥의 높이를 적은 낮은 지도. 안개가 맵 전체의 한 고도가 아니라 그 골의 발치에 고인다.
## 지면을 읽기만 한다. 지형, 충돌, 저장 데이터는 바꾸지 않는다.

const STEP := 12.0
const REACH := 5  # 격자 칸. 60 m 안에서 가장 낮은 자리가 그 골의 바닥이다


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
