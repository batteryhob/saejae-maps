extends RefCounted
## 한 벌의 겉잎을 넓은 색면으로 접어 올린다. 접힌 잎, 뜰에 떨어진 잎 모두 한 번에 그린다.
const PALETTE := [
	Color(.706,.26,.061), Color(.869,.266,.042), Color(.96,.473,.048),
	Color(.947,.586,.091), Color(1.,.723,.142), Color(1.,.819,.234),
]
# 가운뎃맥 오른편의 반쪽. 접는 선 한 줄과 단풍의 다섯 갈래가 멀리서도 남도록 단순화한다.
const MAPLE := [Vector2(0,1.08), Vector2(.198,.48), Vector2(.315,.56), Vector2(.28,.296),
		Vector2(.808,.683), Vector2(.578,.225), Vector2(.663,.2), Vector2(.432,.083),
		Vector2(.836,-.165), Vector2(.428,-.22), Vector2(.244,-.18), Vector2(0,-.224)]
const OAK := [Vector2(0,1.17), Vector2(.3,1.), Vector2(.375,.763), Vector2(.315,.65),
		Vector2(.54,.55), Vector2(.49,.275), Vector2(.35,.211), Vector2(.427,.045),
		Vector2(.284,-.18), Vector2(0,-.27)]
const FAN := [Vector2(0,.729), Vector2(.127,.956), Vector2(.365,.949), Vector2(.609,.833),
		Vector2(.767,.61), Vector2(.718,.37), Vector2(.375,.057), Vector2(0,-.183)]

var _tool := SurfaceTool.new()
var _rng: RandomNumberGenerator
var _bed: Callable
var _floor: Callable
var _next := 0


func scatter(rng: RandomNumberGenerator, bed: Callable, ground: Callable) -> ArrayMesh:
	_rng = rng
	_bed = bed
	_floor = ground
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var phase := rng.randf_range(0., TAU)
	# 아래부터 비늘처럼 포갠다. 안쪽 잎이 아랫잎의 자루를 덮고 큰 잎 끝만 남는다.
	for row in 6:
		var count: int = [26, 22, 18, 14, 9, 5][row]
		var radius: float = [.565, .465, .368, .27, .164, .079][row]
		for i in count:
			var a := phase + TAU * (i + rng.randf_range(-.21,.21)) / count + row * 1.73
			var center := Vector2.from_angle(a) * Vector2(1.,.903) * (radius + rng.randf_range(-.022,.022))
			var fold := a - PI/2. + rng.randf_range(-1.26,1.26)
			if row == 0:
				fold = lerpf(fold, a - PI/2., .45)
			var kind := _choose(row)
			var tint := clampi(roundi(.61 * row + .53 * sin(3. * a + phase)) + rng.randi_range(0,1), 0, 4)
			if kind == 2:
				tint = 4 if row <= 3 else 5
			elif kind == 0:
				tint = mini(tint, 2 if i % 3 == 0 else 1)
			var span := rng.randf_range(.116,.155) + (.012 if row == 0 else 0.)
			_blade(center, fold, span, kind, tint, .014 + .012 * row + .005 * (i % 2))
	_blade(Vector2(.026,.0), phase, .145, 0, 1, .087)
	# 바람이 빠져나간 자리에만 몇 장 남긴다.
	for i in 4:
		var a: float = [.11, .38, .68, 3.58][i] + rng.randf_range(-.07,.07)
		var spot := Vector2.from_angle(a) * rng.randf_range(.713,.799)
		_blade(spot, rng.randf_range(0.,TAU), rng.randf_range(.083,.108), i%3, [1,3,4,0][i], 0.)
	_tool.generate_normals()
	return _tool.commit()


func _choose(row: int) -> int:
	var draw := _rng.randf()
	if draw < .07 + row * .018:
		return 2
	return 1 if draw > .40 + row * .048 else 0


func _blade(at: Vector2, yaw: float, size: float, kind: int, tint: int, lift: float) -> void:
	var blade: Array = [MAPLE,OAK,FAN][kind]
	var twist := _rng.randf_range(-.32,.32)
	var curl := _rng.randf_range(.026,.057) * size
	var width := _rng.randf_range(.94,1.11)
	var first := _next
	var count := 2 * (blade.size()-1)
	_tool.set_color(PALETTE[tint])
	_vertex(at, Vector2.ZERO, yaw, size, lift, 0., 0.)
	# 잎 끝까지 한 면으로 이으면 아랫장의 모서리가 윗장을 뚫는다. 중간에서도 흙의 곡면을 짚는다.
	for ring in [1, 2]:
		for j in count:
			var i := j + 1 - blade.size()
			var uv: Vector2 = blade[absi(i)] * (.5 * ring)
			uv.x *= signf(i)*width
			var crease := curl * (absf(uv.x) + .42*uv.y*uv.y + twist*uv.x)
			_vertex(at, uv, yaw, size, lift, crease, .5 * ring)
	for j in count:
		var a := first + 1 + j
		var b := first + 1 + (j+1)%count
		for v in [first,b,a, a,b,b+count, a,b+count,a+count]:
			_tool.add_index(v)


func _vertex(origin: Vector2, uv: Vector2, yaw: float, span: float, lift: float, curl: float, edge: float) -> void:
	var xz := origin + ((uv - Vector2(0,.32))*span).rotated(yaw)
	var y := float(_bed.call(xz)) if lift > 0. else float(_floor.call(xz))
	var tip := smoothstep(.51, .708, xz.length())
	var y0 := y + lift * (1. - .83*tip) + curl * (1. - .58*tip)
	_tool.set_uv(uv)
	_tool.set_uv2(Vector2(edge, 0.))
	_tool.add_vertex(Vector3(xz.x, y0 + .012, xz.y))
	_next += 1
