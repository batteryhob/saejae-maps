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
	"j": Vector4(-1.2, 12.0, 6.2, 5.6),
	"k": Vector4(1.0, 12.4, 5.6, 6.2),
	"l": Vector4(-0.6, 16.0, 6.3, 6.6),
	"m": Vector4(0.0, 10.4, 6.1, 5.6),
	"n": Vector4(0.9, 11.8, 5.4, 6.3),
	"o": Vector4(1.4, 8.0, 3.4, 5.6),
}
# 뒷산과 닿는 지점의 높이와 옆으로 누운 암반의 경사. 양쪽 산등성이를
# 따로 측량해 높은 쪽으로 더 길게 잇는다. 입구 높이에는 영향을 주지 않는다.
const RIDGES := {
	"a": Vector2(12.1, .34), "b": Vector2(10.3, -.27), "c": Vector2(12.5, .28),
	"d": Vector2(11.9, -.32), "e": Vector2(8.7, .31), "f": Vector2(11.6, -.42),
	"g": Vector2(10.6, -.30), "h": Vector2(8.4, -.16), "i": Vector2(9.7, .36),
	"j": Vector2(9.9, -.22), "k": Vector2(9.6, -.20), "l": Vector2(10.4, .12),
	"m": Vector2(9.2, -.10), "n": Vector2(9.4, -.14), "o": Vector2(7.2, .10),
}
# 기슭에 묻는 바위의 형상. 15맵의 판정이 여기서 나오므로 굴이 따로 갖는다.
# D의 장식 바위에서 재질과 UV를 빼고 옮겼다. 그쪽 그림을 고쳐도 판정은 그대로다.
const TALUS := [
	preload("res://grotto/talus_0.res"),
	preload("res://grotto/bedrock_0.res"),
	preload("res://grotto/talus_2.res"),
	preload("res://grotto/bedrock_2.res"),
]
# 좌우 경사면에서 천장으로 올라오는 단면. x는 폭에 대한 비율, y는 높이.
const PROFILE := [
	Vector2(0, 1), Vector2(.19, .986), Vector2(.38, .96), Vector2(.53, .93),
	Vector2(.68, .87), Vector2(.78, .81), Vector2(.86, .67), Vector2(.89, .54),
	Vector2(.94, .37), Vector2(.97, .11), Vector2(1., -.34)
]
# 굴을 나와 서낭돌로 걷는 줄이 시작하는 자리(z)와, 그 줄에서 앞줄 바위까지 비우는 폭. 몸의 반지름은 .35다.
const DOOR := -3.6
const LANE := .6

var bank_mesh: ArrayMesh
var place: Transform3D

@export var map_source: GDScript:
	set(value):
		map_source = value
		if not value or has_node(^"solid"):
			return
		var data: Dictionary = value.get_script_constant_map()["DATA"]
		for row: Dictionary in data.solids:
			if row.kind != "cave":
				continue
			Solids.build(row, self)
			var at: Array = row.at[0]
			place = Transform3D(Basis(Vector3.UP, deg_to_rad(at[3])), Vector3(at[0], at[1], at[2]))
			return


# 조각을 맵에 붙인 뒤 실제 비탈을 읽는다. 원래 굴 자체와 입구 판정은 공통이다.
func _ready() -> void:
	var stage := get_parent().get_parent() if get_parent() else null
	if not stage or not stage.is_in_group(&"map"):
		return
	var key: String = stage.data.map
	var id: String = get_meta(&"id")
	var plinth := Vector3.ZERO
	for prop: Dictionary in stage.data.props:
		if prop.kind == "plinth":
			plinth = place.affine_inverse() * stage.where(prop)
	bank_mesh = _bank(SITES[key], RIDGES[key], hash(id), stage.ground, plinth)
	Solids._attach(self, "Bank", 1, id, "cave", place * bank_mesh.get_faces())


# 첫 단면은 원본 아치 두께 안에서 시작한다. 중간은 양쪽 어깨가 따로 솟고,
# 마지막은 측정한 산비탈 밑까지 내려간다. 바닥과 천장은 막지 않는다.
func _bank(site: Vector4, ridge: Vector2, seed_value: int, ground: RefCounted, plinth: Vector3) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var count := PROFILE.size() - 1
	var width := count * 2 + 1
	var points := PackedVector3Array()
	var blend := PackedFloat32Array()
	var slopes := PackedVector3Array()
	var cuts := PackedFloat32Array()
	for col in width:
		cuts.append(rng.randf_range(-.37, .37))
	var bands := [
		Vector3(-1.84, 3.27, 0.0), Vector3(-1.62, 3.96, .25),
		Vector3(-.84, 4.45, .57), Vector3(.38, 4.88, .78),
		Vector3(1.61, 5.48, .93), Vector3(2.76, 6.05, 1.0),
	]
	var steps := ceili((site.y - 2.76) / 1.45)
	for j in range(1, steps + 1):
		var t := float(j) / steps
		var h := lerpf(6.05, ridge.x, t) + .36 * sin(t * TAU)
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
			# 뒤쪽은 산 쪽으로 넓어지고 양끝이 바위 밑으로 잦아든다.
			# 앞쪽 어깨에는 틈새가 생기지 않도록 입구 단면을 유지한다.
			var flare := smoothstep(1.65, site.y, z)
			# 산이 높은 쪽으로만 넓혀 반대편에 난 소나무 뿌리를 피한다.
			x *= 1.0 + flare * (.16 + .17 * p.x) * maxf(0., side * signf(ridge.y))
			x += drift
			var sample := place * Vector3(x, y, z)
			var terrain_y: float = ground.height(sample.x, sample.z) - place.origin.y
			var gap := y - terrain_y
			var join := flare * smoothstep(.3, .92, flare) * (1.0 - smoothstep(.25, 4.1, gap))
			if gap > 0.0:
				y = lerpf(y, terrain_y - .12, join)
			blend.append(maxf(join, flare * (1.0 - smoothstep(.12, 2.85, absf(gap)))))
			slopes.append(place.basis.inverse() * ground.normal(sample.x, sample.z))
			points.append(Vector3(x, y, z))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in points.size():
		var v := points[i]
		var shadow := smoothstep(-.8, 1.12, v.y) * (1.0 - smoothstep(1.15, 3.9, v.y))
		var ink := 1.0 - .28 * shadow - .08 * (1.0 - blend[i])
		st.set_color(Color(ink, ink, ink))
		st.add_vertex(v)
	for row in bands.size() - 1:
		for col in width - 1:
			var a := row * width + col
			for i in [a, a + 1, a + width, a + 1, a + width + 1, a + width]:
				st.add_index(i)
	st.generate_normals()
	var skin := st.commit_to_arrays()
	var hill_normals: PackedVector3Array = skin[Mesh.ARRAY_NORMAL]
	for i in hill_normals.size():
		hill_normals[i] = hill_normals[i].lerp(slopes[i], blend[i] * .92).normalized()
	skin[Mesh.ARRAY_NORMAL] = hill_normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, skin)
	# 기슭에는 맵에 쓰인 너덜바위와 판암을 묻는다. 안쪽 끝도 통로 밖에 둔다.
	for side: int in [-1, 1]:
		var radius := site.z if side < 0 else site.w
		var tip := minf(1.91, radius - 1.8)
		for j in 3:
			var source: Mesh = TALUS[rng.randi_range(0, TALUS.size() - 1)]
			var bounds := source.get_aabb()
			var size := Vector3(tip, rng.randf_range(1.55, 2.43), 3.2)
			var spot := Vector3(1.82 + .5 * tip, -.99, -1.23)
			if j == 1:
				size = Vector3(tip * .73, .78, 1.43)
				spot = Vector3(1.80 + .365 * tip, -.52, -2.64)
				# 서낭돌이 굴 옆에 붙은 B에서는 이 낮은 돌이 걷는 줄을 문다. 문설주 쪽으로 물린다.
				if plinth.x * side > 0.0:
					var way := (plinth.z - DOOR) / absf(plinth.x)
					var lane := DOOR + maxf(way * (spot.x - .5 * size.x), way * (spot.x + .5 * size.x))
					spot.z = maxf(spot.z, lane + LANE + .5 * size.z)
			elif j == 2:
				size = Vector3(radius - 1.92, 2.95 + side * ridge.y, 4.35)
				spot = Vector3(1.92 + .5 * size.x, -.73, .55)
			spot.x *= side
			var arrays := source.surface_get_arrays(0)
			var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var colours := PackedColorArray()
			for i in pos.size():
				var v := (pos[i] - bounds.position) / bounds.size - Vector3(.5, 0, .5)
				pos[i] = spot + v * size
				# 방향이 같은 직립 기둥처럼 보이지 않도록 낮고 넓게 비스듬히 묻는다.
				# 굴에 닿는 안쪽 면은 고정하고 바깥 면만 기울인다.
				var taper := .38 + .07 * j
				var breadth := 1.04 - taper * v.y
				var arm := (v.x + .5 * side) * size.x
				pos[i].x += arm * (breadth - 1.0)
				var n := normals[i] * bounds.size / size
				n.x /= breadth
				n.y += n.x * taper * arm / size.y
				normals[i] = n.normalized()
				var ink := lerpf(.48, .92, smoothstep(-.22, 1.18, pos[i].y))
				colours.append(Color(ink, ink, ink))
			arrays[Mesh.ARRAY_COLOR] = colours
			arrays[Mesh.ARRAY_VERTEX] = pos
			arrays[Mesh.ARRAY_NORMAL] = normals
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
