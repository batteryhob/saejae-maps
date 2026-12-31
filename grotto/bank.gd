extends Node3D
## pieces/의 지형 교체 장면이다. 원래 굴 판정에 산으로 이어지는 암반의 판정을 더한다.
## 그림은 mountainside.gd가 여기서 잰 자리를 읽어 따로 세운다. 이 파일은 그림을 읽지 않는다.
## 좁은 길을 피하는 좌우 폭과 실제 산에 묻히는 지점은 굴 입구를 등진 로컬 좌표(m).
const Solids = preload("res://src/geo/solids.gd")
# 기슭 바위의 판정 원형. 면마다 하나씩이고 가로, 세로, 높이가 1이며 밑면 가운데가 원점이다.
const ROCKS = preload("res://grotto/bank_rocks.tres")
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
# 좌우 경사면에서 천장으로 올라오는 단면. x는 폭에 대한 비율, y는 높이.
const PROFILE := [
	Vector2(0, 1), Vector2(.19, .986), Vector2(.38, .96), Vector2(.53, .93),
	Vector2(.68, .87), Vector2(.78, .81), Vector2(.86, .67), Vector2(.89, .54),
	Vector2(.94, .37), Vector2(.97, .11), Vector2(1., -.34)
]
# 굴을 나와 서낭돌로 걷는 줄이 시작하는 자리(z)와, 그 줄에서 앞줄 바위까지 비우는 폭. 몸의 반지름은 .35다.
const DOOR := -3.6
const LANE := .6

var place: Transform3D  # 굴의 자리. 아래의 점과 바위는 여기서 본 좌표다
var width := PROFILE.size() * 2 - 1  # 격자 한 줄의 점. 단면을 양옆으로 편 수다
var points: PackedVector3Array  # 산등성이의 격자. 입구에서 뒷산까지 width개씩 한 줄이다
var merge: PackedFloat32Array  # 점마다 뒷산과 하나가 된 몫
var rocks: Array[Rock]


## 기슭에 묻은 바위. 원형을 제자리에 앉힌다.
class Rock:
	var shape: int  # ROCKS의 몇 번째 면
	var side: int  # 입구 왼쪽이 -1, 오른쪽이 1
	var size: Vector3
	var spot: Vector3  # 밑면 가운데
	var taper: float

	func seat(v: Vector3) -> Vector3:
		var at := spot + v * size
		at.x += arm(v) * (breadth(v) - 1.0)
		return at

	# 방향이 같은 직립 기둥처럼 보이지 않도록 낮고 넓게 비스듬히 묻는다.
	# 굴에 닿는 안쪽 면은 고정하고 바깥 면만 기울인다.
	func breadth(v: Vector3) -> float:
		return 1.04 - taper * v.y

	func arm(v: Vector3) -> float:
		return (v.x + .5 * side) * size.x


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
			place = Solids.pose(row.at[0])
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
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	_ridge(SITES[key], RIDGES[key], rng, stage.ground)
	_talus(SITES[key], RIDGES[key], rng, plinth)
	Solids._attach(self, "Bank", 1, id, "cave", place * _faces())


# 첫 단면은 원본 아치 두께 안에서 시작한다. 중간은 양쪽 어깨가 따로 솟고,
# 마지막은 측정한 산비탈 밑까지 내려간다. 바닥과 천장은 막지 않는다.
func _ridge(site: Vector4, ridge: Vector2, rng: RandomNumberGenerator, ground: RefCounted) -> void:
	var count := PROFILE.size() - 1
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
			merge.append(maxf(join, flare * (1.0 - smoothstep(.12, 2.85, absf(gap)))))
			points.append(Vector3(x, y, z))


# 기슭에는 바위를 묻는다. 안쪽 끝도 통로 밖에 둔다.
func _talus(site: Vector4, ridge: Vector2, rng: RandomNumberGenerator, plinth: Vector3) -> void:
	for side: int in [-1, 1]:
		var radius := site.z if side < 0 else site.w
		var tip := minf(1.91, radius - 1.8)
		for j in 3:
			var rock := Rock.new()
			rock.shape = rng.randi_range(0, ROCKS.get_surface_count() - 1)
			rock.side = side
			rock.taper = .38 + .07 * j
			rock.size = Vector3(tip, rng.randf_range(1.55, 2.43), 3.2)
			rock.spot = Vector3(1.82 + .5 * tip, -.99, -1.23)
			if j == 1:
				rock.size = Vector3(tip * .73, .78, 1.43)
				rock.spot = Vector3(1.80 + .365 * tip, -.52, -2.64)
				# 서낭돌이 굴 옆에 붙은 B에서는 이 낮은 돌이 걷는 줄을 문다. 문설주 쪽으로 물린다.
				if plinth.x * side > 0.0:
					var way := (plinth.z - DOOR) / absf(plinth.x)
					var half := .5 * rock.size.x
					var lane := DOOR + maxf(way * (rock.spot.x - half), way * (rock.spot.x + half))
					rock.spot.z = maxf(rock.spot.z, lane + LANE + .5 * rock.size.z)
			elif j == 2:
				rock.size = Vector3(radius - 1.92, 2.95 + side * ridge.y, 4.35)
				rock.spot = Vector3(1.92 + .5 * rock.size.x, -.73, .55)
			rock.spot.x *= side
			rocks.append(rock)


## 산등성이 격자를 덮는 삼각형의 점 번호. 앞줄부터 왼쪽에서 오른쪽으로 간다.
func order() -> PackedInt32Array:
	var index := PackedInt32Array()
	for a in points.size() - width:
		if a % width != width - 1:
			index.append_array([a, a + 1, a + width, a + 1, a + width + 1, a + width])
	return index


func _faces() -> PackedVector3Array:
	var faces := PackedVector3Array()
	for i in order():
		faces.append(points[i])
	for rock in rocks:
		var rows := ROCKS.surface_get_arrays(rock.shape)
		var pos: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
		for i: int in rows[Mesh.ARRAY_INDEX]:
			faces.append(rock.seat(pos[i]))
	# 0.1 mm에 맞춰 같은 자리의 점을 하나로 붙인다.
	var solid := TriangleMesh.new()
	solid.create_from_faces(faces)
	return solid.get_faces()
