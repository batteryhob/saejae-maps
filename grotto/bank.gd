extends Node3D
## pieces/의 지형 교체 장면이다. 원래 굴 판정에 산으로 이어지는 암반만 더한다.
## 좁은 길을 피하는 좌우 폭과 실제 산에 묻히는 지점은 굴 입구를 등진 로컬 좌표(m).
const Solids = preload("res://src/geo/solids.gd")
const SITES := {
	# 뒤쪽 능선의 X, Z, 입구 왼쪽과 오른쪽의 최대 폭
	"a": Vector4(-1.5, 7.5, 3.2, 5.1),
	"b": Vector4(-1.0, 7.2, 5.7, 3.5),
	"c": Vector4(-0.9, 8.0, 3.15, 5.4),
	"d": Vector4(-1.2, 11.5, 6.3, 5.8),
	"e": Vector4(2.0, 11.6, 6.7, 4.1),
	"f": Vector4(-2.2, 10.1, 6.8, 5.7),
	"g": Vector4(-5.9, 12.5, 3.45, 5.4),
	"h": Vector4(0.7, 14.0, 6.4, 6.6),
	"i": Vector4(6.0, 17.0, 5.9, 7.1),
}
# 뒷산과 닿는 지점의 높이와 옆으로 누운 암반의 경사. 양쪽 산등성이를
# 따로 측량해 높은 쪽으로 더 길게 잇는다. 입구 높이에는 영향을 주지 않는다.
const RIDGES := {
	"a": Vector2(12.1, .34), "b": Vector2(10.3, -.27), "c": Vector2(12.5, .28),
	"d": Vector2(11.9, -.32), "e": Vector2(8.7, .31), "f": Vector2(11.6, -.42),
	"g": Vector2(10.6, -.30), "h": Vector2(8.4, -.16), "i": Vector2(9.7, .36),
}
const TALUS := [
	preload("res://art/d/stone/talus_0.res"),
	preload("res://art/d/stone/bedrock_0.res"),
	preload("res://art/d/stone/talus_2.res"),
	preload("res://art/d/stone/bedrock_2.res"),
]
# 좌우 경사면에서 천장으로 올라오는 단면. x는 폭에 대한 비율, y는 높이.
const PROFILE := [
	Vector2(0, 1), Vector2(.19, .986), Vector2(.38, .96), Vector2(.53, .93),
	Vector2(.68, .87), Vector2(.78, .81), Vector2(.86, .67), Vector2(.89, .54),
	Vector2(.94, .37), Vector2(.97, .11), Vector2(1., -.34)
]

var bank_mesh: ArrayMesh
var place: Transform3D

@export var map_source: GDScript:
	set(value):
		map_source = value
		if not value or bank_mesh:
			return
		var data: Dictionary = value.get_script_constant_map()["DATA"]
		for row: Dictionary in data.solids:
			if row.kind != "cave":
				continue
			Solids.build(row, self)
			var at: Array = row.at[0]
			place = Transform3D(Basis(Vector3.UP, deg_to_rad(at[3])), Vector3(at[0], at[1], at[2]))
			bank_mesh = _bank(SITES[data.map], RIDGES[data.map], hash(row.id))
			Solids._attach(self, "Bank", 1, row.id, "cave", place * bank_mesh.get_faces())
			return


# 첫 단면은 원본 아치 두께 안에서 시작한다. 중간은 양쪽 어깨가 따로 솟고,
# 마지막은 측정한 산비탈 밑까지 내려간다. 바닥과 천장은 막지 않는다.
static func _bank(site: Vector4, ridge: Vector2, seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var count := PROFILE.size() - 1
	var width := count * 2 + 1
	var points := PackedVector3Array()
	var cuts := PackedFloat32Array()
	for col in width:
		cuts.append(rng.randf_range(-.37, .37))
	var bands := [
		Vector3(-1.84, 3.27, 0.0), Vector3(-1.62, 3.96, .25),
		Vector3(-.84, 4.45, .57), Vector3(.38, 4.88, .78),
		Vector3(1.61, 5.27, .93), Vector3(2.76, 5.55, 1.0),
	]
	var steps := ceili((site.y - 2.76) / 1.45)
	for j in range(1, steps + 1):
		var t := float(j) / steps
		var h := lerpf(6.35, ridge.x, t) + .36 * sin(t * TAU)
		bands.append(Vector3(lerpf(2.76, site.y, t), h, 1.))
	bands.append(Vector3(site.y + 1.3, ridge.x * .58, 1.))
	bands.append(Vector3(site.y + 2.8, -2., 1.))
	for row in bands.size():
		var band: Vector3 = bands[row]
		var along := smoothstep(.5, site.y, band.x)
		var drift := site.x * along
		for col in width:
			var side := signi(col - count)
			var p: Vector2 = PROFILE[absi(col - count)]
			var span := site.z if side < 0 else site.w
			var x := p.x * lerpf(2.2, span, band.z) * side
			var shear := smoothstep(-1.32, 2.76, band.x) * ridge.y * x
			var y := (band.y + shear) * p.y
			var z := band.x
			# The arch is fixed. Break the larger planes along the mountain's grain.
			if row != 0:
				var ledge := cuts[col] + rng.randf_range(-.12, .12)
				y += (ledge + .36 * sin(x * 1.1 + z * .7)) * band.z
				x += (.24 * sin(z * 1.3 + p.y) + ledge * .48) * band.z
				z += (.47 * sin(x * 1.6) + ledge) * band.z
			if col == 0 or col == width - 1 or row == bands.size() - 1:
				y = -2.35
			points.append(Vector3(drift + x, y, z))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color.WHITE)
	for v in points:
		st.add_vertex(v)
	for row in bands.size() - 1:
		for col in width - 1:
			var a := row * width + col
			for i in [a, a + 1, a + width, a + 1, a + width + 1, a + width]:
				st.add_index(i)
	st.generate_normals()
	var mesh := st.commit()
	# 기슭에는 맵에 쓰인 너덜바위와 판암을 묻는다. 안쪽 끝도 통로 밖에 둔다.
	for side: int in [-1, 1]:
		var radius := site.z if side < 0 else site.w
		var tip := minf(1.91, radius - 1.8)
		for j in 3:
			var source: Mesh = TALUS[rng.randi_range(0, TALUS.size() - 1)]
			var bounds := source.get_aabb()
			var size := Vector3(tip, rng.randf_range(1.85, 3.12), 3.2)
			var spot := Vector3(1.82 + .5 * tip, -.99, -1.23)
			if j == 1:
				size = Vector3(tip * .65, .95, 1.22)
				spot = Vector3(1.72 + .325 * tip, -.52, -2.64)
			elif j == 2:
				size = Vector3(radius - 1.92, 3.46, 3.9)
				spot = Vector3(1.92 + .5 * size.x, -.73, .55)
			spot.x *= side
			var arrays := source.surface_get_arrays(0)
			var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for i in pos.size():
				var v := (pos[i] - bounds.position) / bounds.size - Vector3(.5, 0, .5)
				pos[i] = spot + v * size
				normals[i] = (normals[i] * bounds.size / size).normalized()
			arrays[Mesh.ARRAY_VERTEX] = pos
			arrays[Mesh.ARRAY_NORMAL] = normals
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
