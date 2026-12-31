extends RefCounted
## 지형의 충돌 면을 그대로 비추는 무채색 그물. 아트가 없는 조각의 Skin(blockout.gd)과 아트가 칠할 지면의 바탕이 함께 쓴다.
## 조각과 높이 격자를 읽기만 한다.
##
## 길, 갈림길, 솟은 바위는 칠하지 않는다. 밝기가 알리는 것은 그 면에 설 수 있는지, 붙을 수 있는지뿐이다.
## shell()은 그물마다 본뜬 충돌 물체의 이름을 메타 body에 적는다. 위에 덧칠하는 쪽은 이것으로 젖은 면을 알아본다.

# 면의 밝기(선형). 같은 빛에서 걷는 면, 잡히는 벽, 막힌 사면, 젖은 벽 순으로 밝다.
const WALK := 0.5
const GRIP := 0.3
const STEEP := 0.17
const SLICK := 0.055

## walk는 바닥 한계 40° 둘레에서 바뀐다(cos 44°~36°). 물리의 판정과 같은 각도를 눈으로 읽게 한다.
## 정점 색의 알파는 걷는 면의 몫이다. 설 수 없는 경계 밖에서만 1보다 작다. H-08
## AO는 그늘에서만 듣는다. 깊은 골은 대부분 그늘이라 이 값이 없으면 턱과 벼랑 밑이 한 덩어리로 뭉친다.
## facet은 가까운 땅의 삼각면을 살린다. 멀어지면 매끈한 법선만 남아 자글거리지 않는다.
const SURFACE := """
shader_type spatial;
render_mode specular_disabled;

uniform float walk;
uniform float other;
uniform float facet;

void fragment() {
	vec3 n = normalize(NORMAL);
	float up = (INV_VIEW_MATRIX * vec4(n, 0.0)).y;
	ALBEDO = vec3(mix(other, walk, smoothstep(0.72, 0.81, up) * COLOR.a));
	AO = COLOR.r * (0.8 + 0.2 * up);
	ROUGHNESS = 1.0;
	if (facet > 0.0) {
		vec3 face = cross(dFdx(VERTEX), dFdy(VERTEX));
		face *= sign(dot(face, n)) / max(length(face), 0.0000001);
		float near = 1.0 - smoothstep(12.0, 50.0, length(VERTEX));
		NORMAL = normalize(mix(n, face, facet * near));
	}
}
"""

## 소나무의 수관에는 충돌이 없어 카메라가 파고든다. 가까울수록 점점이 비워 몸과 벽을 가리지 않는다.
const CROWN := """
shader_type spatial;
render_mode specular_disabled;

void fragment() {
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (smoothstep(1.5, 5.0, length(VERTEX)) <= grain) {
		discard;
	}
	ALBEDO = vec3(0.36);
	ROUGHNESS = 1.0;
}
"""


## 지면의 높이 격자를 읽는다. 작업자 스레드에서 부르며 아무것도 고치지 않는다.
class Grid:
	var origin: Vector2
	var cell: float
	var size: Vector2i
	var heights: PackedFloat32Array
	var sums := PackedFloat64Array()  # 모서리부터의 누적합. 네 번 읽으면 어느 네모의 평균이든 나온다

	func _init(ground: RefCounted) -> void:
		origin = ground.origin
		cell = ground.cell
		size = ground.size
		heights = ground.heights
		var wide := size.x + 1
		sums.resize(wide * (size.y + 1))
		sums.fill(0.0)
		for iz: int in size.y:
			var row := 0.0
			for ix: int in size.x:
				row += heights[iz * size.x + ix]
				sums[(iz + 1) * wide + ix + 1] = sums[iz * wide + ix + 1] + row

	func mean(ix: int, iz: int, reach: int) -> float:
		var x0 := maxi(ix - reach, 0)
		var z0 := maxi(iz - reach, 0)
		var x1 := mini(ix + reach + 1, size.x)
		var z1 := mini(iz + reach + 1, size.y)
		var wide := size.x + 1
		var total := sums[z1 * wide + x1] - sums[z0 * wide + x1] - sums[z1 * wide + x0] + sums[z0 * wide + x0]
		return total / ((x1 - x0) * (z1 - z0))

	## 가장자리에는 바깥 이웃이 없으므로 실제로 벌어진 칸 수로 나눈다. 두 칸으로 치면 끝의 급사면이 걷는 면처럼 밝아진다.
	func normal(ix: int, iz: int) -> Vector3:
		var x0 := maxi(ix - 1, 0)
		var z0 := maxi(iz - 1, 0)
		var x1 := mini(ix + 1, size.x - 1)
		var z1 := mini(iz + 1, size.y - 1)
		var fall_x := (heights[iz * size.x + x0] - heights[iz * size.x + x1]) / (x1 - x0)
		var fall_z := (heights[z0 * size.x + ix] - heights[z1 * size.x + ix]) / (z1 - z0)
		return Vector3(fall_x, cell, fall_z).normalized()

	## 둘레보다 낮을수록 하늘이 좁다. 6 m 둘레는 벼랑 밑과 턱을, 30 m 둘레는 골의 깊이를 드러낸다.
	func open(ix: int, iz: int) -> float:
		var y := heights[iz * size.x + ix]
		var ledge := clampf(1.0 + (y - mean(ix, iz, 4)) * 0.05, 0.62, 1.0)
		return ledge * clampf(1.0 + (y - mean(ix, iz, 20)) * 0.012, 0.66, 1.0)

	## 구획 하나의 그물. 점과 면은 충돌 면 그대로이고 법선만 격자에서 구해 구획 사이에 이음매가 없다.
	func weave(faces: PackedVector3Array) -> Array:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for point: Vector3 in faces:
			tool.add_vertex(point)
		tool.index()
		var arrays := tool.commit_to_arrays()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals := PackedVector3Array()
		var colors := PackedColorArray()
		normals.resize(points.size())
		colors.resize(points.size())
		for n: int in points.size():
			var point := points[n]
			var ix := clampi(roundi((point.x - origin.x) / cell), 0, size.x - 1)
			var iz := clampi(roundi((point.z - origin.y) / cell), 0, size.y - 1)
			var sky := open(ix, iz)
			normals[n] = normal(ix, iz)
			colors[n] = Color(sky, sky, sky)
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		return arrays


## 충돌 물체의 이름 → 그 면의 물감. 이름은 벽과 지물이 물체에 붙인 이름과 같고 "ground"는 높이 격자로 세운 지면의 것이다.
static func tones() -> Dictionary:
	var shader := Shader.new()
	shader.code = SURFACE
	var out := {}
	# [이름, 설 수 있는 면, 나머지, facet]
	for tone: Array in [
			["ground", WALK, STEEP, 0.55], ["solid", WALK, STEEP, 0.0],
			["grip", WALK, GRIP, 0.0], ["slick", SLICK, SLICK, 0.0]]:
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter(&"walk", tone[1])
		material.set_shader_parameter(&"other", tone[2])
		material.set_shader_parameter(&"facet", tone[3])
		out[tone[0]] = material
	var crown := ShaderMaterial.new()
	crown.shader = Shader.new()
	crown.shader.code = CROWN
	out["crown"] = crown
	return out


## 지면 조각의 그물. pieces/의 장면으로 바꾼 지면은 높이 격자와 면이 다를 수 있어 shell()로 옮긴다.
static func terrain(piece: Node3D, ground: RefCounted) -> Node3D:
	var tone := tones()
	if not piece.scene_file_path.is_empty():
		return shell(piece, tone)
	var soups: Array[PackedVector3Array] = []
	for holder: CollisionShape3D in _holders(piece):
		soups.append((holder.shape as ConcavePolygonShape3D).get_faces())
	var grid := Grid.new(ground)
	var weave := func(n: int) -> Array:
		return grid.weave(soups[n])
	var skin := Node3D.new()
	for arrays: Array in spread(soups.size(), weave):
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		skin.add_child(part(mesh, tone["ground"]))
	return skin


## 충돌 물체마다 면을 그대로 옮긴 그물 하나. 모난 면이 살아야 고깔과 부채의 옆면과 밑면이 갈려 보인다.
static func shell(piece: Node3D, tone: Dictionary) -> Node3D:
	var skin := Node3D.new()
	for holder: CollisionShape3D in _holders(piece):
		var shape: ConcavePolygonShape3D = holder.shape
		var place := piece.global_transform.affine_inverse() * holder.global_transform
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(-1)
		tool.set_color(Color.WHITE)  # SURFACE가 AO로 읽는다. 비워 두면 그늘이 검게 죽을 수 있다
		for point: Vector3 in place * shape.get_faces():
			tool.add_vertex(point)
		tool.generate_normals()
		var body := holder.get_parent().name
		var mirror := part(tool.commit(), tone.get(String(body), tone["solid"]))
		mirror.set_meta(&"body", body)
		skin.add_child(mirror)
	return skin


static func _holders(piece: Node3D) -> Array[Node]:
	return piece.find_children("*", "CollisionShape3D", true, false)


static func part(mesh: Mesh, tone: Material) -> MeshInstance3D:
	var made := MeshInstance3D.new()
	made.mesh = mesh
	made.material_override = tone
	return made


## work(0)부터 work(count - 1)까지를 여러 스레드로 나눠 돌리고 결과를 순서대로 준다.
static func spread(count: int, work: Callable) -> Array:
	var out := []
	out.resize(count)
	var lock := Mutex.new()
	var one := func(n: int) -> void:
		var made: Variant = work.call(n)
		lock.lock()
		out[n] = made
		lock.unlock()
	WorkerThreadPool.wait_for_group_task_completion(
			WorkerThreadPool.add_group_task(one, count, -1, true, "surface"))
	return out
