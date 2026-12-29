extends RefCounted
## 충돌 면을 그대로 비추는 무채색 표현. 조각, 진행 상태, 카메라를 읽기만 하므로 Skin과 Sky를 지워도 플레이는 같다.
##
## 조각마다 자식 Skin이 하나 붙는다. 지형은 충돌 물체의 삼각면에서 뽑고, 놓인 물건은 기능만 알리는 대역을 세운다.
## 길, 갈림길, 솟은 바위는 칠하지 않는다. 밝기가 알리는 것은 그 면에 설 수 있는지, 붙을 수 있는지뿐이다.
##
## 아트로 바꾸는 법: art/<map>/<id>.tscn을 넣으면 그 장면이 Skin이 된다. 하늘과 빛은 art/<map>/Sky.tscn이다.
## 지형(지면, 벽, 지물, 다리)의 원점은 맵의 원점이므로 맵 좌표로 만들고, 물건의 원점은 놓인 바닥이며 앞은 -Z다.
## id, 판정, 충돌은 조각에 남아 있어 바뀌지 않는다. 아트 장면에 딸려 온 충돌은 끄고 카메라는 지운다. docs/replacement.md

const WaterBlockout := preload("res://src/view/water_blockout.gd")
const POSE_PATH := "res://src/player/pose.gd"
const LAYER_WORLD := 1 << 0
const WATER_MAPS := ["g", "h", "i", "j", "k", "l", "m", "n", "o"]  # 계획 수면을 회색 면으로 보이는 맵. 물 계획이 없으면 그리지 않는다

# 면의 밝기(선형). 같은 빛에서 걷는 면, 잡히는 벽, 막힌 사면, 젖은 벽 순으로 밝다.
const WALK := 0.5
const GRIP := 0.3
const STEEP := 0.17
const SLICK := 0.055

const HAZE := Color(0.8, 0.8, 0.8)
const SUN_BEARING := 231.0  # 남서쪽 고정광. 맵 A의 Q5가 이 방향을 전제로 하고, 그림자가 늘 북동쪽을 가리킨다

# 경계 밖의 산. 근거와 검증 방법은 docs/horizon.md의 H 번호에 있고 값은 모두 가설이다.
const FAR_RINGS := [[36.0, 4.0], [84.0, 8.0], [300.0, 12.0]]  # [맵에서 여기까지, 고리와 점의 간격]. H-09
const MEND := 48.0  # 지면과 능선 규칙의 어긋남을 푸는 폭. H-02
const MEND_FINE := 24.0  # 둘레를 따라 이 거리 안에서 오르내리는 잔 어긋남은 이 폭에서 먼저 푼다
const SPUR_GAP := 125.0  # 지릉의 뿌리 양옆에 비우는 거리. H-04
const SPUR_LEAN := 55.0  # 지릉이 골 입구 쪽으로 비끼는 각도
const SPUR_ROOT := 60.0  # 뿌리의 사면. 지면의 능선보다 누우면 경계 바로 밖에서 옆 골을 덮는다
const SPUR_SLOPE := 38.0  # 다 벌어진 지릉의 사면. H-05
const SPUR_STEP := 45.0  # 지릉의 제어점 간격
const MOUTH := 65.0  # 골 입구 양옆에 비우는 거리. 맵이 입구 양옆에 세운 능선보다 좁아야 그 능선이 이어진다. H-07
const SOFT := 12.0  # 능선과 골이 만나는 자리를 둥글리는 높이차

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

## 표적에는 충돌이 없어 플레이어가 기둥 속이나 바로 뒤에 선다. 카메라에서 몸을 보는 길에 든 면만 비운다.
## 몸은 발밑(body) 위 0.3~1.5 m의 축으로 본다. 축 둘레 0.35 m는 다 비우고 0.6 m까지 점점이 잇는다.
## 양옆 윤곽은 남겨 표적이 어디 있는지 알린다. 해의 그림자는 평행 투영으로 그리므로 거기서는 비우지 않는다.
const TARGET := """
shader_type spatial;
render_mode diffuse_burley, specular_disabled;

uniform vec4 shade : source_color;
uniform vec3 body;

void fragment() {
	if (PROJECTION_MATRIX[3][3] == 0.0) {
		vec3 ray = normalize(VERTEX);
		vec3 low = (VIEW_MATRIX * vec4(body + vec3(0.0, 0.3, 0.0), 1.0)).xyz;
		vec3 rise = (VIEW_MATRIX * vec4(0.0, 1.2, 0.0, 0.0)).xyz;
		float lean = dot(ray, rise);
		float t = (lean * dot(ray, low) - dot(rise, low)) / max(dot(rise, rise) - lean * lean, 0.0001);
		vec3 near = low + rise * clamp(t, 0.0, 1.0);
		float along = dot(ray, near);
		float hides = smoothstep(0.0, 0.15, along - length(VERTEX));
		hides *= 1.0 - smoothstep(0.35, 0.6, distance(near, ray * along));
		vec3 side = normalize(cross((VIEW_MATRIX * MODEL_MATRIX[1]).xyz, ray));
		float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (grain < hides && abs(dot(normalize(NORMAL), side)) < 0.85) {
			discard;
		}
	}
	ALBEDO = shade.rgb;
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


## 지면 격자 밖으로 이어지는 산. fit()까지 마치면 읽기만 하므로 여러 작업자가 함께 부른다. 근거는 docs/horizon.md에 있다.
## 자리는 (s, gap)으로 적는다. s는 격자 둘레를 북서 모서리부터 시계 방향으로 따라간 길이, gap은 격자에서 떨어진 거리다.
class Beyond:
	var gaps := PackedFloat32Array([0.0])  # 고리마다의 gap. 고리 0은 격자의 가장자리 점 그대로다
	var parts: Array[Vector2i] = []  # 고리마다 동서로 뻗은 변과 남북으로 뻗은 변을 나눈 수
	var seam := PackedVector3Array()  # 격자의 가장자리 점. 충돌 면의 꼭짓점과 같은 식이라 값도 같다. H-01
	var normals := PackedVector3Array()  # 그 점의 법선

	var _cell: float
	var _base: float
	var _rect: Rect2
	var _core: Rect2  # 여기서 멀어지는 쪽이 바깥이다. 모서리를 도는 동안 방향이 서서히 바뀐다
	var _girth: float
	var _starts: PackedFloat32Array  # 북, 동, 남, 서쪽 변이 시작하는 s
	var _mouth: float  # 골 입구의 s. 맵은 들머리에서 위로 오르므로 들머리에 가장 가까운 자리로 본다. H-07
	var _mean := 0.0  # 둘레 능선 고도의 평균

	# 가장자리 점마다 한 칸
	var _open := PackedFloat32Array()  # 보이는 하늘의 몫
	var _pitch := PackedFloat32Array()  # 밖으로 1 m 나갈 때 지면이 오르는 높이
	var _rim := PackedFloat32Array()  # 고도를 둘레로 고른 값
	var _crest := PackedFloat32Array()  # 안쪽 200 m에서 가장 높은 땅을 둘레로 고른 값
	var _sharp := PackedFloat32Array()  # 지면이 능선 규칙보다 높은 만큼. H-02
	var _broad := PackedFloat32Array()  # 그것을 둘레로 고른 값

	# 능선마다 한 칸. 능선 r의 표본점은 _first[r]부터 _first[r + 1] 앞까지다
	var _first := PackedInt32Array([0])
	var _box: Array[Rect2] = []
	var _peak := PackedFloat32Array()
	var _mild := PackedFloat32Array()  # 가장 완만한 사면의 tan

	# 능선의 표본점마다 한 칸
	var _at := PackedVector2Array()
	var _top := PackedFloat32Array()
	var _run := PackedFloat32Array()
	var _left := PackedFloat32Array()
	var _right := PackedFloat32Array()

	func _init(data: Dictionary, ground: RefCounted) -> void:
		var grid := Grid.new(ground)
		var last := grid.size - Vector2i.ONE
		_cell = grid.cell
		_base = data["base_y"]
		_rect = Rect2(grid.origin, Vector2(last) * _cell)  # bounds가 격자 간격으로 나뉘지 않으면 지면은 bounds보다 조금 넓다
		_core = _rect.grow(minf(_rect.size.x, _rect.size.y) * -0.35)
		_girth = (_rect.size.x + _rect.size.y) * 2.0
		_starts = PackedFloat32Array([0.0, _rect.size.x, _girth * 0.5, _girth * 0.5 + _rect.size.x])
		parts.append(last)
		for band: Array in FAR_RINGS:
			while gaps[-1] < float(band[0]):
				var gap: float = gaps[-1] + float(band[1])
				gaps.append(gap)
				parts.append(Vector2i(((_rect.size + Vector2(gap, gap) * 2.0) / float(band[1])).round()))

		var heights := PackedFloat32Array()
		var spot := Vector2i.ZERO
		for way: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var inward: int = way.x * grid.size.x - way.y  # 안쪽으로 한 칸 갈 때 배열에서 건너뛰는 수
			var long: int = last.x if way.y == 0 else last.y
			var deep: int = mini(last.y if way.y == 0 else last.x, roundi(200.0 / _cell))
			for n: int in long:
				var at := spot.y * grid.size.x + spot.x
				var y := grid.heights[at]
				heights.append(y)
				seam.append(Vector3(grid.origin.x + spot.x * _cell, y, grid.origin.y + spot.y * _cell))
				normals.append(grid.normal(spot.x, spot.y))
				_open.append(grid.open(spot.x, spot.y))
				_pitch.append((y - grid.heights[at + inward * 4]) / (_cell * 4.0))
				for far: int in range(4, deep + 1, 4):
					y = maxf(y, grid.heights[at + inward * far])
				_crest.append(y)
				spot += way
		_rim = _blur(heights, 24.0)
		_crest = _blur(_crest, 60.0)
		for y: float in _crest:
			_mean += y / _crest.size()
		_sharp.resize(seam.size())
		_sharp.fill(0.0)
		_broad = _blur(_sharp, MEND_FINE)

		for prop: Dictionary in data["props"]:
			if prop["id"] == data["default_entry"]:
				_mouth = _along(Vector2(prop["pos"].x, prop["pos"].z))
		for ridge: Dictionary in data["ridges"]:
			_raise(ground.trace(ridge["pts"], 12.0))
		for root: int in _roots(heights):
			_raise(ground.trace(_spur(root), 20.0))

	## 고리 0에서 규칙만으로 셈한 높이와 지면의 차이를 적는다. 그 뒤로 side()가 이 차이를 메운다. H-02
	func fit(bare: Array) -> void:
		var n := 0
		for made: Array in bare:
			for point: Vector3 in made[0]:
				_sharp[n] = seam[n].y - point.y
				n += 1
		_broad = _blur(_sharp, MEND_FINE)

	## 고리의 네 변 중 하나. [점, 색]을 준다. 변은 북쪽부터 시계 방향이고 끝 모서리는 다음 변이 갖는다.
	func side(ring: int, turn: int) -> Array:
		var gap := gaps[ring]
		var count: int = parts[ring][turn % 2]
		var box := _rect.grow(gap)
		var corners := PackedVector2Array([
				box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
		var join := 1.0 - smoothstep(0.0, MEND, gap)
		var fine := 1.0 - smoothstep(0.0, MEND_FINE, gap)
		var blunt := minf(1.0 + gap * 0.15, 14.0)  # 성긴 그물에서도 마루가 톱니가 되지 않게 멀수록 둥글다
		var spots := PackedVector2Array()
		var ways := PackedFloat32Array()
		var beds := PackedFloat32Array()
		for n: int in count:
			var t := float(n) / count
			var s: float = _starts[turn] + _rect.size[turn % 2] * t
			spots.append(corners[turn].lerp(corners[(turn + 1) % 4], t))
			ways.append(s)
			beds.append(_bed(s, gap))
		var points := PackedVector3Array()
		var colors := PackedColorArray()
		for first: int in range(0, count, 12):
			var last := mini(first + 12, count) - 1
			var low := INF
			for n: int in range(first, last + 1):
				low = minf(low, beds[n])
			var reach := spots[first].distance_to(spots[last]) * 0.5 + blunt
			var near := _sift((spots[first] + spots[last]) * 0.5, reach, low - SOFT)
			for n: int in range(first, last + 1):
				var y := beds[n]
				for segs: PackedInt32Array in near:
					var top := -INF
					for i: int in segs:
						top = maxf(top, _flank(spots[n], i, blunt))
					var close := maxf(SOFT - absf(y - top), 0.0)
					y = maxf(y, top) + close * close / (4.0 * SOFT)
				y += lerpf(_read(_broad, ways[n]), _read(_sharp, ways[n]), fine) * join
				var sky := clampf(0.7 + 0.6 * (y - beds[n]) / maxf(_relief(ways[n], gap), 1.0), 0.7, 1.0)
				sky = lerpf(sky, _read(_open, ways[n]), join)
				points.append(Vector3(spots[n].x, y, spots[n].y))
				colors.append(Color(sky, sky, sky, join))
		return [points, colors]

	## 이웃한 고리를 삼각형으로 꿰맨다. 두 고리가 점을 함께 쓰므로 틈이 없고, 간격이 0보다 크므로 세로로 선 면도 없다. H-01
	func sew(sides: Array) -> Array:
		var points := seam.duplicate()
		var colors := PackedColorArray()
		for sky: float in _open:
			colors.append(Color(sky, sky, sky))
		for made: Array in sides:
			points.append_array(made[0])
			colors.append_array(made[1])
		var ups := PackedVector3Array()
		ups.resize(points.size())
		ups.fill(Vector3.ZERO)
		var index := PackedInt32Array()
		var inner := 0  # 안쪽 고리의 첫 점
		for ring: int in parts.size() - 1:
			var inside := (parts[ring].x + parts[ring].y) * 2
			var outside := (parts[ring + 1].x + parts[ring + 1].y) * 2
			var outer := inner + inside
			var a := 0
			var b := 0
			for turn: int in 4:
				var a_end: int = a + parts[ring][turn % 2]
				var b_end: int = b + parts[ring + 1][turn % 2]
				var a_step := 1.0 / (a_end - a)
				var b_step := 1.0 / (b_end - b)
				var a_mid := a_step * 0.5
				var b_mid := b_step * 0.5
				while a < a_end or b < b_end:
					# 다음 변의 가운데가 뒤처진 고리부터 나아가야 삼각형이 길게 눕지 않는다
					var one := outer + b % outside
					var two := one
					var three := inner + a % inside
					if b == b_end or (a < a_end and a_mid < b_mid):
						a += 1
						a_mid += a_step
						two = inner + a % inside
					else:
						b += 1
						b_mid += b_step
						two = outer + b % outside
					index.append(one)
					index.append(two)
					index.append(three)
					var up := (points[three] - points[one]).cross(points[two] - points[one])
					ups[one] += up
					ups[two] += up
					ups[three] += up
			inner = outer
		for n: int in ups.size():
			ups[n] = normals[n] if n < normals.size() else ups[n].normalized()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = ups
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = index
		return arrays

	## 능선이 닿지 않는 골바닥. 경계의 사면이 밖으로 계속 낮아지도록 가장자리보다 40 m 아래에서 시작한다. H-05
	func _bed(s: float, gap: float) -> float:
		var near := maxf(_read(_rim, s) - 40.0, _base)
		return lerpf(near, _base + _relief(s, gap) * 0.5, smoothstep(0.0, 200.0, gap))

	## 먼 능선이 넘지 않는 높이. 가까이는 그쪽 둘레 능선을, 멀리는 둘레 전체의 평균을 따른다. H-06
	func _relief(s: float, gap: float) -> float:
		return lerpf(_read(_crest, s), _mean, 0.65 * gap / gaps[-1]) - _base

	func _read(row: PackedFloat32Array, s: float) -> float:
		var u := fposmod(s / _cell, row.size())
		var n := int(u)
		return lerpf(row[n % row.size()], row[(n + 1) % row.size()], u - n)

	## 둘레를 따라 앞뒤 reach m를 평균한다.
	func _blur(row: PackedFloat32Array, reach: float) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		var wide := roundi(reach / _cell)
		var sum := 0.0
		for n: int in range(-wide, wide + 1):
			sum += row[posmod(n, row.size())]
		for n: int in row.size():
			out.append(sum / (wide * 2 + 1))
			sum += row[(n + wide + 1) % row.size()] - row[posmod(n - wide, row.size())]
		return out

	## 지릉의 뿌리가 될 가장자리 점. 높은 자리부터 고르고 그 양옆을 비운다. 맵의 능선이 경계를 넘는 자리가 먼저 잡힌다. H-04
	## rest는 가장자리의 고도이며 고른 자리를 지워 나간다.
	func _roots(rest: PackedFloat32Array) -> PackedInt32Array:
		var out := PackedInt32Array()
		var pick := roundi(_mouth / _cell) % rest.size()
		var wide := roundi(MOUTH / _cell)
		while rest[pick] > -INF:
			for n: int in range(pick - wide, pick + wide + 1):
				rest[posmod(n, rest.size())] = -INF
			wide = roundi(SPUR_GAP / _cell)
			for n: int in rest.size():
				if rest[n] > rest[pick]:
					pick = n
			if rest[pick] > -INF:
				out.append(pick)
		return out

	## 지릉 하나의 제어점. 밖으로 나가며 골 입구 쪽으로 비끼고, 입구 앞과 그 맞은편에서는 곧게 나간다. H-04, H-07
	## 마루는 경계에서 지면의 기울기를 이어받아 안부를 지나고, 다음 봉우리에서도 _relief()를 넘지 않는다. H-05, H-06
	func _spur(root: int) -> Array:
		var out := []
		var p := Vector2(seam[root].x, seam[root].z)
		var y := seam[root].y
		var pitch := clampf(_pitch[root], -0.6, 0.4)
		var phase := root * 0.37  # 이웃한 지릉의 굽이와 봉우리가 나란히 서지 않게 자리마다 다르다
		for n: int in 30:
			var run := n * SPUR_STEP
			var grown := smoothstep(0.0, 140.0, run)
			var slope := lerpf(SPUR_ROOT, SPUR_SLOPE, grown)
			out.append([p.x, y, p.y, slope, slope])
			if _gap(p) > gaps[-1]:
				break
			var ahead := wrapf(_mouth - _along(p), _girth * -0.5, _girth * 0.5)
			var lean := signf(ahead) * smoothstep(MOUTH, MOUTH * 2.0, absf(ahead))
			lean *= smoothstep(0.0, 150.0, _girth * 0.5 - absf(ahead)) * grown
			var away := (p - p.clamp(_core.position, _core.end)).normalized()
			p += away.rotated(deg_to_rad(SPUR_LEAN) * lean + 0.2 * sin(run / 32.0 + phase)) * SPUR_STEP
			var s := _along(p)
			var gap := _gap(p)
			var high := _relief(s, gap)
			var low := _bed(s, gap) + high * 0.2 * smoothstep(0.0, 200.0, gap)  # 골바닥에 잠기면 능선이 끊겨 보인다
			y = clampf(y + pitch * SPUR_STEP, low, _base + high)
			var aim := _base + high * (0.9 + 0.1 * cos(run / 37.0 + phase))
			pitch = lerpf(pitch, clampf((aim - y) / (SPUR_STEP * 2.0), -0.5, 0.4), 0.4)
		return out

	func _gap(p: Vector2) -> float:
		var over := (p - p.clamp(_rect.position, _rect.end)).abs()
		return maxf(over.x, over.y)

	## p에서 가장 가까운 가장자리의 s. 격자 안팎 어디서든 부른다.
	func _along(p: Vector2) -> float:
		var q := p.clamp(_rect.position, _rect.end)
		var from := q - _rect.position
		var to := _rect.end - q
		var least := minf(minf(from.x, to.x), minf(from.y, to.y))
		if from.y == least:
			return from.x
		if to.x == least:
			return _starts[1] + from.y
		if to.y == least:
			return _starts[2] + to.x
		return _starts[3] + to.y

	## 능선 하나를 더한다. 행은 ground.gd의 trace()가 준 [x, 고도, z, 누적 길이, 왼쪽 경사, 오른쪽 경사]다.
	func _raise(rows: Array) -> void:
		var start: PackedFloat32Array = rows[0]
		var box := Rect2(start[0], start[2], 0.0, 0.0)
		var peak := -INF
		var mild := INF
		for row: PackedFloat32Array in rows:
			_at.append(Vector2(row[0], row[2]))
			_top.append(row[1])
			_run.append(row[3])
			_left.append(tan(deg_to_rad(row[4])))
			_right.append(tan(deg_to_rad(row[5])))
			box = box.expand(_at[-1])
			peak = maxf(peak, row[1])
			mild = minf(mild, minf(_left[-1], _right[-1]))
		_first.append(_at.size())
		_box.append(box)
		_peak.append(peak)
		_mild.append(mild * 0.8)  # 곁줄기에서 사면이 눕는 몫까지

	## mid에서 reach 안의 어디서든 low를 넘을 수 있는 선분을 능선별로 추린다.
	func _sift(mid: Vector2, reach: float, low: float) -> Array[PackedInt32Array]:
		var out: Array[PackedInt32Array] = []
		for r: int in _peak.size():
			var box := _box[r]
			if _peak[r] - _mild[r] * (mid.distance_to(mid.clamp(box.position, box.end)) - reach) < low:
				continue
			var segs := PackedInt32Array()
			for i: int in range(_first[r], _first[r + 1] - 1):
				var q := Geometry2D.get_closest_point_to_segment(mid, _at[i], _at[i + 1])
				if maxf(_top[i], _top[i + 1]) - _mild[r] * (mid.distance_to(q) - reach) >= low:
					segs.append(i)
			if not segs.is_empty():
				out.append(segs)
		return out

	## 능선의 한 선분이 p에 만드는 높이. ground.gd의 식에 둥근 등과, 사면을 따라 나고 드는 곁줄기를 더했다. H-03
	func _flank(p: Vector2, i: int, blunt: float) -> float:
		var ab := _at[i + 1] - _at[i]
		var ap := p - _at[i]
		var long := maxf(_run[i + 1] - _run[i], 0.01)
		var t := clampf(ap.dot(ab) / (long * long), 0.0, 1.0)
		var v := ap - ab * t
		var far := v.length()
		var left := 0.5 + 0.5 * v.cross(ab) / maxf(far * long, 0.01)
		var fall := lerpf(lerpf(_right[i], _right[i + 1], t), lerpf(_left[i], _left[i + 1], t), left)
		fall *= 1.0 + 0.2 * sin(lerpf(_run[i], _run[i + 1], t) / 11.0 + left * 2.2)
		return lerpf(_top[i], _top[i + 1], t) - fall * (sqrt(far * far + blunt * blunt) - blunt)


## 놓인 물건의 대역. 조각이 알린 상태에 맞춰 보일 부분만 바꾼다. 판정과 시간은 조각이 갖는다.
class Proxy extends Node3D:
	var tail: Node3D  # 억새여우의 꼬리. 살랑거려서 억새와 구별된다
	var embers: Node3D  # 찬 순간 튀는 것. 모닥불의 불씨, 차는 돌의 부스러기
	var _when: Dictionary = {}  # 부분 → 보이는 상태 목록. 여기에 없는 부분은 늘 보인다

	func _ready() -> void:
		if tail != null:
			var sway := create_tween().set_loops().set_trans(Tween.TRANS_SINE)
			sway.tween_property(tail, ^"rotation:z", 0.2, 0.9)
			sway.tween_property(tail, ^"rotation:z", -0.2, 0.9)

	func put(part: Node3D, at: Vector3, states: Array = []) -> void:
		part.position = at
		add_child(part)
		if not states.is_empty():
			_when[part] = states

	func on_state(state: String) -> void:
		for part: Node3D in _when:
			part.visible = state in _when[part]
		if embers != null and state == "out":
			_settle_embers()
			var burst := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
			burst.tween_callback(embers.show)
			burst.tween_property(embers, ^"scale", Vector3.ONE, 0.3).from(Vector3.ONE * 0.05)
			burst.tween_interval(0.9)
			burst.tween_callback(embers.hide)

	## 불씨마다 다 퍼졌을 때의 자리에서 바닥을 찾아 높이를 맞춘다. 불의 높이로 고르게 펴면 오르막에서 땅에 묻힌다.
	## 불을 찰 때 한 번만 잰다. 불에서 45° 안에 바닥이 없으면 불의 높이로 둔다.
	func _settle_embers() -> void:
		var space := get_world_3d().direct_space_state
		for ember: Node3D in embers.get_children():
			ember.position.y = 0.0
			var spot := to_global(ember.position)
			var reach := Vector3.UP * ember.position.length()
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(spot + reach, spot - reach, LAYER_WORLD))
			if not hit.is_empty():
				ember.position.y = to_local(hit["position"]).y


## 표적의 대역. TARGET이 비울 자리를 알도록 플레이어의 발밑을 넘긴다. 표적들이 재질 하나를 함께 쓴다.
class Target extends Proxy:
	var _player: Node3D
	var _tone: ShaderMaterial

	func _init(player: Node3D, tone: ShaderMaterial) -> void:
		_player = player
		_tone = tone

	func _process(_delta: float) -> void:
		_tone.set_shader_parameter(&"body", _player.global_position)


## 차는 돌의 대역. 차이면 조각이 남긴 path를 그대로 굴러가 그 끝에 잠깐 남고, 다시 찰 수 있을 때 제자리에 돌아와 있다.
## 판정은 찬 순간 조각이 이미 끝냈다. 양옆의 부스러기는 표적을 멈추는 폭이며, 막혀서 짧게 굴렀으면 거기까지만 보인다.
## 눈덩이도 이 대역을 쓴다. 굴러간 만큼 커지는 것만 다르다.
class Rock extends Proxy:
	const RISE := 0.3  # 바닥에서 돌의 가운데까지
	var rolling: Node3D  # 굴러가는 동안에만 보이는 돌
	var swell := 0.0  # 1 m 굴러갈 때마다 커지는 비율
	var _piece: Node3D

	func _init(piece: Node3D) -> void:
		_piece = piece

	func on_state(state: String) -> void:
		super(state)
		if state != "out":
			return
		for chip: Node3D in embers.get_children():
			chip.visible = -chip.position.z <= _piece.run
		_roll(0.0)
		rolling.show()
		var roll := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		roll.tween_method(_roll, 0.0, _piece.path.size() - 1.0, 0.3)  # 부스러기가 퍼지는 시간과 같다
		roll.tween_interval(0.9)
		roll.tween_callback(rolling.hide)

	## at은 path의 몇 번째 점까지 왔는가이다. 간 거리만큼 앞으로 구른다.
	func _roll(at: float) -> void:
		var path: PackedVector3Array = _piece.path
		var n := int(at)
		var spot := path[n].lerp(path[mini(n + 1, path.size() - 1)], at - n)
		var grown: float = 1.0 + at * _piece.STEP * swell
		rolling.scale = Vector3.ONE * grown
		rolling.position = to_local(spot) + Vector3.UP * RISE * grown
		rolling.rotation.x = -at * _piece.STEP / RISE / grown


## 낙엽더미의 대역. 흩날린 잎은 찬 순간 조각이 정한 거리까지만 보인다. 막혀서 짧게 퍼졌으면 그 너머의 잎은 숨긴다.
class Leaves extends Proxy:
	var _piece: Node3D

	func _init(piece: Node3D) -> void:
		_piece = piece

	func on_state(state: String) -> void:
		super(state)
		if state == "out":
			for leaf: Node3D in embers.get_children():
				leaf.visible = Vector2(leaf.position.x, leaf.position.z).length() <= _piece.run + 0.01


## map_root가 조각과 플레이어를 모두 세운 뒤 한 번 부른다. 이미 Skin이 있는 조각은 건드리지 않는다.
static func dress(map: Node3D) -> void:
	var tones := _tones()
	for piece: Node3D in map.get_tree().get_nodes_in_group(&"piece"):
		if map.is_ancestor_of(piece) and not piece.has_node(^"Skin"):
			_wear(piece, _skin(map, piece, tones))
	if not map.has_node(^"Sky"):
		var sky := _art(map, "Sky")
		if sky == null:
			sky = _sky(map.data, map.ground, tones["ground"])
		sky.name = "Sky"
		map.add_child(sky)
	map.get_viewport().msaa_3d = Viewport.MSAA_4X  # 능선과 벽의 윤곽이 계단지지 않게 한다


static func _skin(map: Node3D, piece: Node3D, tones: Dictionary) -> Node3D:
	var id: String = piece.get_meta(&"id")
	var kind: String = piece.get_meta(&"kind")
	var art := _art(map, id)
	if art != null:
		return art
	if kind == "player":
		return _body(tones)
	if piece is Area3D:
		return _stand_in(piece, kind, tones)
	if kind == "ground" and piece.scene_file_path.is_empty():  # 충돌을 교체한 지면은 높이 격자와 어긋날 수 있다
		var skin := _terrain(piece, map.ground, tones["ground"])
		if map.data["map"] in WATER_MAPS:
			var water := _art(map, "Water")
			var planned := ResourceLoader.exists("res://maps/%s_water.gd" % map.data["map"])
			if water == null and planned and DisplayServer.get_name() != "headless":
				water = WaterBlockout.new().build(map)
			if water != null:
				water.name = "Water"
				skin.add_child(water)
		return skin
	return _shell(piece, tones)


static func _wear(piece: Node3D, skin: Node3D) -> void:
	skin.name = "Skin"
	piece.add_child(skin)
	if skin.has_method(&"on_state") and piece.has_signal(&"state_changed"):
		skin.call(&"on_state", piece.call(&"state"))
		piece.connect(&"state_changed", Callable(skin, &"on_state"))


## 그림을 바꿀 장면. 쓸 수 없는 장면은 이유를 알리고 null을 준다.
static func _art(map: Node3D, id: String) -> Node3D:
	var path: String = map.swap_path("art", id)
	if path == "":
		return null
	var scene := load(path) as PackedScene
	var root: Node = scene.instantiate() if scene != null else null
	# 카메라와 충돌 모양도 Node3D다. 충돌 모양이 루트면 조각의 바로 밑에 붙어 판정을 넓힌다
	if not root is Node3D or root is Camera3D or root is CollisionShape3D or root is CollisionPolygon3D:
		push_error("blockout: %s 아트를 쓰지 않는다. 루트는 그림을 담는 Node3D여야 한다(지금은 %s): %s" % [
				id, root.get_class() if root != null else "열리지 않는 장면", path])
		if root != null:
			root.free()
		return null
	var cameras := _drop_cameras(root)
	if cameras > 0:
		push_warning("blockout: %s 아트에 든 카메라 %d개를 지웠다: %s" % [id, cameras, path])
	# 모델에 딸려 온 충돌이 길과 벽을 바꾸면 그레이박스에서 검수한 플레이와 달라진다.
	# CSG, GridMap, SoftBody3D는 CollisionObject3D가 아니면서 충돌을 만들므로 속성으로 찾는다
	var bodies: Array = root.find_children("*", "", true, false)
	bodies.append(root)
	bodies = bodies.filter(func(node: Node) -> bool: return "collision_layer" in node)
	for body: Node in bodies:
		body.set(&"collision_layer", 0)
		body.set(&"collision_mask", 0)
	if not bodies.is_empty():
		push_warning("blockout: %s 아트에 든 충돌을 껐다(노드 %d개). 충돌까지 바꾸려면 pieces/에 넣는다: %s" % [id, bodies.size(), path])
	return root as Node3D


## 딸려 온 카메라를 지우고 그 수를 준다. 꺼진 카메라도 남겨 두면 지금 카메라가 사라질 때 엔진이 대신 켠다.
## SubViewport 안의 카메라는 제 화면만 그리므로 둔다.
static func _drop_cameras(node: Node) -> int:
	var count := 0
	for child in node.get_children():
		if child is Camera3D:
			child.free()
			count += 1
		elif not child is Viewport:
			count += _drop_cameras(child)
	return count


static func _tones() -> Dictionary:
	var shader := Shader.new()
	shader.code = SURFACE
	var tones := {}
	# 이름은 벽과 지물이 붙인 충돌 물체의 이름과 같다. [이름, 설 수 있는 면, 나머지, facet]
	for tone: Array in [
			["ground", WALK, STEEP, 0.55], ["solid", WALK, STEEP, 0.0],
			["grip", WALK, GRIP, 0.0], ["slick", SLICK, SLICK, 0.0]]:
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter(&"walk", tone[1])
		material.set_shader_parameter(&"other", tone[2])
		material.set_shader_parameter(&"facet", tone[3])
		tones[tone[0]] = material
	var crown := ShaderMaterial.new()
	crown.shader = Shader.new()
	crown.shader.code = CROWN
	tones["crown"] = crown
	# 놓인 물건은 먹과 분필 두 가지를 함께 쓴다. 밝은 바닥과 어두운 사면 어느 쪽 앞에서도 한쪽은 남는다.
	tones["ink"] = _plain(0.13)
	tones["chalk"] = _plain(0.93, 0.12)
	tones["glow"] = _plain(1.0, 1.0)
	tones["reed"] = _plain(0.45)
	var target := ShaderMaterial.new()  # 먹과 같은 빛깔이다
	target.shader = Shader.new()
	target.shader.code = TARGET
	target.set_shader_parameter(&"shade", tones["ink"].albedo_color)
	tones["target"] = target
	return tones


static func _plain(value: float, glow: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(value, value, value)
	material.roughness = 1.0
	material.metallic_specular = 0.0
	material.emission_enabled = glow > 0.0
	material.emission = Color(glow, glow, glow)
	return material


# 지형 ---------------------------------------------------------------------

static func _terrain(piece: Node3D, ground: RefCounted, tone: Material) -> Node3D:
	var soups: Array[PackedVector3Array] = []
	for holder: CollisionShape3D in _holders(piece):
		soups.append((holder.shape as ConcavePolygonShape3D).get_faces())
	var grid := Grid.new(ground)
	var weave := func(n: int) -> Array:
		return grid.weave(soups[n])
	var skin := Node3D.new()
	for arrays: Array in _spread(soups.size(), weave):
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		skin.add_child(_solid(mesh, tone))
	return skin


## 충돌 물체마다 면을 그대로 옮긴 그물 하나. 모난 면이 살아야 고깔과 부채의 옆면과 밑면이 갈려 보인다.
static func _shell(piece: Node3D, tones: Dictionary) -> Node3D:
	var skin := Node3D.new()
	for holder: CollisionShape3D in _holders(piece):
		var shape := holder.shape as ConcavePolygonShape3D
		if shape == null:
			push_warning("blockout: 삼각면이 아닌 충돌은 그리지 않는다. art 장면을 함께 넣는다: %s" % piece.name)
			continue
		var place := piece.global_transform.affine_inverse() * holder.global_transform
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(-1)
		tool.set_color(Color.WHITE)  # SURFACE가 AO로 읽는다. 비워 두면 그늘이 검게 죽을 수 있다
		for point: Vector3 in place * shape.get_faces():
			tool.add_vertex(point)
		tool.generate_normals()
		var tone: Material = tones.get(String(holder.get_parent().name), tones["solid"])
		skin.add_child(_solid(tool.commit(), tone))
	return skin


static func _holders(piece: Node3D) -> Array[Node]:
	return piece.find_children("*", "CollisionShape3D", true, false)


# 대역 ---------------------------------------------------------------------

## 몸은 PLAYER의 pose.gd가 실제 접점에 손발을 놓아 그린다. 그 파일을 쓸 수 없으면 캡슐만 한 기둥으로 자리를 보인다.
static func _body(tones: Dictionary) -> Node3D:
	var pose := load(POSE_PATH) as GDScript
	if pose != null and pose.can_instantiate():
		return pose.new()
	push_error("blockout: 손발 없이 몸의 자리만 그린다. 쓸 수 없는 파일: %s" % POSE_PATH)
	var skin := Proxy.new()
	skin.put(_post(0.35, 0.35, 1.8, tones["chalk"]), Vector3(0.0, 0.9, 0.0))
	return skin


## 물건이 무엇이고 지금 어떤 상태인지만 알린다. 앞은 -Z이고 원점은 바닥이다. start와 hint는 보이지 않는다.
static func _stand_in(piece: Node3D, kind: String, tones: Dictionary) -> Proxy:
	var skin: Proxy
	match kind:
		"dummy":
			skin = Target.new(piece.map.player, tones["target"])
		"kickrock", "snow":
			skin = Rock.new(piece)
		"leaf":
			skin = Leaves.new(piece)
		_:
			skin = Proxy.new()
	var ink: Material = tones["ink"]
	var chalk: Material = tones["chalk"]
	match kind:
		"portal", "gate":  # 문턱의 폭을 두 기둥으로 보인다. 관문은 높고 들보가 있으며 조건을 채우면 빗장이 풀린다
			var tall := 5.0 if kind == "gate" else 2.6
			var half: float = piece.row["w"] * 0.5
			for side: float in [-half, half]:
				skin.put(_post(tall * 0.08, tall * 0.06, tall + 1.0, ink), Vector3(side, (tall - 1.0) * 0.5, 0.0))
				skin.put(_ball(tall * 0.16, tall * 0.1, chalk), Vector3(side, tall, 0.0))
			if kind == "gate":
				skin.put(_slab(Vector3(half * 2.0 + 1.4, 0.4, 0.5), ink), Vector3(0.0, tall - 0.5, 0.0))
				skin.put(_slab(Vector3(half * 2.0, 0.2, 0.16), chalk), Vector3(0.0, 1.2, 0.0), ["shut"])
		"prayer":
			skin.put(_slab(Vector3(1.0, 0.08, 0.8), ink), Vector3(0.0, 0.04, 0.0))
			skin.put(_slab(Vector3(0.6, 1.1, 0.16), chalk), Vector3(0.0, 0.55, -1.0))
			skin.put(_lamp(6.0, 0.7), Vector3(0.0, 1.5, -0.5))
		"plinth":  # 깔린 기단 위로 쌓은 돌의 수만큼 층이 는다. 넷이면 모두 다섯 층이다
			skin.put(_post(0.75, 0.68, 0.34, ink), Vector3(0.0, 0.1, 0.0))
			for n: int in range(1, 5):
				var seen: Array = ["1", "2", "3", "4"].slice(n - 1)
				skin.put(_ball(1.16 - n * 0.16, 0.3, chalk), Vector3(0.0, 0.14 + n * 0.25, 0.0), seen)
		"stone":
			skin.put(_ball(0.6, 0.38, chalk), Vector3(0.0, 0.17, 0.0))
			skin.put(_post(0.305, 0.305, 0.05, ink), Vector3(0.0, 0.17, 0.0))
		"loot":
			skin.put(_post(0.24, 0.2, 0.08, ink), Vector3(0.0, 0.04, 0.0))
			_stand_in_item(skin, piece.row["item"], ink, chalk)
		"fox":
			_stand_in_fox(skin, String(piece.name), tones)
		"npc":
			if piece.row["role"] == "midboss":
				_stand_in_spot(skin, ink, chalk)
			else:  # 장인. 앞에 놓인 모루가 보는 쪽을 알린다
				skin.put(_post(0.34, 0.2, 1.3, ink), Vector3(0.0, 0.65, 0.0))
				skin.put(_ball(0.3, 0.34, chalk), Vector3(0.0, 1.45, 0.0))
				skin.put(_post(0.36, 0.03, 0.2, ink), Vector3(0.0, 1.66, 0.0))
				skin.put(_slab(Vector3(0.6, 0.4, 0.35), chalk), Vector3(0.0, 0.2, -0.8))
		"fire":
			_stand_in_fire(skin, piece, tones)
		"splash":
			_stand_in_splash(skin, piece, tones)
		"leaf":
			_stand_in_leaf(skin, piece, tones)
		"snow":
			_stand_in_snow(skin, piece, tones)
		"kickrock":
			_stand_in_rock(skin, piece, tones)
		"dummy":  # 서 있으면 멀쩡하고, 멈춘 동안 뒤로 젖혀지며 머리 위에 고리가 뜬다
			for lean: float in [0.0, 14.0]:
				var post := Proxy.new()
				post.rotation_degrees = Vector3(lean, 0.0, 0.0)
				post.put(_post(0.35, 0.3, 1.8, tones["target"]), Vector3(0.0, 0.9, 0.0))
				post.put(_post(0.35, 0.35, 0.14, chalk), Vector3(0.0, 1.35, 0.0))
				if lean > 0.0:
					post.put(_ring(0.42, tones["glow"]), Vector3(0.0, 2.1, 0.0))
				skin.put(post, Vector3.ZERO, ["stunned"] if lean > 0.0 else ["idle"])
		"lever":
			skin.put(_slab(Vector3(0.24, 0.8, 0.24), ink), Vector3(0.0, 0.4, 0.0))
			for lean: float in [-40.0, 40.0]:
				var arm := Proxy.new()
				arm.rotation_degrees = Vector3(lean, 0.0, 0.0)
				arm.put(_post(0.04, 0.05, 0.7, chalk), Vector3(0.0, 0.35, 0.0))
				skin.put(arm, Vector3(0.0, 0.75, 0.0), ["open"] if lean < 0.0 else ["shut"])
	return skin


static func _stand_in_item(skin: Proxy, item: String, ink: Material, chalk: Material) -> void:
	match item:
		"gotgam":  # 납작한 열매와 꼭지
			skin.put(_ball(0.36, 0.22, chalk), Vector3(0.0, 0.19, 0.0))
			skin.put(_post(0.03, 0.02, 0.12, ink), Vector3(0.0, 0.34, 0.0))
		"herb":  # 벌어진 잎 세 장
			for turn: float in [0.0, 120.0, 240.0]:
				var leaf := _post(0.05, 0.0, 0.42, chalk)
				leaf.rotation_degrees = Vector3(26.0, turn, 0.0)
				skin.put(leaf, Vector3(0.0, 0.26, 0.0))
		"sansam":  # 아래로 갈라진 뿌리와 잎
			for turn: float in [0.0, 120.0, 240.0]:
				var root := _post(0.0, 0.07, 0.36, chalk)
				root.rotation_degrees = Vector3(16.0, turn, 0.0)
				skin.put(root, Vector3(0.0, 0.24, 0.0))
			skin.put(_ball(0.22, 0.1, ink), Vector3(0.0, 0.46, 0.0))
		"trace_g", "trace_h", "trace_i":
			# 얇은 비늘 세 장을 세워 필드 아이템과 구분한다.
			for n: int in 3:
				var scale_mark := _ball(0.48 - n * 0.06, 0.12, chalk)
				scale_mark.rotation_degrees.x = 50.0
				skin.put(scale_mark, Vector3(0, 0.25 + 0.3 * n, 0))
			skin.put(_ring(0.36, ink), Vector3.UP * 0.11)
		"story":  # 사연을 내려 적은 판. 본편의 인물이 들어올 자리라 사람을 세우지 않는다
			for side: float in [-0.36, 0.36]:
				skin.put(_post(0.05, 0.05, 1.5, ink), Vector3(side, 0.75, 0.0))
			skin.put(_slab(Vector3(0.72, 0.9, 0.06), chalk), Vector3(0.0, 0.95, 0.0))
			for line: float in [-0.2, 0.0, 0.2]:
				skin.put(_slab(Vector3(0.06, 0.62, 0.1), ink), Vector3(line, 0.95, 0.0))
		"help":  # 받침에 세운 둥근 증표
			skin.put(_post(0.07, 0.05, 0.9, ink), Vector3(0.0, 0.45, 0.0))
			var token := _ring(0.36, chalk)
			token.rotation_degrees.x = 90.0
			skin.put(token, Vector3(0.0, 1.22, 0.0))
			skin.put(_ball(0.34, 0.34, chalk), Vector3(0.0, 1.22, 0.0))
		"skirt":  # 횃대에 걸린 치마. 사람 키에 가까운 종 모양이라 발치에 놓인 먹을 것과 멀리서도 갈린다
			skin.put(_post(0.04, 0.04, 1.5, ink), Vector3(0.0, 0.75, 0.0))
			skin.put(_slab(Vector3(1.0, 0.06, 0.06), ink), Vector3(0.0, 1.46, 0.0))
			skin.put(_post(0.5, 0.17, 0.95, chalk), Vector3(0.0, 0.85, 0.0))
			skin.put(_post(0.2, 0.19, 0.12, ink), Vector3(0.0, 1.32, 0.0))


## 필드 중간보스가 설 자리. 바닥의 X는 지도의 표시와 같은 모양이고, 네 끝의 낮은 말뚝은 멀리서 자리를 알린다.
## 상대가 정해지기 전이라 몸을 세우지 않는다. X와 말뚝은 고르지 않은 바닥에서 뜨지 않도록 아래로 묻힌다. 치수는 [가설].
static func _stand_in_spot(skin: Proxy, ink: Material, chalk: Material) -> void:
	for turn: float in [45.0, 135.0]:
		var bar := _slab(Vector3(2.4, 0.4, 0.24), ink)
		bar.rotation_degrees = Vector3(0.0, turn, 0.0)
		skin.put(bar, Vector3(0.0, -0.14, 0.0))
	for turn: float in [45.0, 135.0, 225.0, 315.0]:
		var end := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(turn)) * 1.2
		skin.put(_post(0.08, 0.06, 1.4, ink), end + Vector3.UP * 0.2)
		skin.put(_ball(0.22, 0.16, chalk), end + Vector3.UP * 0.9)


## 숨어 있을 때는 억새 위로 꼬리만 나온다. 찾으면 억새가 걷히고 여우가 드러난다.
static func _stand_in_fox(skin: Proxy, id: String, tones: Dictionary) -> void:
	var ink: Material = tones["ink"]
	var chalk: Material = tones["chalk"]
	skin.put(_reeds(id, tones["reed"]), Vector3.ZERO, ["hidden"])
	var tail := Proxy.new()
	tail.put(_ball(0.2, 0.8, chalk), Vector3(0.0, 0.4, 0.0))
	tail.put(_ball(0.32, 0.8, chalk), Vector3(0.0, 0.95, 0.0))
	tail.put(_ball(0.14, 0.3, ink), Vector3(0.0, 1.4, 0.0))
	skin.tail = tail
	skin.put(tail, Vector3(0.0, 0.2, 0.0), ["hidden"])
	var fox := Proxy.new()
	fox.put(_ball(0.42, 0.72, chalk), Vector3(0.0, 0.36, 0.0))
	fox.put(_ball(0.34, 0.3, chalk), Vector3(0.0, 0.8, -0.12))
	for side: float in [-0.1, 0.1]:
		fox.put(_post(0.06, 0.0, 0.18, ink), Vector3(side, 1.0, -0.1))
	var brush := _ball(0.26, 0.8, chalk)
	brush.rotation_degrees = Vector3(50.0, 0.0, 0.0)
	fox.put(brush, Vector3(0.0, 0.32, 0.45))
	skin.put(fox, Vector3.ZERO, ["found"])


## 가는 줄기만 세운 풀숲. 부딪히지 않으며 지형의 윤곽을 가릴 만큼 높거나 넓지 않다.
static func _reeds(id: String, tone: Material) -> MultiMeshInstance3D:
	var blade := CylinderMesh.new()
	blade.bottom_radius = 0.035
	blade.top_radius = 0.0
	blade.height = 1.0
	blade.radial_segments = 4
	blade.rings = 1
	var field := MultiMesh.new()
	field.transform_format = MultiMesh.TRANSFORM_3D
	field.mesh = blade
	field.instance_count = 110
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	for n: int in field.instance_count:
		var spot := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 1.9
		var tall := rng.randf_range(1.0, 1.35)
		var lean := Basis.from_euler(Vector3(rng.randf_range(-0.16, 0.16), 0.0, rng.randf_range(-0.16, 0.16)))
		field.set_instance_transform(n, Transform3D(
				lean * Basis.from_scale(Vector3(1.0, tall, 1.0)), Vector3(spot.x, tall * 0.5 - 0.15, spot.y)))
	var reeds := MultiMeshInstance3D.new()
	reeds.multimesh = field
	reeds.material_override = tone
	return reeds


## 차면 fire.gd가 불씨가 튄 쪽을 앞으로 돌린다. 튄 자리는 실제로 표적을 멈추는 거리와 각도까지만 놓는다.
## 그 판정은 높낮이를 보지 않는다. 여기서는 평면의 자리만 정하고 높이는 찰 때 _settle_embers()가 바닥에서 잰다.
static func _stand_in_fire(skin: Proxy, piece: Node3D, tones: Dictionary) -> void:
	for turn: float in [0.0, 60.0, 120.0]:
		var stick := _post(0.07, 0.07, 1.0, tones["ink"])
		stick.rotation_degrees = Vector3(0.0, turn, 90.0)
		skin.put(stick, Vector3(0.0, 0.08, 0.0))
	skin.put(_post(0.3, 0.0, 0.9, tones["glow"]), Vector3(0.0, 0.55, 0.0), ["lit"])
	skin.put(_lamp(8.0, 0.9), Vector3(0.0, 1.0, 0.0), ["lit"])
	skin.embers = Node3D.new()
	for far: float in [0.45, 0.72, 1.0]:
		for side: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var ember := _ball(0.16, 0.16, tones["glow"])
			var away := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(side * piece.SPREAD_DEG))
			ember.position = away * piece.REACH * far
			skin.embers.add_child(ember)
	skin.put(skin.embers, Vector3.UP * 0.12)  # 불씨가 바닥에서 뜨는 높이. 퍼지는 동안에도 줄지 않는다
	skin.embers.hide()


## 바닥에 고인 웅덩이. 고리는 찰 수 있을 때만 보이고, 튄 물은 실제로 표적을 멈추는 부채꼴 안에만 놓는다.
static func _stand_in_splash(skin: Proxy, piece: Node3D, tones: Dictionary) -> void:
	skin.put(_post(0.84, 0.72, 0.3, tones["ink"]), Vector3.DOWN * 0.1)
	for radius: float in [0.35, 0.63]:
		skin.put(_ring(radius, tones["chalk"]), Vector3.UP * 0.075, ["set"])
	skin.embers = Node3D.new()
	for n: int in range(1, 6):
		var reach: float = piece.REACH * n / 5.0
		for side: int in [-1, 0, 1]:
			var chip := _ball(0.25, 0.4, tones["chalk"])
			var off: float = side * piece.spread(reach) * 0.85
			chip.position = Vector3(off, 0.0, -sqrt(reach * reach - off * off))
			skin.embers.add_child(chip)
	skin.put(skin.embers, Vector3.UP * 0.14)
	skin.embers.hide()


## 쌓인 낙엽. 봉긋한 더미와 잎은 찰 수 있을 때만 보이고, 납작한 자리는 남아 돌아올 곳을 알린다.
## 흩날린 잎은 실제로 표적을 멈추는 부채꼴 안에만 놓는다.
static func _stand_in_leaf(skin: Leaves, piece: Node3D, tones: Dictionary) -> void:
	skin.put(_post(0.95, 0.8, 0.3, tones["ink"]), Vector3.DOWN * 0.1)
	skin.put(_ball(1.5, 0.8, tones["ink"]), Vector3.UP * 0.05, ["set"])
	for n: int in 11:
		var turn := n * 137.5  # 황금각이라 잎이 줄을 서지 않는다
		var out := 0.66 * sqrt(n / 11.0)
		var leaf := _slab(Vector3(0.4, 0.03, 0.24), tones["chalk"])
		leaf.rotation_degrees = Vector3(0.0, turn, -50.0 * out)  # 가장자리로 갈수록 더미를 따라 눕는다
		skin.put(leaf, Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(turn)) * out + Vector3.UP * (0.47 - out * out * 0.5), ["set"])
	skin.embers = Node3D.new()
	for n: int in range(1, 6):
		var along: float = piece.REACH * n / 5.0
		for side: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var chip := _slab(Vector3(0.34, 0.03, 0.2), tones["chalk"])
			chip.rotation_degrees = Vector3(18.0, n * 47.0 + side * 80.0, 12.0)
			chip.position = Vector3(side * piece.spread(along) * 0.9, 0.0, -along).limit_length(piece.REACH)
			skin.embers.add_child(chip)
	skin.put(skin.embers, Vector3.UP * 0.14)
	skin.embers.hide()


## 쌓인 눈. 봉긋한 더미는 찰 수 있을 때만 보이고, 차면 눈덩이가 굴러가며 커진다. 납작한 자리는 남아 돌아올 곳을 알린다.
## 양옆에 떨어진 눈은 표적을 멈추는 폭의 양 끝이라 멀수록 벌어진다.
static func _stand_in_snow(skin: Rock, piece: Node3D, tones: Dictionary) -> void:
	skin.put(_post(0.95, 0.8, 0.3, tones["ink"]), Vector3.DOWN * 0.1)
	skin.put(_ball(1.5, 1.1, tones["chalk"]), Vector3.UP * 0.08, ["set"])
	skin.put(_ball(0.85, 0.7, tones["chalk"]), Vector3(0.18, 0.5, 0.1), ["set"])
	skin.swell = 0.25  # 7 m를 가면 지름 0.6 m가 1.6 m 남짓이 된다
	skin.rolling = Node3D.new()
	skin.rolling.add_child(_ball(Rock.RISE * 2.0, Rock.RISE * 2.0, tones["chalk"]))
	skin.rolling.add_child(_ring(Rock.RISE + 0.02, tones["ink"]))  # 구르는 것이 보이게 두른 띠
	skin.put(skin.rolling, Vector3.UP * Rock.RISE)
	skin.rolling.hide()
	skin.embers = Node3D.new()
	for n: int in range(1, 6):
		var along: float = piece.REACH * n / 5.0
		for side: float in [-1.0, 1.0]:
			var chip := _ball(0.36, 0.22, tones["chalk"])
			chip.position = Vector3(side * piece.spread(along), 0.0, -along)
			skin.embers.add_child(chip)
	skin.put(skin.embers, Vector3.UP * 0.06)
	skin.embers.hide()


## 차는 돌은 어둡고 모난 덩어리라 희고 둥근 소원성취돌과 갈린다. 넓은 받침은 돌이 나간 동안에도 남아 돌아올 자리를 알린다.
## 받침은 기운 바닥에서 뜨지 않도록 아래로 묻힌다. 부스러기는 실제로 표적을 멈추는 폭의 양 끝에만 놓는다.
static func _stand_in_rock(skin: Rock, piece: Node3D, tones: Dictionary) -> void:
	skin.put(_post(0.6, 0.52, 0.3, tones["ink"]), Vector3(0.0, -0.09, 0.0))
	skin.put(_lump(tones), Vector3.UP * Rock.RISE, ["set"])
	skin.rolling = _lump(tones)
	skin.put(skin.rolling, Vector3.UP * Rock.RISE)
	skin.rolling.hide()
	var reach: float = piece.REACH
	var wide: float = piece.HALF_WIDTH
	skin.embers = Node3D.new()
	for n: int in range(1, 6):
		for side: float in [-1.0, 1.0]:
			var chip := _slab(Vector3(0.24, 0.1, 0.16), tones["chalk"])
			chip.rotation_degrees = Vector3(0.0, n * 47.0 * side, 0.0)
			chip.position = Vector3(wide * side, 0.0, reach * n / -5.0)
			skin.embers.add_child(chip)
	skin.put(skin.embers, Vector3.UP * 0.06)
	skin.embers.hide()


## 모난 돌 한 덩이. 먹빛 덩어리 밖으로 분필빛 모서리가 비어져 나온다. 원점은 가운데다.
static func _lump(tones: Dictionary) -> Node3D:
	var lump := Node3D.new()
	for part: Array in [
			[Vector3(0.66, 0.5, 0.56), Vector3(16.0, 24.0, 9.0), "ink"],
			[Vector3(0.52, 0.5, 0.48), Vector3(-24.0, 66.0, 20.0), "chalk"]]:
		var face := _slab(part[0], tones[part[2]])
		face.rotation_degrees = part[1]
		lump.add_child(face)
	return lump


static func _post(bottom: float, top: float, tall: float, tone: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.height = tall
	mesh.radial_segments = 10
	mesh.rings = 1
	return _solid(mesh, tone)


static func _ball(wide: float, tall: float, tone: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = wide * 0.5
	mesh.height = tall
	mesh.radial_segments = 12
	mesh.rings = 6
	return _solid(mesh, tone)


static func _slab(size: Vector3, tone: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _solid(mesh, tone)


static func _ring(radius: float, tone: Material) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - 0.05
	mesh.outer_radius = radius
	mesh.rings = 20
	mesh.ring_segments = 6
	return _solid(mesh, tone)


static func _solid(mesh: Mesh, tone: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = tone
	return part


static func _lamp(reach: float, power: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.omni_range = reach
	lamp.light_energy = power
	lamp.light_specular = 0.0
	return lamp


# 하늘 ---------------------------------------------------------------------

## 고른 하늘과 고정된 빛 둘. 하늘과 안개의 밝기가 같아 능선이 멀수록 하늘에 녹고 겹친 순서가 읽힌다.
static func _sky(data: Dictionary, ground: RefCounted, tone: Material) -> Node3D:
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = HAZE
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color.WHITE
	air.ambient_light_energy = 0.65
	air.fog_enabled = true
	air.fog_light_color = HAZE
	air.fog_density = 0.0016  # 100 m에서 15%, 300 m에서 38%, 600 m에서 62%
	var world := WorldEnvironment.new()
	world.environment = air

	var sun := _beam(SUN_BEARING, 46.0, 1.0)
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.85
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 240.0
	# 해를 등진 벽에서도 솟은 바위의 옆면이 갈려 보이게 하는 반대쪽 빛. 그림자는 없다.
	var fill := _beam(SUN_BEARING + 160.0, 24.0, 0.3)

	var sky := Node3D.new()
	for node: Node in [world, sun, fill, _distance(data, ground, tone)]:
		sky.add_child(node)
	return sky


## bearing은 빛이 오는 쪽을 북쪽에서 시계 방향으로 잰 방위, high는 고도각이다.
static func _beam(bearing: float, high: float, energy: float) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-high, 180.0 - bearing, 0.0)
	light.light_energy = energy
	light.light_specular = 0.0
	return light


## 지면 격자의 끝에서 밖으로 300 m. 맵 끝의 구멍을 없애고 능선이 그 너머로 이어지게 하는 덩어리이며 충돌과 그림자가 없다.
## 산속의 체감은 맵 안의 지형이 맡는다. 여기를 높여 맵의 얕은 골을 가리지 않는다.
static func _distance(data: Dictionary, ground: RefCounted, tone: Material) -> MeshInstance3D:
	var beyond := Beyond.new(data, ground)
	var edge := func(n: int) -> Array:
		return beyond.side(0, n)
	beyond.fit(_spread(4, edge))
	var ring := func(n: int) -> Array:
		return beyond.side(1 + (n >> 2), n & 3)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(
			Mesh.PRIMITIVE_TRIANGLES, beyond.sew(_spread((beyond.gaps.size() - 1) * 4, ring)))
	var far := _solid(mesh, tone)
	far.name = "Distance"
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return far


## work(0)부터 work(count - 1)까지를 여러 스레드로 나눠 돌리고 결과를 순서대로 준다.
static func _spread(count: int, work: Callable) -> Array:
	var out := []
	out.resize(count)
	var lock := Mutex.new()
	var one := func(n: int) -> void:
		var made: Variant = work.call(n)
		lock.lock()
		out[n] = made
		lock.unlock()
	WorkerThreadPool.wait_for_group_task_completion(
			WorkerThreadPool.add_group_task(one, count, -1, true, "blockout"))
	return out
