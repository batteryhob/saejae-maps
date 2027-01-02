extends RefCounted
## 산을 세운 뒤 길로 깎은 높이 격자. 데이터만 읽고 장면, 표현, 진행 상태는 모른다.
## 형태마다의 근거와 제약은 docs/terrain.md의 T 번호에 있다.
##
## 맨산 = base_y와 능선들의 부드러운 최댓값. 데이터가 정한 산이다. 마루에 촘촘히 적은 톱니만 사면으로 내려가며 닳는다. T-12
## 산   = 맨산 - 물골. 물골 사이에 남은 산이 지능선이고, 그 등은 벼랑과 어깨로 끊기며 내려온다. 두 능선이 만나는 골바닥과 길 옆의 낮은 둑은 그대로 두어 새 통로를 내지 않는다
## 지면 = 산을 floor마다의 범위 [y - d, y + d - 물러난 몫]으로 자른 값. d는 계약서의 e * tan(사면)이다
## 걷는 어깨로 적은 사면은 산 쪽으로 SHOULDER쯤에서 끝나고 그 뒤로 산이 다시 선다. T-06
## 층이 다른 두 floor의 범위가 어긋나면 d의 비율로 잇는다.
## 침식은 깎기만 한다. 데이터대로 트인 시선은 그대로 트인다. 돋우는 곳은 둥글린 마루의 양옆뿐이다. T-11
## 데이터가 가린다고 적은 시선을 침식이 열면 그 앞을 가리던 산만 적은 대로 되돌린다. T-14

const CELL := 1.5
const CHUNK := 32  # 충돌 구획 한 변의 칸 수. 48 m
const PLOT := 48  # 능선과 floor를 처음 추리는 구획 한 변의 칸 수. 72 m. 여기서 절반씩 쪼개며 다시 추린다
const SPOT := 12  # 작업 하나가 높이를 내는 칸 수. 18 m. 이만큼 쪼갠 목록으로 골바닥을 먼저 정하고 그 목록을 이어 쓴다
const BLOCK := 6  # 더 쪼개지 않는 칸 수. 9 m
const RIDGE_STEP := 8.0
const FLOOR_STEP := 2.5
const STRIP := 24  # 길 한 조각의 선분 수. 자리를 물을 때 조각의 상자로 먼 길을 건너뛴다
const TOE := CELL * 0.5  # 사면은 가장자리보다 반 칸 밖에서 솟는다. 격자에 잘린 뒤에도 평균 폭이 선언한 폭과 같다
const VALLEY := 8.0  # 능선끼리 만나는 골을 둥글리는 높이차. 두 면의 높이가 같은 자리는 이 값의 4분의 1만큼 솟는다. 키우면 낮은 마루 위로 트인 시선이 막힌다
const BACK := 5.0  # 벽선 뒤의 경계. 앞은 발치 고도, 뒤는 꼭대기 고도
const TOP_END := 11.0
const BAND_TAN := 3.7320508  # tan 75도
const SHADOW := 6.0  # 벽 끝에서 이만큼 비켜야 경계 너머의 floor가 온전히 영향을 준다

const LEAN := 0.2  # 1 m 내려가는 동안 물골이 옆으로 비끼는 거리의 최솟값. 마루가 기울면 사면이 가장 급하게 내려가는 쪽을 따라 더 비낀다
const SIDE := 9.0  # 마루의 왼쪽 골과 오른쪽 골을 서로 반대로 미는 거리. 두 사면의 골이 생선 뼈처럼 마주 서지 않는다
const FAN := 24.0  # 능선 끝을 도는 사분원을 마루의 이 길이로 친다. 코끝에는 늘 지능선의 등이 온다
const OUTER := 90.0  # 비낀 물골이 능선 끝을 넘어갈 때 쓸 여분
const RUNG := 5.0  # 골바닥의 깊이를 정해 두는 간격. 마루에서 멀어지는 거리로 잰다
const RUNGS := 33  # 그 수. 마루에서 160 m보다 먼 자리는 마지막 값을 쓴다
const BLEND := 8.0  # 사면의 한 점이 마루의 어느 자리에 딸렸는지를 이 높이차 안의 조각들로 평균한다
const DEEP := 28.0  # 침식이 산을 낮추는 한계
const SINK := VALLEY + 72.0  # 가장 높은 능선보다 이만큼 낮은 능선은 높이도 침식도 바꾸지 못한다
const HOLD := 0.92  # tan 42.6도. 물골이 어귀로 가며 얕아지는 동안에도 바닥은 이보다 눕지 않는다. 걷는 한계 40도보다 가파르다
const BANK := 8.0  # 길 옆에서 이 높이까지의 둑은 조금만 깎는다
const BASE_REACH := 18.0  # 길이 침식을 붙드는 범위. e * tan(사면)으로 잰다
const FREE := 18.0  # 그 밖에서, 또는 산이 길 옆 벽에 잘리는 모서리 위에서 길이 침식을 놓아주는 범위
const CALM := 34.0  # 가린 시선을 되살리느라 침식을 재우는 반경. 가운데 12 m는 적은 산 그대로다. T-14
const STAND := 1.15  # tan 49도. 길 옆 비탈에 파인 홈의 바닥도 이보다 눕지 않아 걷는 길이 되지 않는다
const CRAG := 7.0  # 지능선의 벼랑이 한 칸(RUNG)에 산보다 더 떨어지는 높이. 키우면 벼랑의 모서리가 격자에 잘려 톱니로 선다. T-15
const TALL := 14.0  # 벼랑 하나가 산에서 떨어지는 높이의 한계. T-15
const BENCH := 1.1  # tan 48도. 길 옆 앞면이 끝난 자리의 턱. 앞면의 윗선이 비끼는 만큼 턱도 눕는데, 물골이 가장 많이 비껴도(0.8) 41도가 남는다. T-16
const FRONT := 13.0  # 산의 지능선이 이어지지 않는 비탈의 앞면 높이. 자리에 따라 절반까지 낮거나 높다. T-16
const SCREE := 0.6  # tan 31도. 비탈 밑에 쌓여 걸을 수 있는 너덜
const SKIRT := 0.87  # tan 41도. 너덜과 벽 사이의 비탈. 걷는 한계보다 조금 가팔라 밝기가 바닥과 벽의 중간으로 보인다
const LOSS := 17.0  # 길 옆 비탈이 물러나며 낮아지는 한계. 멀리 있는 floor를 버릴 때 여유로 쓴다
const WALKS := 0.65  # tan 33도. 이보다 완만하게 적은 사면은 걷는 어깨다
const SHUT := 1.28  # tan 52도. 계약서에서 막힌 사면의 가장 완만한 각도
const BAY := 34.0  # 비탈 밑이 물러난 자리의 간격
const NOOK := 15.0  # 그 사이의 바위 코를 다시 나누는 잔 홈의 간격
const CLEFT := 14.0  # 비탈의 넓은 앞면을 가르는 좁은 홈의 간격. T-13
const SLOT := 3.6  # 홈이 앞면보다 깊이 들어가는 가로 거리의 한계. 그 위로는 앞면과 나란히 선다
const PLAIN := 40.0  # 능선이 닿지 않는 고른 땅은 뒤에 이만큼 높은 산이 선 셈으로 친다. 그 땅을 판 비탈은 홈이 윗선까지 간다. T-13
const SCARP := 0.45  # 다른 floor가 깎은 비탈까지 1 m 남을 때마다 물러날 수 있는 높이. 두 비탈이 만나는 등에서 0이라 그 높이는 데이터 그대로다
const CROWN := 0.7  # 뒤에 선 마루까지 1 m 남을 때마다 물러날 수 있는 높이. SCARP처럼 낮추면 홈이 높은 벽의 아래 3분의 1에만 남는다. T-13
const SHOULDER := 20.0  # 걷는 어깨가 산 쪽으로 이어지는 거리. 자리에 따라 5 m까지 넓어지거나 좁아진다
const RISE := 1.43  # tan 55도. 어깨가 끝난 자리에서 산이 다시 서는 각도
const RIM := 6.0  # 비탈과 산이 만나는 모서리를 둥글리는 높이차
const CORNER := 9.0  # 두 비탈이 만나는 모서리를 둥글리는 높이차
const LONE := 2.0  # 삼각형으로 이어진 이웃 모두보다 홀로 솟을 수 있는 높이. 1.26 m(40도) 밑으로 낮추면 깎은 자리가 걷는 면이 된다. T-18
const SEAM := 0.3  # 굽은 능선에서 이웃한 조각의 이음매를 둥글리는 높이차
const ROUND := 3.5  # 마루를 둥글리는 반경의 배수. 여기서 끊어도 어긋남이 1 mm에 못 미친다
const NICK := 0.7  # 마루에서 한 칸 안을 더 평평하게 하는 거리의 제곱(m²). 키우면 톱니가 더 줄지만 48도 마루가 걷는 길로 이어진다. T-11
const TOOTH := 10.0  # 마루의 톱니가 사면에서 닳는 높이의 한계. 이보다 크게 솟은 꼭지는 남는 만큼 지능선으로 이어진다
const WEAR := 12.0  # 마루에서 이만큼 멀어지면 톱니 밑의 갈비가 절반쯤 닳는다
const HUSH := 14.0  # 벽 띠에서 4 m 밖부터 침식이 온전해지기까지의 거리
const ROOM := {"trail": 3.2, "gully": 3.2, "stream": 3.6, "shelf": 1.5, "pad": 2.8}  # 비탈 밑이 물러나는 거리. 너른 자리는 1.4배까지 간다
const DISH := {"trail": 0.3, "gully": 0.42, "stream": 0.42, "shelf": 0.16}  # 길바닥의 낮은 줄이 적은 고도보다 낮은 깊이

const SHORE := 2.5  # 물길 끝에서 이 안에 물을 막는 땅이 있으면 둑을 쌓지 않는다. water.gd가 적은 폭 밖으로 물가를 찾는 3 m보다 짧다. 아래까지 T-17
const LEVEE := 0.75  # 둑마루의 반폭. 마루 전체가 격자 한 칸이라 어느 방향으로 뻗어도 끊기지 않는다
const BEACH := 0.55  # tan 29도. 둑이 물속으로 내려가는 사면
const RAMP := 0.4  # tan 22도. 둑의 등이 길과 벽 앞 평지로 내려가는 사면. 걸어 넘는다
const HEAP := 0.95  # 벽 앞 평지에서 둑이 솟는 한도. 더 솟아야 하면 발치가 그만큼 오른 데까지 물러난다. schema.gd는 선언한 발치에서 1 m까지 받는다
const LIP := 1.5  # 물이 떨어지기 전의 이 길이에는 둑을 세우지 않는다. 격자 한 칸이라 폭포 입술의 단면이 그대로다
const GUARD := 1.6  # 벽 앞 보호선. 여기까지는 둑이 선언한 발치를 돋우지 않는다. tests/cap_spec.gd는 이 선의 실제 지면을 발치에서 0.4 m까지만 받는다

var origin := Vector2.ZERO
var cell: float = CELL
var size := Vector2i.ZERO
var heights := PackedFloat32Array()

var _base: float = 0.0
var _gain: float = 0.0  # 데이터의 rough. 0이면 적은 그대로이고 1.5에서 더 커지지 않는다
var _waves: FastNoiseLite

# 능선. 표본점마다 한 칸이고, 다음 점과 이어지는 칸의 번호가 _all.flanks에 있다.
var _r_at := PackedVector2Array()
var _r_ab := PackedVector2Array()
var _r_way := PackedVector2Array()  # ab / |ab|². 점과 곱하면 선분 위의 자리 0~1이 나온다
var _r_left := PackedVector2Array()
var _r_form := PackedVector4Array()  # [고도, 두 사면 tan의 평균, 왼쪽이 평균보다 가파른 몫, 마루를 둥글리는 반경]
var _r_turn := PackedVector4Array()  # 다음 점까지 form이 바뀌는 양
var _r_rib := PackedVector4Array()  # [톱니가 왼쪽 사면에서 닳는 높이, 오른쪽 사면에서 닳는 높이, 다음 점까지 그 둘이 바뀌는 양]. T-12
var _r_steep := PackedFloat32Array()  # 1 m 움직일 때 이 조각의 사면이 변할 수 있는 높이
var _r_knee := PackedFloat32Array()  # 이보다 낮은 사면에는 마루의 둥글림이 닿지 않는다
var _r_swell := PackedFloat32Array()  # 둥글림이 사면을 돋우는 한계
var _r_run := PackedFloat32Array()  # 첫 점부터의 길이
var _r_long := PackedFloat32Array()  # 선분의 길이. 마지막 점은 0
var _r_gully := PackedInt32Array()  # 이 점이 든 물골. 사면의 점이 드는 물골을 여기서부터 앞뒤로 찾는다
var _r_total := PackedFloat32Array()  # 능선의 길이. 여기부터 넷은 능선마다 한 칸이다
var _r_lean := PackedFloat32Array()
var _r_lane := PackedFloat32Array()
var _r_ends := PackedVector2Array()  # 첫 물골이 시작하고 마지막 물골이 끝나는 자리

# 물골. 능선마다 이어진 칸을 차지하고, 자리는 마루를 따라 온 거리로 적는다. T-01
var _g_span := PackedVector4Array()  # [앞 등, 골머리, 뒤 등, 지류가 합칠 때까지 마루에서 내려온 거리]
var _g_fork := PackedVector2Array()  # [왼쪽, 오른쪽] 사면에서 지류가 벌어진 쪽과 몫. -1~1
var _g_bulks := PackedVector4Array()  # 등이 크게 나서는 정도 0~1. [왼쪽 앞 등, 왼쪽 뒤 등, 오른쪽 앞 등, 오른쪽 뒤 등]. T-15, T-16
var _g_beds := PackedVector2Array()  # 물골마다 왼쪽과 오른쪽 바닥을 RUNGS칸씩. [깎는 깊이, 둘째 능선보다 1 m 높을 때마다 깎을 수 있는 깊이]
var _g_rims := PackedVector2Array()  # 물골마다 그 앞 등을 _g_beds와 같은 순서와 꼴로. 뒤 등은 다음 물골의 앞 등이다. T-15

# pad가 아닌 floor. 배열 규칙은 능선과 같고 번호는 _all.steps에 있다.
var _f_end := PackedByteArray()  # 1은 길의 첫 점, 2는 마지막 점
var _f_at := PackedVector2Array()
var _f_ab := PackedVector2Array()
var _f_way := PackedVector2Array()  # 표본점에서 길이 나아가는 방향. 앞뒤 선분의 한가운데라 이웃한 선분이 같은 법선을 쓴다
var _f_left := PackedVector2Array()
var _f_inv := PackedFloat32Array()
var _f_y := PackedFloat32Array()
var _f_edge := PackedVector4Array()  # [오른쪽 폭, 왼쪽 폭, 오른쪽 사면의 tan, 왼쪽 사면의 tan]
var _f_wide := PackedFloat32Array()  # 넓은 쪽 폭 + TOE
var _f_slim := PackedFloat32Array()  # 좁은 쪽 폭 + TOE
var _f_flat := PackedFloat32Array()  # 완만한 쪽 사면의 tan
var _f_steep := PackedFloat32Array()  # 가파른 쪽 사면의 tan. 어깨 뒤에 서는 비탈까지 덮도록 RISE보다 작게 두지 않는다
var _f_room := PackedFloat32Array()
var _f_dish := PackedFloat32Array()
var _f_bend := PackedVector2Array()  # [왼쪽, 오른쪽]으로 굽은 정도 1/m. 앞뒤 표본점까지의 최댓값이라 굽이의 중심에 닿기 전에 홈을 거둔다

var _all := Near.new()  # 맵 전체의 능선, floor, 벽. 구획마다 여기서 추린다
var _places: Array[Place] = []  # 지면을 깎거나 돋우는 자리를 데이터에 적힌 순서로. 자리의 id를 물을 때 쓴다
var _axes: Array[Axis] = []  # _g_beds와 같은 순서의 물길. 바닥과 등을 정하고 나면 비운다
var _nears: Array[Near] = []  # SPOT 구획마다 추린 목록. 높이를 다 내면 비운다
var _lock := Mutex.new()


## 지면의 높이를 정하는 자리 하나.
class Place:
	var id: String
	var box: Rect2
	var wide: float = 0.0  # box 밖으로 나가는 폭

	func away(p: Vector2) -> float:
		return p.distance_to(p.clamp(box.position, box.end))


## 길 하나가 표본 배열에서 차지하는 구간.
class Strip extends Place:
	var first: int
	var last: int


## 다각형 바닥. 변마다 양 끝 꼭짓점의 사면각을 이어 쓴다.
class Pad extends Place:
	var poly := PackedVector2Array()
	var ab := PackedVector2Array()  # 꼭짓점에서 다음 꼭짓점까지
	var way := PackedVector2Array()  # ab / |ab|²
	var slope := PackedFloat32Array()
	var open := PackedFloat32Array()  # 비탈에 홈을 낼 수 있으면 1. 안으로 꺾인 꼭짓점은 가장 가까운 변이 건너뛰는 자리라 0이다
	var mid := Vector2.ZERO
	var y: float
	var tilt := Vector2.ZERO
	var low: float = INF
	var high: float = -INF
	var flat: float = INF  # 가장 완만한 사면과 가장 가파른 사면의 tan. 규칙은 _f_flat, _f_steep과 같다
	var steep: float = RISE
	var room: float

	func level(p: Vector2) -> float:
		return y + tilt.dot(p - mid)

	func holds(p: Vector2) -> bool:
		return box.has_point(p) and Geometry2D.is_point_in_polygon(p, poly)

	## 가장 가까운 변의 번호에 그 변 위의 자리 0~1을 더한 값.
	func rim(p: Vector2) -> float:
		var found: float = 0.0
		var best: float = INF
		for i: int in poly.size():
			var ap := p - poly[i]
			var t: float = clampf(ap.dot(way[i]), 0.0, 0.9999)
			var far: float = (ap - ab[i] * t).length_squared()
			if far < best:
				best = far
				found = i + t
		return found

	## 다각형까지의 거리. 안이면 0.
	func edge(p: Vector2) -> float:
		if holds(p):
			return 0.0
		var at: float = rim(p)
		return p.distance_to(poly[int(at)] + ab[int(at)] * (at - int(at)))


## 벽선이 지면에 남기는 두 띠. 벽면 자체는 wall.gd가 만든다.
class Band extends Place:
	var line := PackedVector2Array()  # 벽을 마주 보고 왼쪽에서 오른쪽
	var foot := PackedFloat32Array()
	var top := PackedFloat32Array()
	var low: float = INF
	var high: float = -INF
	var run := PackedFloat32Array()
	var cut := PackedVector2Array()  # 벽선을 BACK만큼 뒤로 물린 경계
	var apron: float

	## 벽선을 따라 u만큼 간 자리에서 벽 앞으로 out만큼 나온 점.
	func point(u: float, out: float) -> Vector2:
		var i: int = clampi(run.bsearch(u, false) - 1, 0, line.size() - 2)
		var ab := line[i + 1] - line[i]
		return line[i] + (ab * (u - run[i]) - Vector2(ab.y, -ab.x) * out) / ab.length()

	## 벽선에서 본 위치. [뒤로 물러난 거리, 양 끝을 벗어난 거리, 가까운 끝까지의 거리, 발치, 꼭대기, 벽선 위 x, z]
	func locate(p: Vector2) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		var best: float = INF
		for i: int in line.size() - 1:
			var ab := line[i + 1] - line[i]
			var ap := p - line[i]
			var long: float = ab.length()
			var along: float = ap.dot(ab) / long
			var t: float = clampf(along / long, 0.0, 1.0)
			var q := line[i] + ab * t
			var far: float = p.distance_to(q)
			if far >= best:
				continue
			best = far
			var behind: float = ap.cross(ab) / long
			var over: float = 0.0
			if i == 0 and along < 0.0:
				over = -along
			elif i == line.size() - 2 and along > long:
				over = along - long
			else:
				behind = far if behind > 0.0 else -far
			var u: float = run[i] + long * t
			out = PackedFloat32Array([behind, over, minf(u, run[-1] - u),
				lerpf(foot[i], foot[i + 1], t), lerpf(top[i], top[i + 1], t), q.x, q.y])
		return out

	## p가 띠 안인데 y가 경계 반대편 층에 더 가까운가. 위층 길이 아래층 바닥을 덮지 않게 한다.
	func denies(p: Vector2, y_at: float) -> bool:
		var spot := locate(p)
		if spot[1] > 0.0 or spot[0] < -apron or spot[0] > TOP_END:
			return false
		return (y_at > (spot[3] + spot[4]) * 0.5) == (spot[0] <= BACK)

	## locate()가 준 자리에서 두 띠 안은 0, HUSH를 지나면 1. 발치와 꼭대기의 이음매, 벽 끝을 묻은 산은 적은 그대로 둔다. T-09
	func hush(spot: PackedFloat32Array) -> float:
		var aside: float = maxf(0.0, maxf(-apron - spot[0], spot[0] - TOP_END))
		return clampf((Vector2(spot[1], aside).length() - 4.0) / HUSH, 0.0, 1.0)


## 능선 하나를 놓는 동안 읽는 마루. 배열은 표본점마다 한 칸이다.
class Crest:
	var lane: float  # 능선 id에서 나온 수. 이 능선의 모든 무늬가 따른다
	var lean: float  # 1 m 내려가는 동안 물골이 마루를 따라 비끼는 거리. 부호는 비끼는 쪽의 반대다
	var spots := PackedVector2Array()
	var runs := PackedFloat32Array()  # 마루를 따라 온 거리
	var ys := PackedFloat32Array()

	func index(run: float) -> int:
		return clampi(runs.bsearch(run), 0, runs.size() - 1)

	## 마루의 run에서 side 쪽(왼쪽 1, 오른쪽 -1) 사면으로 far만큼 떨어진 점. 능선 끝을 지난 run은 FAN에 걸쳐 코를 돌아간다.
	func beside(run: float, side: float, far: float) -> Vector2:
		var n: int = clampi(runs.bsearch(run) - 1, 0, runs.size() - 2)
		var t: float = clampf((run - runs[n]) / maxf(runs[n + 1] - runs[n], 0.01), 0.0, 1.0)
		var here := spots[n + 1] - spots[maxi(n - 1, 0)]
		var next := spots[mini(n + 2, spots.size() - 1)] - spots[n]
		var along := here.lerp(next, t).normalized()
		var past: float = clampf((maxf(run - runs[-1], 0.0) + minf(run, 0.0)) / FAN, -1.0, 1.0)
		var way := Vector2(along.y, -along.x) * side * sqrt(1.0 - past * past) + along * past
		return spots[n].lerp(spots[n + 1], t) + way * far

	## from과 to 사이에서 앞뒤 24 m를 이은 선보다 가장 솟은(turn이 1) 자리나 가장 꺼진(turn이 -1) 자리. 고른 마루에서는 aim이다.
	func pick(from: float, to: float, aim: float, turn: float) -> float:
		var out: float = aim
		var best: float = 0.0
		for n: int in range(maxi(index(from), 3), mini(index(to) + 1, runs.size() - 3)):
			if runs[n] < from or runs[n] > to:
				continue
			var score: float = (ys[n] - (ys[n - 3] + ys[n + 3]) * 0.5) * turn - absf(runs[n] - aim) * 0.04
			if score > best:
				best = score
				out = runs[n]
		return out


## 물골 하나가 한쪽 사면을 내려가는 물길.
class Axis:
	var ridge: int
	var crest: Crest
	var seat: float  # 물길이 떠나는 마루의 자리
	var side: float  # 왼쪽 사면이면 1, 오른쪽이면 -1
	var deep: float  # 어귀가 막지 않으면 파는 깊이
	var spur: int  # 앞 등의 번호. 적은 산 그대로 두는 등이면 0. T-15


## 둑을 놓을 간격으로 편 물길. 배열은 표본마다 한 칸이다. T-17
class River:
	var at := PackedVector2Array()
	var left := PackedVector2Array()  # 왼쪽으로 1 m
	var wide := PackedVector2Array()  # [오른쪽 폭, 왼쪽 폭]
	var fall := PackedVector2Array()  # [오른쪽, 왼쪽] 사면의 tan
	var hold := PackedFloat32Array()  # 바닥의 낮은 줄. _dam()을 지나면 하류의 목이 붙드는 높이다
	var box: Rect2
	var into: River  # 끝에서 물을 받는 물길. 없으면 폭포나 맵 끝이다
	var meets: int
	var filled := false
	var last: int  # 여기까지 둑을 세운다. 떨어지는 물길은 끝에서 LIP만큼 앞이다
	var others := PackedVector3Array()  # 곁을 지나는 다른 물길의 [x, z, 폭]

	func nearest(p: Vector2) -> int:
		var found := 0
		for n: int in at.size():
			if p.distance_squared_to(at[n]) < p.distance_squared_to(at[found]):
				found = n
		return found

	## p가 다른 물길의 폭 안인가. 합류하는 어귀를 둑으로 막지 않게 한다.
	func crossed(p: Vector2) -> bool:
		for spot: Vector3 in others:
			if p.distance_squared_to(Vector2(spot.x, spot.y)) < spot.z * spot.z:
				return true
		return false

	## 물이 떨어지는 입술인가. last를 지난 땅은 그대로 둔다.
	func falls(p: Vector2) -> bool:
		return last < at.size() - 1 and p.distance_to(at[-1]) < 9.0 and (p - at[last]).dot(at[-1] - at[last]) > 0.0


## 구획 하나의 지면을 정할 수 있는 것들. 큰 구획의 목록을 작은 구획이 이어받아 다시 추린다.
class Near:
	var at := Rect2i()  # 맡은 칸들
	var flanks: Dictionary[int, PackedInt32Array] = {}  # 능선마다 구획에 닿는 조각. 가장 높을 수 있는 능선은 자리를 평균할 조각까지 든다
	var peaks := PackedInt32Array()  # 그 가운데 높이를 정할 수 있는 조각. 능선이 끝날 때마다 -1 - 능선 번호로 끊는다
	var steps := PackedInt32Array()  # 길 선분
	var pads: Array[Pad] = []
	var bands: Array[Band] = []  # 지면을 정하거나 침식을 재우는 벽
	var cuts: Array[Band] = []  # 구획과 floor 사이를 가릴 수 있는 벽
	var least: float = 0.0  # 구획 안 어디서나 맨산은 least보다 높고, 능선은 most보다 낮다
	var most: float = 0.0
	var low: float = -INF
	var high: float = INF

	## 고도가 [from, to]이고 d가 rise보다 큰 floor가 지면을 바꿀 수 있는가.
	## y + d가 high를 넘고 y - d가 low에 못 미치면 어느 한계도 정하지 못한다. rise가 작으면 침식을 붙들 수 있어 남긴다.
	func matters(from: float, to: float, rise: float) -> bool:
		return rise < BASE_REACH + FREE or from + rise < high or to - rise > low


## 한 점에 걸린 요구. 점마다 비워 다시 쓴다.
class Pull:
	var near: Near
	var inner: bool = false  # floor 안쪽만 알면 될 때 켠다
	var calms := PackedVector2Array()  # 둘레의 침식을 재우는 자리. T-14
	var still: float = 1.0  # 이 점에 침식을 거는 몫. 벽과 calms 가까이에서 0이다
	var flute: float = 0.0  # 산의 물골이면 1, 지능선의 등이면 0. 여기부터 넷은 _erode()가 적고, 돌지 않은 점에서는 쓰지 않는다
	var front: float = 0.0  # 이 자리의 지능선이 길 옆에서 앞면으로 서는 높이. T-16
	var sense: float = 0.0  # 위의 둘을 믿을 수 있는 몫. 굽은 능선 안쪽에서 작다
	var flow := Vector2.ZERO  # 산비탈이 내려가는 방향. 길이는 마루까지 더 오르는 높이
	var cap: float = INF  # 지금까지 모은 요구로 지면이 넘을 수 없는 높이
	var brow: float = INF  # 물러날 수 있는 비탈 가운데 가장 낮은 것의 높이
	var sum: float = 0.0
	var weight: float = 0.0
	var deep: float = 0.0  # 가장 깊이 들어간 거리. TOE를 넘으면 선언한 폭 안이다
	var aways := PackedVector2Array()  # 요구를 건 floor에서 이 점으로 오는 방향
	var ys := PackedFloat32Array()
	var ds := PackedFloat32Array()  # 계약서의 e * tan(사면). 지면은 y - d보다 낮아지지 않는다
	var ups := PackedFloat32Array()  # 지면은 y + up보다 높아지지 않는다. 걷는 어깨가 끝난 뒤에만 d보다 크다. T-06
	var faces := PackedVector4Array()  # 막힌 비탈의 [밑에서 벌어진 거리, 사면의 tan, 물러날 수 있는 거리, 길의 어느 쪽인지]
	var opens := PackedFloat32Array()  # 막힌 비탈에 좁은 홈을 낼 수 있는 몫. T-13

	func clear() -> void:
		cap = near.most + VALLEY + RIM
		brow = INF
		sum = 0.0
		weight = 0.0
		deep = 0.0
		aways.clear()
		ys.clear()
		ds.clear()
		ups.clear()
		faces.clear()
		opens.clear()

	## 겹친 floor는 안으로 들어간 깊이에 비례해 섞는다. share가 0이면 경계에 가린 것이다.
	func inside(y: float, depth: float, share: float) -> void:
		if share <= 0.0:
			return
		sum += y * depth * share
		weight += depth * share
		deep = maxf(deep, depth)

	func outside(away: Vector2, y: float, d: float, up: float, face: Vector4, open: float) -> void:
		aways.append(away.normalized())
		ys.append(y)
		ds.append(maxf(d, 0.001))
		ups.append(maxf(up, 0.001))
		faces.append(face)
		opens.append(open)
		cap = minf(cap, y + up)
		if face.z > 0.0:
			brow = minf(brow, y + up)

	## 맨산이 bare인 자리에서 물이 더 팔 수 있는 깊이. 길 옆 BANK까지의 둑은 거의 그대로 남아 걸어 넘는 길이
	## 되거나 시선을 열지 않고, 물골은 길보다 깊어지지 않아 갇히는 구덩이가 생기지 않는다. T-04
	## 그보다 높은 산은 길 가장자리에서 STAND로 오른 선에 닿을 만큼 판다. 그래야 골바닥이 길 옆 벽의 홈으로 이어진다. T-10
	## 길보다 낮은 땅은 내려갈수록 깊어져 바닥이 눕지 않으므로 절반까지 판다.
	## BASE_REACH 밖이나 벽 위의 모서리를 지나서는 천천히 놓는다. 한 번에 놓으면 길 옆의 둑이 턱으로 남고 그 뒤가 꺼진다.
	## way를 주면 그쪽에 있는 길만 본다.
	func spare(bare: float, way: Vector2) -> float:
		var out: float = DEEP
		for n: int in ys.size():
			if aways[n].dot(way) > 0.0:
				continue
			var bank: float = bare - ys[n]
			var bite: float = maxf(1.0 - STAND / faces[n].y, 0.0) if bank > 0.0 else 0.5
			var past: float = maxf(ds[n] - maxf(bank, BASE_REACH), 0.0) / FREE
			out = minf(out, minf(absf(bank), BANK) * 0.15 + maxf(absf(bank) - BANK, 0.0) * bite + DEEP * past * past)
		return out

	## losses는 비탈마다 [물러나며 낮아지려는 몫, 그 뒤에 선 마루의 높이]다.
	func settle(bare: float, cut: float, losses: PackedVector2Array) -> float:
		var from: float = -INF
		var to: float = INF
		for n: int in ys.size():
			from = maxf(from, ys[n] - ds[n])
			to = minf(to, ys[n] + ups[n])
		if from > to:
			return _bridge(bare)
		var worn: float = INF
		for n: int in ys.size():
			var top: float = ys[n] + ups[n]
			if losses[n].x > 0.0:
				top -= minf(losses[n].x, _leave(n, top, losses[n].y)) * still
			worn = _round(worn, top, minf((minf(worn, top) - from) * 0.35, CORNER))
		return maxf(_round(worn, bare - cut, minf((minf(worn, bare - cut) - from) * 0.25, RIM)), from)

	## 높이 top인 n번째 비탈이 물러나며 낮아질 수 있는 몫. 뒤에 선 마루나 다른 floor가 깎은 비탈에 가까울수록 작고 거기서 0이므로
	## 마루, 얇은 바위, 갈라지는 두 길 사이의 코, 낮은 둑이 낮아지지 않는다. 45도 안쪽으로 나란한 floor는 같은 비탈이라 막지 않는다. T-05
	func _leave(n: int, top: float, behind: float) -> float:
		var out: float = (behind - top) * CROWN
		for m: int in ys.size():
			if m != n:
				var beside: float = clampf((aways[n].dot(aways[m]) - 0.7) * 3.3, 0.0, 1.0)
				out = minf(out, (ys[m] + ups[m] - top) * SCARP + beside * LOSS)
		return maxf(out, 0.0)

	## 두 면 가운데 낮은 쪽. 높이차가 soft보다 작은 모서리를 둥글리고, 범위가 0인 floor 가장자리에서는 그대로 둔다. T-07
	func _round(a: float, b: float, soft: float) -> float:
		soft = maxf(soft * still, 0.001)
		var over: float = maxf(soft - absf(a - b), 0.0)
		return minf(a, b) - over * over / (4.0 * soft)

	## 가장 심하게 어긋난 두 층을 이은 높이. 위층 a가 내려올 수 있는 몫과 아래층 b가 오를 수 있는 몫의 비율로 나눈다.
	func _bridge(mountain: float) -> float:
		var worst: float = 0.0
		var y: float = mountain
		for a: int in ys.size():
			for b: int in ys.size():
				var span: float = ds[a] + ups[b]
				if ys[a] - ys[b] > worst * span:
					worst = (ys[a] - ys[b]) / span
					y = (ys[a] * ups[b] + ys[b] * ds[a]) / span
		return y


## given은 같은 데이터로 셈한 지면의 solved()다. 주면 가장 오래 걸리는 높이의 셈을 건너뛴다. 맞는 것인지는 baked.gd가 가린다.
func setup(data: Dictionary, given: Array = []) -> void:
	var bounds: Rect2 = data["bounds"]
	origin = bounds.position
	size = Vector2i((bounds.size / CELL).ceil()) + Vector2i.ONE
	_base = float(data["base_y"])
	_gain = clampf(float(data["rough"]), 0.0, 1.5)
	_waves = FastNoiseLite.new()
	_waves.seed = hash(data["map"]) % 10007
	_waves.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_waves.fractal_type = FastNoiseLite.FRACTAL_NONE
	_waves.frequency = 1.0
	for floor_row: Dictionary in data["floors"]:
		if floor_row["kind"] == "pad":
			_add_pad(floor_row)
		else:
			_add_strip(floor_row)
	for wall: Dictionary in data["walls"]:
		_add_band(wall)
	var ridges: Array = data["ridges"]
	for n: int in ridges.size():  # 길과 벽에서 떨어진 만큼 흩뜨리므로 마지막에 놓는다
		_add_ridge(ridges[n], n)
	if not given.is_empty():
		heights = given[0]
		_g_beds = given[1]
		_g_rims = given[2]
		_axes.clear()
		return
	_compute(data)
	if data.has("bank"):
		_add_banks(data)
	_trim()


## 데이터에서 곧바로 펼 수 없는 것 모두. 다 다듬은 높이와, 격자 밖의 height()가 읽는 물골의 바닥과 등이다.
## _compute()나 그 뒤의 단계가 남기는 것을 늘리면 여기와 setup()에 함께 더한다.
func solved() -> Array:
	return [heights, _g_beds, _g_rims]


## 제어점을 지나는 Catmull-Rom 곡선을 약 step 간격으로 편다. 한 행은 [x, y, z, 누적 길이, 나머지 열...].
## 간격이 고르지 않아도 고리가 생기지 않는 centripetal 매개화를 쓴다.
## 고도와 폭과 각도는 두 제어점 사이에서 길이에 비례하므로 그 사이의 경사가 일정하다.
static func trace(pts: Array, step: float) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	var total: float = 0.0
	for i: int in pts.size() - 1:
		var from: Array = pts[i]
		var to: Array = pts[i + 1]
		var a := Vector2(float(from[0]), float(from[2]))
		var b := Vector2(float(to[0]), float(to[2]))
		var pre := a * 2.0 - b
		var post := b * 2.0 - a
		if i > 0:
			pre = Vector2(float(pts[i - 1][0]), float(pts[i - 1][2]))
		if i + 2 < pts.size():
			post = Vector2(float(pts[i + 2][0]), float(pts[i + 2][2]))
		var knot_b: float = sqrt(a.distance_to(b))
		var knot_pre: float = -sqrt(pre.distance_to(a))
		var knot_post: float = knot_b + sqrt(b.distance_to(post))
		var count: int = maxi(1, ceili(a.distance_to(b) / step))
		var curve := PackedVector2Array([a])
		var run := PackedFloat32Array([0.0])
		for k: int in range(1, count + 1):
			var q := a.cubic_interpolate_in_time(b, pre, post, float(k) / count, knot_b, knot_pre, knot_post)
			run.append(run[k - 1] + curve[k - 1].distance_to(q))
			curve.append(q)
		for k: int in range(mini(i, 1), count + 1):
			var w: float = run[k] / maxf(run[count], 0.001)
			var row := PackedFloat32Array([
				curve[k].x, lerpf(float(from[1]), float(to[1]), w), curve[k].y, total + run[k]])
			for c: int in range(3, from.size()):
				row.append(lerpf(float(from[c]), float(to[c]), w))
			out.append(row)
		total += run[count]
	return out


## 제어점의 자리와 고도는 그대로 지키고, 그 사이의 마루에만 V자 틈과 굽이를 낸다. T-02
func _add_ridge(ridge: Dictionary, key: int) -> void:
	var pts: Array = ridge["pts"]
	var rows := trace(pts, RIDGE_STEP)
	var crest := Crest.new()
	crest.lane = float(hash(ridge["id"]) % 997)  # id만 따르므로 다른 능선을 넣거나 빼도 이 능선의 모양은 그대로다
	var slack := PackedFloat32Array([0.0])  # 제어점에서 0, 사이에서 1
	for i: int in pts.size() - 1:
		var a := Vector2(float(pts[i][0]), float(pts[i][2]))
		var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][2]))
		var count: int = maxi(1, ceili(a.distance_to(b) / RIDGE_STEP))  # trace()와 같은 나눗셈
		for k: int in range(1, count + 1):
			slack.append(sin(PI * k / count) * minf(1.0, count / 6.0))
	var lefts := PackedFloat32Array()
	var rights := PackedFloat32Array()
	var sways := PackedFloat32Array()  # 마루가 왼쪽으로 비낀 거리
	var gaps := PackedFloat32Array()  # 골머리가 마루를 파는 깊이의 한계
	var falls: float = 0.0
	for n: int in rows.size():
		var row := rows[n]
		var a := rows[maxi(n - 1, 0)]
		var b := rows[mini(n + 1, rows.size() - 1)]
		var left := Vector2(b[2] - a[2], a[0] - b[0]).normalized()
		lefts.append(tan(deg_to_rad(row[4])))
		rights.append(tan(deg_to_rad(row[5])))
		falls += (lefts[n] + rights[n]) * 0.5
		# 길 가까운 마루는 시선과 하늘선을 정하므로 1 m 남짓만 파고, 길에서 멀고 높은 마루일수록 크게 흩뜨린다
		var at := Vector2(row[0], row[2])
		var high: float = row[1] - _base
		var gap: float = INF
		for place: Place in _places:
			gap = minf(gap, place.away(at) - place.wide)
		var loose: float = clampf((high - 60.0) * 0.08, 0.0, 10.0) * clampf((gap - 20.0) / 40.0, 0.0, 1.0)
		loose *= slack[n] * _gain
		sways.append(0.6 * loose * _waves.get_noise_2d(row[3] / 60.0, crest.lane + 40.0))
		gaps.append(loose + clampf((high - 40.0) * 0.025, 0.0, 1.0) * slack[n] * _gain)
		crest.spots.append(at + left * sways[n])
		crest.runs.append(crest.runs[n - 1] + crest.spots[n - 1].distance_to(crest.spots[n]) if n > 0 else 0.0)
		crest.ys.append(row[1])
	# 물은 사면이 가장 급한 쪽으로 흐른다. 마루가 기운 만큼 낮은 끝으로 비끼므로, 마주 보는 지능선의 물골이 사이의 골짜기로 모인다
	crest.lean = (crest.ys[-1] - crest.ys[0]) / maxf(crest.runs[-1], 1.0) * rows.size() / maxf(falls, 0.1)
	crest.lean = clampf(absf(crest.lean), LEAN, 0.8) * (-1.0 if crest.lean < 0.0 else 1.0)

	var first: int = _g_span.size()
	_add_gullies(crest, key)
	_r_total.append(crest.runs[-1])
	_r_lean.append(crest.lean)
	_r_lane.append(crest.lane)
	_r_ends.append(Vector2(_g_span[first].x, _g_span[-1].z - 0.01))
	var seats := PackedInt32Array()  # 표본점이 든 물골
	var forms := PackedVector4Array()
	var seat: int = first
	for n: int in rows.size():
		while crest.runs[n] >= _g_span[seat].z:
			seat += 1
		seats.append(seat)
		# 비낀 쪽 사면이 데이터보다 솟지 않게 비낀 만큼 함께 낮춘다
		var sink: float = absf(sways[n]) * (lefts[n] if sways[n] > 0.0 else rights[n])
		# 틈은 물골이 시작하는 자리에 난다. 하늘선의 틈 밑으로 골이 이어져야 산줄기가 갈라진 것으로 읽힌다. T-02
		sink += gaps[n] * _notch(_g_span[seat], crest.runs[n]) * lerpf(0.4, 1.0, _chance(crest.lane, seat - first, 10))
		# 둥근 정수리와 칼날 마루가 번갈아 나온다. 둥근 마루만 이어지면 능선이 걷는 길이 되므로 반 가까이는 좁게 둔다. T-11
		var blunt: float = clampf((rows[n][1] - _base) * 0.02, 0.0, 2.0)
		blunt *= smoothstep(-0.1, 0.5, _waves.get_noise_2d(rows[n][3] / 75.0, crest.lane + 120.0))
		var steep: float = (lefts[n] + rights[n]) * 0.5
		# 격자점은 마루에서 1 m까지 비껴 놓인다. 가파른 마루는 그만큼 낮게 잡혀 톱니가 서므로 걷지 못하는 한도까지 더 둥글린다
		var tip: float = maxf(1.5 + blunt, steep * 1.1)
		forms.append(Vector4(
			rows[n][1] - sink, steep, (lefts[n] - rights[n]) * 0.5, maxf(tip * minf(_gain, 1.0), 0.01)))
	var ribs := _teeth(rows, lefts, rights, crest.lane)
	var pieces := PackedInt32Array()
	for n: int in rows.size():
		var m: int = mini(n + 1, rows.size() - 1)
		if m > n:
			pieces.append(_r_at.size())
		var ab := crest.spots[m] - crest.spots[n]
		var form := forms[n]
		var next := forms[m]
		var sharp: float = maxf(maxf(lefts[n], rights[n]), maxf(lefts[m], rights[m]))
		var gentle: float = minf(minf(lefts[n], rights[n]), minf(lefts[m], rights[m]))
		# 능선을 따라가면 마루가 오르내리고, 바뀌는 사면각이 사면의 길이만큼 곱해진다
		var reach: float = maxf(maxf(form.x, next.x) - _base, 0.0) / maxf(gentle, 0.05)
		var turn: float = maxf(absf(lefts[m] - lefts[n]), absf(rights[m] - rights[n]))
		var drift: float = (absf(next.x - form.x) + reach * turn) / maxf(ab.length(), 0.01)
		var soft: float = maxf(form.w, next.w)
		_r_at.append(crest.spots[n])
		_r_ab.append(ab)
		_r_way.append(ab / maxf(ab.length_squared(), 0.0001))
		_r_left.append(Vector2(ab.y, -ab.x).normalized())
		_r_form.append(form)
		_r_turn.append(next - form)
		var more := ribs[m] - ribs[n]
		_r_rib.append(Vector4(ribs[n].x, ribs[n].y, more.x, more.y))
		_r_steep.append(Vector2(sharp, drift).length())
		_r_knee.append(minf(form.x, next.x) - soft * ROUND * sharp)
		_r_swell.append((soft * 0.28 + 0.36) * sharp)  # 뒤쪽은 NICK이 더 돋우는 몫이다
		_r_run.append(crest.runs[n])
		_r_long.append(ab.length())
		_r_gully.append(seats[n])
	_all.flanks[key] = pieces


## 마루를 고르지 않은 칸으로 나누고 칸마다 물골을 하나씩 둔다. 칸 사이가 지능선의 등이다. T-01
## 등은 마루가 솟은 자리에, 골머리는 꺼진 자리에 온다. 높은 산일수록 칸이 넓고 골이 깊다.
## 칸은 능선만 따르므로 길을 옮겨도 그 자리다. 얼마나 깊이 팔지는 _carve()가 어귀를 보고 정한다.
func _add_gullies(crest: Crest, key: int) -> void:
	var last: float = crest.runs[-1] + FAN
	var rims := PackedFloat32Array([-FAN - OUTER, -FAN])  # 등의 자리
	while rims[-1] < last - 0.01:
		var from: float = rims[-1]
		var rest: float = last - from
		var luck: float = _chance(crest.lane, rims.size(), 0)
		var wide: float = clampf((crest.ys[crest.index(from + 20.0)] - _base) * 0.35, 28.0, 64.0) * (0.75 + 0.55 * luck)
		if rest < wide * 1.3:
			rims.append(last)
		elif rest < wide * 2.0:
			rims.append(from + rest * (0.42 + 0.16 * luck))
		else:
			rims.append(crest.pick(from + wide * 0.8, from + wide * 1.2, from + wide, 1.0))
	rims.append(last + OUTER)
	# 큰 등은 넓고 둥글며 길 옆에 높은 앞면으로 서고, 작은 등은 칼등이다. 고르면 지능선이 한 틀에서 찍어 낸 주름이 된다. T-15, T-16
	var bulks := PackedVector2Array()  # 등마다 [왼쪽, 오른쪽] 사면
	for n: int in rims.size():
		bulks.append(Vector2(_chance(crest.lane, n, 11), _chance(crest.lane, n, 12)))
	for n: int in rims.size() - 1:
		var wide: float = rims[n + 1] - rims[n]
		var head: float = rims[n] + wide * (0.4 + 0.2 * _chance(crest.lane, n, 3))
		head = crest.pick(rims[n] + wide * 0.3, rims[n] + wide * 0.7, head, -1.0)
		var high: float = crest.ys[crest.index(head)] - _base
		var tight: float = minf(head - rims[n], rims[n + 1] - head)
		var fork := Vector2.ZERO
		for side: int in 2:  # 왼쪽, 오른쪽
			fork[side] = lerpf(0.45, 1.0, _chance(crest.lane, n, 6 + side))
			if _chance(crest.lane, n, 8 + side) < 0.5:
				fork[side] = -fork[side]
			var axis := Axis.new()
			axis.ridge = key
			axis.crest = crest
			axis.side = 1.0 - 2.0 * side
			axis.seat = head - SIDE * axis.side
			axis.deep = minf(high * 0.2, tight * 0.9) * lerpf(0.6, 1.0, _chance(crest.lane, n, 4 + side))
			axis.deep = minf(axis.deep * _gain, DEEP)
			axis.spur = n if n > 1 and n < rims.size() - 2 else 0  # 능선 양 끝의 코를 도는 등은 적은 그대로 둔다
			_axes.append(axis)
		_g_span.append(Vector4(rims[n], head, rims[n + 1], clampf(wide * 1.2, 34.0, 100.0)))
		_g_fork.append(fork)
		_g_bulks.append(Vector4(bulks[n].x, bulks[n + 1].x, bulks[n].y, bulks[n + 1].y))


## 0~1에서 고른 값. 능선의 lane과 두 번호가 같으면 늘 같다.
static func _chance(lane: float, count: int, salt: int) -> float:
	return float(hash(Vector3i(int(lane), count, salt)) & 1023) / 1023.0


## 골머리가 마루의 at을 파는 정도. 골머리에서 1이고 양쪽 등에 닿기 전에 0이다. T-02
static func _notch(span: Vector4, at: float) -> float:
	var half: float = span.z - span.y if at > span.y else span.y - span.x
	var t: float = maxf(1.0 - absf(at - span.y) / (half * 0.7), 0.0)
	return t * (0.4 + 0.6 * t)


## 마루의 톱니마다 왼쪽과 오른쪽 사면에서 닳는 높이. 앞뒤 틈을 이은 선보다 솟은 만큼이다. T-12
## 능선의 고도는 마루를 따라 적히므로 촘촘한 톱니를 그대로 내리면 같은 간격의 갈비가 산자락까지 나란히 선다.
func _teeth(rows: Array[PackedFloat32Array], lefts: PackedFloat32Array, rights: PackedFloat32Array, lane: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(rows.size())
	out.fill(Vector2.ZERO)
	var before: int = -1  # 앞 틈
	for n: int in range(1, rows.size() - 1):
		if rows[n][1] > rows[n - 1][1] or rows[n][1] > rows[n + 1][1]:
			continue
		if before >= 0:
			var wide: float = rows[n][3] - rows[before][3]
			# 틈이 45 m 넘게 벌어지면 톱니가 아니라 봉우리다. 그 지능선은 산자락까지 내려간다
			var fine: float = clampf((75.0 - wide) / 30.0, 0.0, 1.0) * minf(_gain, 1.0)
			for k: int in range(before + 1, n):
				var line: float = lerpf(rows[before][1], rows[n][1], (rows[k][3] - rows[before][3]) / wide)
				var worn: float = clampf(rows[k][1] - line, 0.0, TOOTH) * fine
				# 더 남는 톱니와 덜 남는 톱니를 섞어 갈비의 간격을 흩뜨린다
				worn *= clampf(0.85 + 0.5 * _waves.get_noise_2d(rows[k][3] / 50.0, lane + 160.0), 0.5, 1.0)
				# 닳은 사면은 마루 밑에서 적은 각도보다 가파르다. 40도 안쪽으로 적은 걷는 둔덕은 그대로 둔다
				var steep := Vector2(clampf((lefts[k] - 0.84) * 20.0, 0.0, 1.0), clampf((rights[k] - 0.84) * 20.0, 0.0, 1.0))
				out[k] = steep * worn
		before = n
	return out


func _add_strip(floor_row: Dictionary) -> void:
	var rows := trace(floor_row["pts"], FLOOR_STEP)
	var kind: String = floor_row["kind"]
	var start: int = _f_at.size()
	var before := Vector2.ZERO
	var turns := PackedFloat32Array()  # 표본점에서 왼쪽으로 꺾이는 정도 1/m
	for n: int in rows.size():
		var row := rows[n]
		var at := Vector2(row[0], row[2])
		var ab := Vector2.ZERO
		if n + 1 < rows.size():
			ab = Vector2(rows[n + 1][0], rows[n + 1][2]) - at
			_all.steps.append(_f_at.size())
		var left: float = tan(deg_to_rad(row[6]))
		var right: float = tan(deg_to_rad(row[7]))
		_f_end.append(1 if n == 0 else (2 if n + 1 == rows.size() else 0))
		_f_at.append(at)
		_f_ab.append(ab)
		_f_way.append((before + ab.normalized()).normalized())
		turns.append(ab.normalized().cross(before) / maxf(ab.length(), 0.5))
		before = ab.normalized()
		_f_left.append(Vector2(ab.y, -ab.x).normalized())
		_f_inv.append(1.0 / maxf(ab.length_squared(), 0.0001))
		_f_y.append(row[1])
		_f_edge.append(Vector4(row[5], row[4], right, left))
		_f_wide.append(maxf(row[4], row[5]) + TOE)
		_f_slim.append(minf(row[4], row[5]) + TOE)
		_f_flat.append(minf(left, right))
		_f_steep.append(maxf(RISE, maxf(left, right)))
		_f_room.append(float(ROOM.get(kind, 3.0)) * _gain)
		_f_dish.append(float(DISH.get(kind, 0.0)))
	for n: int in rows.size():
		var bend := Vector2.ZERO
		for k: int in range(maxi(n - 1, 0), mini(n + 2, rows.size())):
			bend = bend.max(Vector2(turns[k], -turns[k]))
		_f_bend.append(bend)
	for first: int in range(start, _f_at.size() - 1, STRIP):
		var strip := Strip.new()
		strip.id = floor_row["id"]
		strip.first = first
		strip.last = mini(first + STRIP, _f_at.size() - 1)
		strip.box = Rect2(_f_at[first], Vector2.ZERO)
		for i: int in range(first, strip.last + 1):
			strip.box = strip.box.expand(_f_at[i])
			strip.wide = maxf(strip.wide, _f_wide[i])
		_places.append(strip)


func _add_pad(row: Dictionary) -> void:
	var pad := Pad.new()
	pad.id = row["id"]
	pad.y = float(row["y"])
	pad.tilt = row["tilt"]
	pad.room = float(ROOM["pad"]) * _gain
	pad.wide = TOE
	for corner: Array in row["poly"]:
		pad.poly.append(Vector2(float(corner[0]), float(corner[1])))
		pad.slope.append(tan(deg_to_rad(float(corner[2]))))
		pad.flat = minf(pad.flat, pad.slope[-1])
		pad.steep = maxf(pad.steep, pad.slope[-1])
		pad.mid += pad.poly[-1]
	pad.mid /= pad.poly.size()
	pad.box = Rect2(pad.poly[0], Vector2.ZERO)
	for i: int in pad.poly.size():
		var at := pad.poly[i]
		var ab := pad.poly[(i + 1) % pad.poly.size()] - at
		pad.ab.append(ab)
		pad.way.append(ab / maxf(ab.length_squared(), 0.0001))
		pad.box = pad.box.expand(at)
		pad.low = minf(pad.low, pad.level(at))
		pad.high = maxf(pad.high, pad.level(at))
	var turned: float = 0.0  # 꼭짓점을 적은 방향. 부호만 쓴다
	for i: int in pad.poly.size():
		turned += pad.poly[i - 1].cross(pad.poly[i])
	for i: int in pad.poly.size():
		pad.open.append(1.0 if pad.ab[i - 1].cross(pad.ab[i]) * turned >= 0.0 else 0.0)
	_places.append(pad)
	_all.pads.append(pad)


func _add_band(row: Dictionary) -> void:
	var band := Band.new()
	band.id = row["id"]
	band.apron = float(row["apron"])
	band.wide = maxf(band.apron, TOP_END) + TOE
	var length: float = 0.0
	for point: Array in row["line"]:
		var at := Vector2(float(point[0]), float(point[1]))
		if not band.line.is_empty():
			length += band.line[-1].distance_to(at)
		band.line.append(at)
		band.run.append(length)
		band.foot.append(float(point[2]))
		band.top.append(float(point[3]))
		band.low = minf(band.low, minf(band.foot[-1], band.top[-1]))
		band.high = maxf(band.high, maxf(band.foot[-1], band.top[-1]))
	band.box = Rect2(band.line[0], Vector2.ZERO)
	for i: int in band.line.size():
		band.cut.append(band.line[i] + _behind(band.line, i) * BACK)
		band.box = band.box.expand(band.line[i]).expand(band.cut[i])
	_places.append(band)
	_all.bands.append(band)
	_all.cuts.append(band)


## 벽선의 i번째 점에서 바위 쪽으로 1 m 물러날 때의 이동량. 꺾인 점에서는 두 선분 모두에서 1 m 떨어진다.
static func _behind(line: PackedVector2Array, i: int) -> Vector2:
	var before := line[i] - line[i - 1] if i > 0 else line[1] - line[0]
	var after := line[i + 1] - line[i] if i + 1 < line.size() else before
	var n0 := Vector2(before.y, -before.x).normalized()
	var n1 := Vector2(after.y, -after.x).normalized()
	var mid := (n0 + n1).normalized()
	return mid / maxf(mid.dot(n0), 0.5)


## 목록을 추리고, 그 목록으로 골바닥을 정하고, 골바닥 사이의 등을 정하고, 다시 그 목록으로 높이를 낸다.
func _compute(data: Dictionary) -> void:
	var plots: Array[Rect2i] = []
	for top: int in range(0, size.y, PLOT):
		for left: int in range(0, size.x, PLOT):
			var corner := Vector2i(left, top)
			plots.append(Rect2i(corner, (size - corner).min(Vector2i(PLOT, PLOT))))
	var sift := func(n: int) -> Array[Near]:
		var out: Array[Near] = []
		_split(_sift(_all, origin, plots[n], CELL), origin, SPOT, out, CELL)
		return out
	var spots := Vector2i((Vector2(size) / SPOT).ceil())
	_nears.resize(spots.x * spots.y)
	for part: Array in _each(plots.size(), sift):
		for near: Near in part:
			var spot := near.at.position / SPOT
			_nears[spot.y * spots.x + spot.x] = near

	var carve := func(n: int) -> PackedVector4Array: return _carve(_axes[n])
	_add_spurs(_each(_axes.size(), carve))
	_axes.clear()

	var solve := func(n: int) -> PackedFloat32Array: return _solve(_nears[n], origin)
	var parts := _each(_nears.size(), solve)
	heights = PackedFloat32Array()
	for iz: int in size.y:
		var row: int = iz % SPOT
		for n: int in spots.x:
			var wide: int = mini(SPOT, size.x - n * SPOT)
			var part: PackedFloat32Array = parts[floori(float(iz) / SPOT) * spots.x + n]
			heights.append_array(part.slice(row * wide, (row + 1) * wide))
	_keep_hidden(data)
	_nears.clear()


## work(0)부터 work(count - 1)까지의 결과를 순서대로 모은다. 작업자 스레드가 나눠 돌므로 work는 공용 배열을 읽기만 한다.
func _each(count: int, work: Callable) -> Array:
	var out: Array = []
	out.resize(count)
	if count == 0:
		return out
	var job := func(n: int) -> void:
		var part: Variant = work.call(n)
		_lock.lock()
		out[n] = part
		_lock.unlock()
	WorkerThreadPool.wait_for_group_task_completion(
			WorkerThreadPool.add_group_task(job, count, -1, true, "ground"))
	return out


## from에서 CELL 간격으로 놓인 점 가운데 at에 든 것들의 지면을 정하는 목록. 점에서 slack까지 벗어난 자리에서도 맞는다.
func _sift(wide: Near, from: Vector2, at: Rect2i, slack: float = 0.01) -> Near:
	var near := Near.new()
	near.at = at
	var span := Vector2(at.size - Vector2i.ONE) * CELL
	var mid := from + Vector2(at.position) * CELL + span * 0.5
	var reach: float = span.length() * 0.5 + slack
	_sift_peaks(wide, near, mid, reach)
	_sift_floors(wide, near, mid, reach)
	return near


## near를 절반씩 쪼개며 다시 추려, 한 변이 least칸을 넘지 않는 조각들을 out에 모은다.
## 점마다 도는 목록이 짧을수록 빨라지고 결과는 같다.
func _split(near: Near, from: Vector2, least: int, out: Array[Near], slack: float = 0.01) -> void:
	var count := near.at.size
	var most: int = maxi(count.x, count.y)
	if most <= least:
		out.append(near)
		return
	var side: int = least
	while side * 2 < most:
		side *= 2
	for top: int in range(0, count.y, side):
		for left: int in range(0, count.x, side):
			var shift := Vector2i(left, top)
			var part := Rect2i(near.at.position + shift, (count - shift).min(Vector2i(side, side)))
			_split(_sift(near, from, part, slack), from, least, out, slack)


## p에서 가장 가까운 격자점이 든 구획의 목록. 맵 밖이면 null이다. _compute()가 도는 동안에만 있다.
func _near(p: Vector2) -> Near:
	var spot := Vector2i(((p - origin) / CELL).round())
	if not Rect2i(Vector2i.ZERO, size).has_point(spot):
		return null
	spot /= SPOT
	return _nears[spot.y * ceili(float(size.x) / SPOT) + spot.x]


## wide가 맡은 칸들의 높이. 줄마다 이어 적는다.
func _solve(wide: Near, from: Vector2, calms: PackedVector2Array = PackedVector2Array()) -> PackedFloat32Array:
	var pull := Pull.new()
	pull.calms = calms
	var parts: Array[Near] = []
	_split(wide, from, BLOCK, parts)
	var out := PackedFloat32Array()
	out.resize(wide.at.get_area())
	for near: Near in parts:
		pull.near = near
		for iz: int in range(near.at.position.y, near.at.end.y):
			var row: int = (iz - wide.at.position.y) * wide.at.size.x - wide.at.position.x
			for ix: int in range(near.at.position.x, near.at.end.x):
				out[row + ix] = _level(from + Vector2(ix, iz) * CELL, pull)
	return out


## p에 걸린 요구를 모은다.
func _gather(p: Vector2, pull: Pull) -> void:
	pull.clear()
	pull.still = minf(_gain, 1.0)
	for calm: Vector2 in pull.calms:
		pull.still = minf(pull.still, clampf((p.distance_to(calm) - 12.0) / (CALM - 12.0), 0.0, 1.0))
	for band: Band in pull.near.bands:
		var spot := band.locate(p)
		pull.still = minf(pull.still, band.hush(spot))
		_pull_band(p, band, spot, pull)
	for pad: Pad in pull.near.pads:
		_pull_pad(p, pad, pull)
	_pull_steps(p, pull.near.steps, pull)


func _level(p: Vector2, pull: Pull) -> float:
	_gather(p, pull)
	if pull.weight > 0.0:
		return pull.sum / pull.weight

	var rock := _mountain(p, pull.near.peaks)
	var bare: float = rock.x
	var lead: float = rock.y - rock.z  # 가장 높은 능선이 둘째 능선보다 높은 만큼. 골바닥에서 0이다
	var lid: float = minf(pull.cap, bare)
	# 더 낮은 비탈이나 산에 이미 덮인 면은 얼마나 깎이든 지면을 바꾸지 못한다
	var faced: bool = pull.brow - LOSS - CORNER < lid
	var shown: bool = lead > VALLEY and bare - DEEP - RIM < pull.cap
	var cut: float = 0.0
	var way := Vector2.ZERO  # 산비탈이 내려가는 쪽
	var rest: float = 0.0  # 산비탈이 여기서 마루까지 더 오르는 높이
	var sure: float = 0.0  # 길 옆 비탈이 뒤에 선 산의 골과 등을 따를 수 있는 몫
	if pull.still > 0.0 and lead > 0.0 and (faced or shown):
		cut = _erode(p, rock, shown, pull)
		sure = minf(lead / VALLEY, 1.0)
		way = pull.flow.normalized()
		rest = pull.flow.length() * sure
		sure *= pull.sense
		if shown:
			cut = minf(cut, pull.spare(bare, Vector2.ZERO)) * pull.still
	var plain: float = PLAIN * clampf(1.0 - (bare - _base) / VALLEY, 0.0, 1.0)
	var losses := PackedVector2Array()
	for n: int in pull.ys.size():
		var loss := Vector2(0.0, bare)
		var face := pull.faces[n]
		var top: float = pull.ys[n] + pull.ups[n]
		if faced and face.z > 0.0 and pull.still > 0.0 and top - LOSS - CORNER < lid:
			var climb: float = -way.dot(pull.aways[n])  # 비탈 뒤로 산이 곧게 더 오르면 1, 산등을 가로질러 팠으면 0, 산등 너머로 낮아지면 -1
			# 산비탈과 길 옆 비탈이 같은 쪽으로 내려갈 때만 산의 물골과 지능선이 이어진다
			var along: float = maxf(climb, 0.0)
			loss.x = _recess(p, pull, n, sure * along * along)
			# 비탈 뒤로 땅이 이어지면 홈이 윗선을 넘어 산자락까지 판다. 마루에 다가갈수록 얕아져 마루의 높이는 그대로다. T-13
			loss.y += maxf(rest * smoothstep(-0.4, 0.2, climb), plain)
		losses.append(loss)
	return pull.settle(bare, cut, losses)


## 지면이 넘지 못하는 높이와 닿지 않는 높이를 먼저 어림하고, 그 밖에만 머무는 floor와 벽을 버린다.
## 지면은 floor마다의 y + up보다 낮다. 다만 구획의 모든 점이 그 floor를 마주 보고 사이에 벽이 없을 때만 믿는다.
func _sift_floors(wide: Near, near: Near, mid: Vector2, reach: float) -> void:
	var here := Rect2(mid, Vector2.ZERO).grow(reach)
	var roof: float = near.most + VALLEY
	var sill: float = near.least - DEEP
	var pad_rises := PackedFloat32Array()
	for pad: Pad in wide.pads:
		var far: float = pad.edge(mid)
		var rise: float = maxf(far - reach - TOE, 0.0) * pad.flat
		pad_rises.append(rise)
		sill = minf(sill, pad.low + maxf(rise - LOSS, 0.0))
		var top: float = pad.high + maxf(far + reach - TOE, 0.0) * pad.steep
		if top < roof and _clear(here.merge(pad.box), wide.cuts):
			roof = top
	var band_rises := PackedFloat32Array()
	for band: Band in wide.bands:
		var rise: float = maxf(band.away(mid) - reach - band.wide, 0.0) * BAND_TAN
		band_rises.append(rise)
		sill = minf(sill, band.low + maxf(rise - LOSS, 0.0))

	var facing := PackedInt32Array()
	var rises := PackedFloat32Array()
	# 구획의 모든 점이 앞 법선을 지난 선분에서 시작해 모든 점이 뒤 법선에 못 미친 선분에서 끝나는 사슬.
	# 어느 점이든 이 안의 한 선분을 마주 본다
	var chained: bool = false
	var before: int = -2
	var crest: float = 0.0
	var gone: float = 0.0
	var slim: float = 0.0
	var steep: float = 0.0
	var hull := Rect2()
	for i: int in wide.steps:
		var a := mid - _f_at[i]
		var b := mid - _f_at[i + 1]
		var past: float = a.dot(_f_way[i])
		var ahead: float = b.dot(_f_way[i + 1])
		var first: bool = _f_end[i] == 1  # 길 끝은 돌아가는 둘레까지 맡는다
		var last: bool = _f_end[i + 1] == 2
		if past < -reach and not first and (ahead < -reach or not last):
			continue
		if ahead > reach and not last and (past > reach or not first):
			continue
		var ab := _f_ab[i]
		var far: float = a.distance_to(ab * clampf(a.dot(ab) * _f_inv[i], 0.0, 1.0))
		var rise: float = maxf(far - reach - maxf(_f_wide[i], _f_wide[i + 1]), 0.0) * minf(_f_flat[i], _f_flat[i + 1])
		facing.append(i)
		rises.append(rise)
		sill = minf(sill, minf(_f_y[i], _f_y[i + 1]) - 0.5 + maxf(rise - LOSS, 0.0))
		if first or past > reach:
			chained = true
			crest = -INF
			gone = 0.0
			slim = INF
			steep = 0.0
			hull = Rect2(_f_at[i], Vector2.ZERO)
		elif i != before + 1:
			chained = false
		before = i
		if not chained:
			continue
		crest = maxf(crest, maxf(_f_y[i], _f_y[i + 1]))
		gone = maxf(gone, maxf(a.length(), b.length()))
		slim = minf(slim, minf(_f_slim[i], _f_slim[i + 1]))
		steep = maxf(steep, maxf(_f_steep[i], _f_steep[i + 1]))
		hull = hull.expand(_f_at[i + 1])
		if last or ahead < -reach:
			chained = false
			var top: float = crest + maxf(gone + reach - slim, 0.0) * steep
			if top < roof and _clear(here.merge(hull), wide.cuts):
				roof = top

	near.low = sill - 35.0  # 둥글린 모서리는 아래 한계에서 26 m 위까지 그 한계를 보고, 저마다 CORNER / 4까지 낮아진다
	near.high = roof + CORNER + LOSS + LOSS / SCARP  # 이보다 높은 비탈은 다른 비탈이 물러나는 몫도 줄이지 못한다
	hull = here
	for n: int in facing.size():
		var i: int = facing[n]
		if near.matters(minf(_f_y[i], _f_y[i + 1]) - 0.5, maxf(_f_y[i], _f_y[i + 1]), rises[n]):
			near.steps.append(i)
			hull = hull.expand(_f_at[i]).expand(_f_at[i + 1])
	for n: int in wide.pads.size():
		var pad := wide.pads[n]
		if near.matters(pad.low, pad.high, pad_rises[n]):
			near.pads.append(pad)
			hull = hull.merge(pad.box)
	for n: int in wide.bands.size():
		var band := wide.bands[n]
		if near.matters(band.low, band.high, band_rises[n]) or band.away(mid) - reach < band.wide + HUSH + 4.0:
			near.bands.append(band)
			hull = hull.merge(band.box)
	hull = hull.grow(SHADOW)
	for band: Band in wide.cuts:
		if band.box.intersects(hull) or band.away(mid) - reach < band.wide:
			near.cuts.append(band)


static func _clear(area: Rect2, cuts: Array[Band]) -> bool:
	for band: Band in cuts:
		if band.box.grow(SHADOW).intersects(area):
			return false
	return true


## 반경 reach 안의 어느 점에서도 산의 높이와 침식을 바꾸지 못하는 능선 조각을 버리고, 산의 높이 범위를 적는다.
## 맨산을 둥글릴 만큼 높은 능선과, 둘째로 높아 침식의 한계를 정할 수 있는 능선만 남는다.
func _sift_peaks(wide: Near, near: Near, mid: Vector2, reach: float) -> void:
	var rows: Array[PackedFloat32Array] = []  # 능선마다 조각들이 구획 안에서 닿는 높이
	var lows := PackedFloat32Array()  # 능선마다 구획 안 어디서나 넘는 높이
	var highs := PackedFloat32Array()  # 능선마다 구획 안 어디서도 넘지 못하는 높이
	var least: float = _base
	var next: float = _base  # 둘째로 높은 능선도 구획 안 어디서나 이보다 높다
	var most: float = _base
	for ridge: int in wide.flanks:
		var tops := PackedFloat32Array()
		var low: float = -INF
		var high: float = -INF
		for i: int in wide.flanks[ridge]:
			var ap := mid - _r_at[i]
			var t: float = clampf(ap.dot(_r_way[i]), 0.0, 1.0)
			var v := ap - _r_ab[i] * t
			var form := _r_form[i] + _r_turn[i] * t
			var top: float = form.x - v.length() * form.y - v.dot(_r_left[i]) * form.z
			var play: float = reach * _r_steep[i]
			low = maxf(low, top - play - (TOOTH if _r_rib[i] != Vector4.ZERO else 0.0))
			top += play
			if top > _r_knee[i]:
				top += _r_swell[i]
			high = maxf(high, top)
			tops.append(top)
		rows.append(tops)
		lows.append(low)
		highs.append(high)
		most = maxf(most, high)
		if low > least:
			next = least
			least = low
		else:
			next = maxf(next, low)
	near.least = least
	near.most = most
	var n: int = -1
	for ridge: int in wide.flanks:
		n += 1
		if highs[n] < maxf(least - SINK, _base - VALLEY) or highs[n] < minf(next, least - VALLEY * 2.0):
			continue
		var all: PackedInt32Array = wide.flanks[ridge]
		var tops := rows[n]
		var kept := PackedInt32Array()
		var slack: float = BLEND if highs[n] >= least else SEAM  # 구획의 어딘가에서 가장 높을 수 있으면 자리를 평균할 조각까지 둔다
		for k: int in all.size():
			if tops[k] < lows[n] - slack:
				continue
			kept.append(all[k])
			if tops[k] >= lows[n] - SEAM:
				near.peaks.append(all[k])
		near.flanks[ridge] = kept
		near.peaks.append(-1 - ridge)


# 산 -----------------------------------------------------------------------

## [맨산, 가장 높은 능선, 둘째 능선의 높이, 가장 높은 능선의 번호]. 능선 하나 안에서는 가장 높은 조각을 쓴다.
## 가장 가까운 조각만 쓰면 굽은 능선 안쪽에서 높이가 끊긴다.
## 이웃한 조각끼리는 SEAM만큼 둥글려 굽은 능선 안쪽에 조각마다 꺾인 면이 빗살처럼 서지 않게 한다.
## 마루에서는 사면이 0도에서 시작해 반경만큼 내려가며 적은 각도로 선다. T-11
func _mountain(p: Vector2, peaks: PackedInt32Array) -> Vector4:
	var bare: float = _base
	var first: float = _base
	var second: float = _base
	var best: int = -1
	var top: float = -INF
	for i: int in peaks:
		if i < 0:
			var near: float = maxf(VALLEY - absf(bare - top), 0.0)
			bare = maxf(bare, top) + near * near / (4.0 * VALLEY)
			if top > first:
				second = first
				first = top
				best = -1 - i
			elif top > second:
				second = top
			top = -INF
			continue
		var ap := p - _r_at[i]
		var ab := _r_ab[i]
		var t: float = clampf(ap.dot(_r_way[i]), 0.0, 1.0)
		var v := ap - ab * t
		var form := _r_form[i] + _r_turn[i] * t
		var far: float = v.length()
		var aside: float = v.dot(_r_left[i])
		var drop: float = far * form.y + aside * form.z  # 왼쪽과 오른쪽 경사는 능선 끝을 돌아가며 이어진다
		if far < form.w * ROUND:
			drop *= sqrt(1.0 - exp(-far * far / (form.w * form.w)))
			if far < CELL * 2.0:  # 마루에서 비껴 놓인 격자점도 마루와 비슷한 높이로 잡히게 한다
				drop *= 1.0 - exp(-far * far / NICK)
		var rib := _r_rib[i]
		if rib != Vector4.ZERO:
			drop += _worn(rib, t, aside, far)
		var here: float = form.x - drop
		if here > top - SEAM:
			var close: float = maxf(SEAM - absf(top - here), 0.0)
			top = maxf(top, here) + close * close / (4.0 * SEAM)
	return Vector4(bare, first, second, best)


## 톱니 밑의 갈비가 마루에서 far만큼 내려오는 동안 닳은 높이. 마루에서 0이고 내려갈수록 커지기만 하므로
## 마루의 고도는 그대로이고 사면은 적은 각도보다 눕지 않는다. T-12
static func _worn(rib: Vector4, t: float, aside: float, far: float) -> float:
	var full: float = rib.x + rib.z * t if aside > 0.0 else rib.y + rib.w * t
	return full * far * far / (far * far + WEAR * WEAR)


## 둘째로 높은 능선 위로 침식할 수 있는 산이 얼마나 남았는가. 두 능선이 만나는 골바닥에서 0이다. T-04
static func _room(rock: Vector4) -> float:
	return maxf(minf(rock.y - rock.z, SINK) - VALLEY, 0.0)


## 마루에서 far만큼 내려오는 동안 물골이 마루를 따라 비낀 거리. run은 그 점에서 가장 가까운 마루의 자리다.
## 고르게 비끼면서 저마다 조금씩 휜다. 골머리에서는 0이라 마루의 틈과 어긋나지 않는다.
func _drift(far: float, run: float, lane: float, lean: float) -> float:
	return far * lean + 8.0 * minf(far / 30.0, 1.0) * _waves.get_noise_2d(far / 80.0, lane + run / 110.0 + 300.0)


## 물길 하나가 마루에서 RUNG m 멀어질 때마다 [깎는 깊이, 둘째 능선보다 1 m 높을 때마다 깎을 수 있는 깊이, 실제로 낮아지는 높이,
## 다음 칸까지 얕아질 수 있는 높이]. 산이 지면에 드러나는 마지막 칸에서 끝나고, 그 아래는 마지막 값을 쓴다.
## 물이 그러듯 어귀의 높이를 먼저 정하고 거슬러 오른다. 바닥이 HOLD보다 눕지 않을 만큼만 파므로 골은 어귀로 갈수록 얕아지고,
## 걷는 골바닥이나 갇힌 구덩이가 생기지 않는다. 어귀는 산이 길 옆 벽에 잘리는 모서리나 맞은편 능선과 만나는 골바닥이다. T-04
## 길이 사면을 여러 번 가로지르면 그때마다 어귀가 하나씩 있다.
func _carve(axis: Axis) -> PackedVector4Array:
	var out := PackedVector4Array()
	out.resize(RUNGS)
	out.fill(Vector4.ZERO)
	if axis.deep < 0.5:
		return out.slice(0, 1)
	var crest := axis.crest
	var total: float = crest.runs[-1]
	var bares := PackedFloat32Array()  # 깎기 전의 산
	var lows := PackedFloat32Array()  # 바닥이 내려갈 수 있는 높이
	var rooms := PackedFloat32Array()  # 산이 지면에 드러나지 않는 자리는 0
	var stills := PackedFloat32Array()
	var base: float = -INF  # 바닥이 이어질 아래쪽의 높이
	var pull := Pull.new()
	var run: float = axis.seat
	var before := Vector2.INF
	for n: int in RUNGS:
		var far: float = n * RUNG
		var lean: float = _drift(far, run, crest.lane + axis.side * 1.5, crest.lean)
		run = axis.seat - lean
		# 능선 끝에서는 비낌을 FAN에 걸쳐 거둔다. _erode()와 같은 자리가 나온다
		if run > total:
			run = total + (run - total) / maxf(1.0 - lean / FAN, 0.01)
		elif run < 0.0:
			run /= maxf(1.0 + lean / FAN, 0.01)
		var p := crest.beside(run, axis.side, far)
		var way := p - before if before.is_finite() else Vector2.ZERO
		before = p
		pull.near = _near(p) if run > -FAN and run < total + FAN else null
		if pull.near == null:  # 맵 밖이거나, 비낀 물길이 아직 이 사면에 들지 않았다
			bares.append(0.0)
			lows.append(-INF)
			rooms.append(0.0)
			stills.append(0.0)
			continue
		_gather(p, pull)
		var rock := _mountain(p, pull.near.peaks)
		var room: float = _room(rock) if int(rock.w) == axis.ridge else 0.0
		var up: float = 1.0 - minf(far / (axis.deep * 2.6 + 1.0), 1.0)
		var spare: float = pull.spare(rock.x, way)
		var low: float = rock.x - minf(minf(spare, room * 0.4), axis.deep * (1.0 - up * up)) * pull.still
		var buried: bool = pull.weight > 0.0 or pull.cap < low  # 길이나 그 옆의 벽이 지면이다
		if buried:
			low = pull.sum / pull.weight if pull.weight > 0.0 else rock.x - spare
		if room <= 0.0:
			base = low
			break
		bares.append(rock.x)
		lows.append(low)
		rooms.append(0.0 if buried else room)
		stills.append(pull.still)

	var rise: float = HOLD * RUNG * sqrt(1.0 + crest.lean * crest.lean)
	for n: int in range(rooms.size() - 1, -1, -1):
		if rooms[n] <= 0.0:
			base = lows[n]
			continue
		base = minf(maxf(lows[n], base + rise), bares[n])
		var cut: float = bares[n] - base
		var deep: float = cut / maxf(stills[n], 0.25)  # 높이를 낼 때 still을 곱한다
		var give: float = 0.0
		if n + 1 < rooms.size() and is_finite(lows[n + 1]):  # 맵 밖의 칸은 높이가 없다
			give = maxf(bares[n] - bares[n + 1] - rise, 0.0)
		out[n] = Vector4(deep, deep * 1.15 / rooms[n], cut, give)
	# 묻힌 자리는 위아래에서 이어 둔다. 길이 물골을 비스듬히 지나면 물길에서 비킨 자리에는 같은 거리의 바닥이 드러난다
	var last: int = 0
	for n: int in range(1, rooms.size()):
		if rooms[n] <= 0.0:
			continue
		for k: int in range(last + 1, n):
			out[k] = out[last].lerp(out[n], float(k - last) / (n - last))
		last = n
	return out.slice(0, last + 1)


## 물골의 바닥을 적고, 그 사이에 선 등을 정해 적는다. 등은 양옆 물골의 바닥이 모두 나와야 셈할 수 있다. T-15
func _add_spurs(beds: Array) -> void:
	for bed: PackedVector4Array in beds:
		for k: int in RUNGS:
			var at := bed[mini(k, bed.size() - 1)]
			_g_beds.append(Vector2(at.x, at.y))
	var whole := PackedVector2Array()  # 적은 산 그대로인 등
	whole.resize(RUNGS)
	whole.fill(Vector2.ZERO)
	# 왼쪽과 오른쪽이 번갈아 있으므로 앞 물골의 같은 쪽은 두 칸 앞이다
	var shape := func(n: int) -> PackedVector2Array:
		return _spur(_axes[n], beds[n - 2], beds[n]) if _axes[n].spur > 0 else whole
	for rim: PackedVector2Array in _each(beds.size(), shape):
		_g_rims.append_array(rim)
	_g_rims.append_array(whole)  # 맨 끝 물골의 뒤 등. 왼쪽과 오른쪽
	_g_rims.append_array(whole)


## axis와 그 앞 물골 사이의 등이 칸마다 낮아지는 깊이. 꼴은 _g_beds와 같다. T-15
## 등은 적은 산을 따라 내려오다 벼랑으로 끊기고, 그 밑은 골바닥만큼만 누운 어깨로 이어져 적은 산에 다시 닿는다. 어깨가 끝나야 다음 벼랑이 선다.
## 얕은 쪽 물골보다 깊어지지 않으므로 구덩이가 생기지 않는다. 벼랑의 자리와 높이가 등마다 달라 옆 등과 한 줄로 이어지지 않는다.
static func _spur(axis: Axis, before: PackedVector4Array, after: PackedVector4Array) -> PackedVector2Array:
	var lane: float = axis.crest.lane
	var turn: int = 0 if axis.side > 0.0 else 1
	var sag: float = _chance(lane, axis.spur, 1 + turn)
	sag *= sag * 0.65  # 벼랑이 없는 자리에서도 등마다 조금씩 다르게 낮다
	var foot: int = mini(before.size(), after.size())  # 두 물골이 모두 지면에 드러나는 칸 수
	var next: int = 2 + int(_chance(lane, axis.spur, 13 + turn) * 8.0)  # 이 칸부터 벼랑이 설 수 있다
	var deep: float = 0.0
	var drop: float = 0.0  # 서 있는 벼랑이 더 떨어질 높이
	var give: float = 0.0  # 앞 칸에서 이 칸까지 얕아질 수 있는 높이
	var out := PackedVector2Array()
	for n: int in RUNGS:
		var bed := before[mini(n, before.size() - 1)].min(after[mini(n, after.size() - 1)])
		var least: float = bed.z * sag
		if drop <= 0.0:
			deep = maxf(deep - give, least)
			if n >= next and n < foot and deep <= least and bed.z - least > 4.0:
				drop = minf((bed.z - least) * lerpf(0.5, 0.95, _chance(lane, axis.spur, 20 + n * 2 + turn)), TALL)
				next = n + 4 + int(_chance(lane, axis.spur, 90 + n * 2 + turn) * 8.0)
		if drop > 0.0:
			deep += minf(drop, CRAG)
			drop -= CRAG
		deep = minf(deep, bed.z)
		give = bed.w * 0.9  # 골바닥보다 조금 더 가파르게 남긴다
		out.append(Vector2(bed.x, bed.y) * (deep / maxf(bed.z, 0.01)))
	return out


## 능선 하나의 사면에서 덜어 내는 높이. 마루에서 0으로 시작해 내려갈수록 깊어진다. 산이 지면에 드러나는 자리(shown)에서만 구한다. T-01
## 골인지 등인지와 내려가는 방향은 길 옆 비탈도 따르므로 언제나 pull에 적는다. T-10, T-16
## 40도보다 완만하게 적은 능선은 걷는 둔덕이라 깎지 않는다.
## 마루의 어느 자리에 딸린 사면인지는 가까운 조각들의 평균으로 정한다. 조각마다 따로 정하면 8 m마다 줄무늬가 선다.
func _erode(p: Vector2, rock: Vector4, shown: bool, pull: Pull) -> float:
	var ridge: int = int(rock.w)
	var pieces: PackedInt32Array = pull.near.flanks[ridge]
	var total: float = _r_total[ridge]
	var spots := Vector4.ZERO  # 가중치, 마루 위의 자리, 자리의 제곱, 마루까지의 거리
	var tilts := Vector4.ZERO  # 왼쪽이면 1이고 오른쪽이면 -1, 사면의 tan, 내려가는 방향 x, z
	for i: int in pieces:
		var ap := p - _r_at[i]
		var along: float = ap.dot(_r_way[i])
		var t: float = clampf(along, 0.0, 1.0)
		var v := ap - _r_ab[i] * t
		var form := _r_form[i] + _r_turn[i] * t
		var gap: float = maxf(v.length(), 0.001)
		var aside: float = v.dot(_r_left[i])
		var side: float = aside / gap
		var steep: float = form.y + side * form.z
		var w: float = 1.0 - (rock.y - form.x + gap * steep + _worn(_r_rib[i], t, aside, gap)) / BLEND
		if w <= 0.0:
			continue
		w *= w
		var seat: float = _r_run[i] + _r_long[i] * along  # 선분을 벗어나도 그 직선 위의 자리로 세어 이웃과 이어진다
		seat += maxf(seat - total, minf(seat, 0.0)) * (FAN / gap - 1.0)  # 능선 끝을 돌 때는 방향만 따른다. 거리를 따르면 코 앞에 가로 단이 선다
		spots += Vector4(1.0, seat, seat * seat, gap) * w
		tilts += Vector4(side, steep, v.x / gap, v.y / gap) * w
	pull.sense = 0.0
	pull.flow = Vector2.ZERO
	if spots.x <= 0.0:
		return 0.0
	tilts /= spots.x
	spots /= spots.x
	var far: float = spots.w
	var fall: float = tilts.y
	# 굽은 능선 안쪽에서 멀리 떨어진 두 자리가 함께 잡히면 평균한 자리에 뜻이 없다. 그만큼 침식을 줄인다
	var spread: float = (spots.z - spots.y * spots.y) / 400.0
	pull.sense = 1.0 / (1.0 + spread * spread)
	var bold: float = pull.sense * clampf((fall - 0.84) * 8.0, 0.0, 1.0)
	pull.flow = Vector2(tilts.z, tilts.w).normalized() * maxf(far * fall * bold, 0.001)

	# 어느 물골의 어디인가
	var lane: float = _r_lane[ridge] + tilts.x * 1.5
	var past: float = clampf(maxf(spots.y - total, -spots.y) / FAN, 0.0, 1.0)  # 능선 끝을 돌아간 정도
	var at: float = spots.y + SIDE * tilts.x + _drift(far, spots.y, lane, _r_lean[ridge]) * (1.0 - past)
	at = clampf(at, _r_ends[ridge].x, _r_ends[ridge].y)
	var k: int = _r_gully[pieces[0]]
	while at >= _g_span[k].z:
		k += 1
	while at < _g_span[k].x:
		k -= 1
	var span := _g_span[k]
	var x: float = at - span.y
	var half: float = span.z - span.y if x > 0.0 else span.y - span.x
	var left: float = 0.5 + 0.5 * tilts.x
	var bulks := _g_bulks[k]
	var bulk: float = lerpf(bulks.w, bulks.y, left) if x > 0.0 else lerpf(bulks.z, bulks.x, left)
	# 골은 좁고 등은 넓다. 큰 등일수록 둥글고 작은 등은 칼등에 가깝다. 이웃한 물골과 만나는 등에서 0이다
	var inward: float = 1.0 - (sqrt(x * x + 6.0) - 2.45) / (sqrt(half * half + 6.0) - 2.45)
	var hollow: float = inward * (1.0 - lerpf(0.3, 0.9, bulk) * (1.0 - inward))
	# 골머리가 둘이면 내려가며 하나로 모인다
	var fork: float = lerpf(_g_fork[k].y, _g_fork[k].x, left) * maxf(1.0 - far / span.w, 0.0)
	var arm: float = span.z - span.y if fork > 0.0 else span.y - span.x
	var branch: float = 1.0 - absf(x - fork * 0.55 * arm) / (0.42 * arm)
	if branch > 0.0:
		hollow = maxf(hollow, 0.75 * branch * (0.4 + 0.6 * branch))
	pull.flute = hollow * minf(far / 10.0, 1.0)
	pull.front = lerpf(8.0, 44.0, bulk) * maxf(1.0 - 2.0 * hollow, 0.0)  # 골 한가운데에 닿기 전에 0이라 양옆 등의 값이 거기서 끊기지 않는다
	if not shown:
		return 0.0

	# 골바닥과 이쪽 등을 잇는다. 등에서 옆으로 벗어날수록 등의 더 아래 칸을 읽으므로, 벼랑이 가로로 곧은 턱이 아니라
	# 산 아래로 내민 코가 된다. 작은 등일수록 뾰족하다. T-15
	var rung: float = minf(far / RUNG, RUNGS - 1.001)
	var step: int = int(rung)
	var ahead: float = minf((far + lerpf(1.1, 0.4, bulk) * (half - absf(x))) / RUNG, RUNGS - 1.001)
	var next: int = int(ahead)
	var dig := Vector2.ZERO  # _g_beds와 같은 [깊이, 깊이의 한계]
	var body: float = 0.0  # 골바닥이 등보다 낮은 깊이
	for n: int in 2:
		var share: float = left if n == 0 else 1.0 - left
		if share < 0.0001:
			continue
		var row: int = (k * 2 + n) * RUNGS
		var bed := _g_beds[row + step].lerp(_g_beds[row + step + 1], rung - step)
		if x > 0.0:  # 뒤 등은 다음 물골의 앞 등이다
			row += RUNGS * 2
		var rim := _g_rims[row + next].lerp(_g_rims[row + next + 1], ahead - next).min(bed)
		dig += rim.lerp(bed, hollow) * share
		body += (bed.x - rim.x) * share
	var out: float = dig.x
	if half > 14.0 and body > 4.0:  # 골의 옆면을 타고 바닥으로 모이는 잔골. 등과 바닥에서는 0이다
		var u: float = minf(absf(x) / half, 1.0)
		var rill: float = _gully(
				(far + 1.7 * absf(x)) / 46.0, lane + (k % 40) * 5.3 + (52.1 if x > 0.0 else 50.0), 0.13)
		out += rill * 4.0 * u * (1.0 - u) * minf((body - 4.0) * 0.3, 6.0)
	out *= bold
	# 맞은편 능선과 만나는 골바닥에서 0이 되게 한다. 마주 보는 두 사면에서 바닥이 HOLD를 지키는 몫까지는 어디서나 판다
	var hold: float = 0.5 * maxf(1.0 - HOLD / maxf(fall, 0.1), 0.0)
	return minf(out, minf(DEEP, _room(rock) * maxf(dig.y, hold)))


## 0은 지능선의 등, 1은 그 사이 물골의 바닥. 등은 둥글고, 바닥은 blunt가 작을수록 V자로 꺾인다.
func _gully(x: float, lane: float, blunt: float) -> float:
	var n: float = _waves.get_noise_2d(x, lane)
	return pow(maxf(0.0, 1.0 - (sqrt(n * n + blunt * blunt) - blunt) / 0.55), 1.3)


## 90 m 안팎의 덩어리로 바뀌는 값. 0보다 크면 홈이 드러난 코이고, 작으면 매끈하게 누운 자락이다.
## 산의 지능선이 이어지지 않는 비탈을 나눌 때만 쓴다. T-13
func _broad(p: Vector2) -> float:
	return _waves.get_noise_2d(p.x / 90.0 + 31.0, p.y / 90.0) * 2.0


# 길 옆 비탈 ----------------------------------------------------------------

## n번째 막힌 비탈이 덜어 내려는 높이. 바위 코는 길 가까이 나오고 그 사이는 room까지 물러난다. T-05
## 발치는 걷는 너덜에서 걷지 못하는 비탈을 거쳐 벽으로 선다. 한 번에 꺾으면 격자가 바닥과 벽의 경계를 톱니로 자른다.
## 산의 물골은 비탈을 따라 내려와 어귀에서 가장 넓게 벌어진다. 물골 바닥도 STAND보다 눕지 않는다. T-10
## 산의 지능선은 길 옆까지 내려와 앞면으로 선다. 앞면은 산보다 낮은 데서 턱으로 끝나고 그 뒤의 벽은 물러나 이어진다. T-16
## tie는 이 비탈이 뒤에 선 산의 골과 등을 그대로 잇는 몫이다. 0이면 산을 가로질러 판 벽이라 저 혼자 덩어리로 나뉜다.
## 넓은 무늬는 p의 자리만 따른다. 가장 가까운 길의 점을 따르면 굽은 길 안쪽에서 그 점이 건너뛸 때 벼랑이 끊긴다.
## 좁은 홈만 비탈의 밑동을 따라 곧게 세운다. p의 자리를 따르면 길과 나란히 누운 홈이 걷는 턱과 도랑이 된다. T-13
func _recess(p: Vector2, pull: Pull, n: int, tie: float) -> float:
	var face := pull.faces[n]
	var out: float = face.x
	var fall: float = face.y
	var side: float = face.w  # 길 양쪽의 무늬를 서로 다르게 한다
	if out <= 0.0:
		return 0.0
	var flute: float = pull.flute * tie
	# 완만한 비탈은 물러나면 걸어 오르게 되고, 협곡의 두 벽은 너무 벌어진다
	var room: float = face.z * clampf((fall - 1.1) / 0.5, 0.3, 1.0) * clampf((3.4 - fall) / 1.4, 0.5, 1.0)
	var wide: float = _gully(p.x / 70.0 + side + 5.0, p.y / 70.0, 0.1)  # 비탈 전체가 물러난 자리. 길을 따라 좁은 목과 번갈아 나온다
	var nook: float = _gully(p.x / NOOK + side, p.y / NOOK + 40.0, 0.4)
	var nose: float = (1.0 - 0.8 * _gully(p.x / BAY + side, p.y / BAY, 0.22)) * (1.0 - 0.3 * nook) * (1.0 - 0.7 * flute)
	var bay: float = room * (0.6 + 0.8 * wide) * (1.0 - nose)
	var scree: float = 0.3 + bay * 0.5  # 너덜의 폭. 걸을 수 있으므로 넓히면 floor 밖의 보행 면적이 그만큼 는다
	var skirt: float = scree + 1.5 + bay * 0.5  # 벽이 서기 시작하는 자리
	var rise: float = maxf(minf(out, scree) * SCREE, minf(out, skirt) * SKIRT - scree * (SKIRT - SCREE))
	var up: float = out - skirt
	if up > 0.0:
		# 벽은 덩어리마다 다르게 선다. 코는 적은 각도로 서고 홈이 드러난다. 그 사이의 자락과 골 어귀는 매끈하게 뒤로 눕는다. T-13
		var broad: float = clampf(_broad(p), -1.0, 1.0)
		var cove: float = lerpf(maxf(-broad, 0.0), maxf(2.0 * pull.flute - 1.0, 0.0), tie)  # 자락의 한가운데면 1
		var lean: float = lerpf(fall, maxf(fall * 0.72, minf(fall, STAND)), 0.8 * maxf(cove * 0.5, flute))
		var wall: float = up * SKIRT + (lean - SKIRT) * up * up / (up + 0.8)
		var front: float = lerpf(FRONT * (1.0 + 0.5 * broad), pull.front, tie)  # 앞면이 끝나는 높이
		var back: float = room * lerpf(maxf(broad, 0.0), minf(0.5 + pull.flute, 1.0), tie)  # 그 위의 벽이 물러난 거리
		# 잔 굴곡은 턱에 닿기 전에 거둔다. 남으면 턱이 군데군데 걷는 자리로 눕는다
		var fine: float = maxf(wide * 0.3, nook * 0.45)
		fine *= lerpf(1.0, clampf((front - wall) / 6.0, 0.0, 1.0), minf(back / 1.5, 1.0))
		if wall > front:
			wall = maxf(minf(wall, maxf(up * STAND, (up - back) * lean)), front + (wall - front) * BENCH / lean)
		# 홈의 바닥은 STAND로 오르다가 SLOT만큼 깊어지면 앞면과 나란히 선다. 가파른 벽일수록 빨리 깊어진다
		var slot: float = minf(wall, maxf(up * STAND, (up - SLOT * (1.0 + flute)) * lean))
		# 앞면은 넓고 그 사이의 홈은 좁다. 밑동에서 조금만 비끼게 해 자로 그은 줄이 되지 않게 한다
		var cleft: float = 0.0
		if pull.opens[n] > 0.0 and cove < 1.0:
			var root := (p - pull.aways[n] * out * 0.88) / CLEFT
			cleft = smoothstep(0.45, 0.95, _gully(root.x + side, root.y - 60.0, 0.1))
			cleft *= pull.opens[n] * (1.0 - 0.6 * minf(bay / 2.5, 1.0))  # 너덜이 쌓인 자리에서는 얕다
			# 홈마다 머리의 높이가 다르다. 절반쯤은 30 m가 되기 전에 가파르게 막히고 몇 줄만 높은 벽의 윗선까지 간다
			var tall: float = clampf(0.5 + _waves.get_noise_2d(root.x * 0.4 + side, root.y * 0.4 + 90.0), 0.0, 1.0)
			tall = 8.0 + 80.0 * tall * tall
			# 산이 이어진 벽은 물골이 이미 나눴으므로 얕게만 남긴다
			cleft *= clampf((tall - rise - slot) / (tall * 0.4), 0.0, 1.0) * (1.0 - cove) * (1.0 - 0.7 * tie)
		rise += lerpf(wall, slot, maxf(maxf(flute, cleft * 0.95), fine))
	return clampf(out * fall - rise, 0.0, minf(out * fall, LOSS))


## 길바닥의 가로 단면. 가장 낮은 줄이 길을 따라 좌우로 옮겨 다닌다. across는 오른쪽 가장자리 -1, 왼쪽 가장자리 1. T-08
func _dish(q: Vector2, across: float, deep: float) -> float:
	var low: float = 0.6 * _waves.get_noise_2d(q.x / 45.0, q.y / 45.0)
	var k: float = (across - low) / (1.0 + absf(low))
	return deep * (k * k - 1.0)


## 길에서 p를 마주 보는 자리마다 요구를 하나씩 건다. 스위치백이면 위아래 다리가 따로 잡힌다.
## 선분마다 수선을 내리면 굽은 길 바깥에서 t가 선분 앞에서는 달리고 꼭짓점의 쐐기에서는 멈춘다. 그 사이 바뀐
## 사면각에 거리가 곱해져 먼 비탈에 계단이 선다. 그래서 두 표본점의 법선 사이를 고르게 나눠 t를 정한다.
func _pull_steps(p: Vector2, steps: PackedInt32Array, pull: Pull) -> void:
	var before: int = -2
	var ahead: float = 0.0
	for i: int in steps:
		# 앞 법선을 지나온 거리. 이어진 선분은 앞 선분의 ahead를 그대로 쓰므로 틈도 겹침도 없다
		var past: float = ahead if i == before + 1 else (p - _f_at[i]).dot(_f_way[i])
		before = i
		ahead = (p - _f_at[i + 1]).dot(_f_way[i + 1])
		var beside: bool = past >= 0.0 and ahead < 0.0
		var t: float = 0.0
		if beside:
			t = past / (past - ahead)
		elif ahead >= 0.0 and _f_end[i + 1] == 2:
			t = 1.0
		elif past >= 0.0 or _f_end[i] != 1:
			continue
		var v := p - _f_at[i] - _f_ab[i] * t
		var far: float = v.length()
		var left: float = 0.5 + 0.5 * v.dot(_f_left[i]) / maxf(far, 0.001)
		if beside:
			left = roundf(left)  # 양쪽 값은 길 끝을 돌아가는 동안에만 섞는다
		var edge := _f_edge[i].lerp(_f_edge[i + 1], t)
		var half: float = TOE + lerpf(edge.x, edge.y, left)
		var out: float = far - half
		if out >= 0.0 and (pull.weight > 0.0 or pull.inner):
			continue
		# 가장자리의 고도까지 같은 식을 쓰므로 길바닥과 비탈이 이어진다
		var y: float = lerpf(_f_y[i], _f_y[i + 1], t)
		y += _dish(p - v, minf(far / half, 1.0) * (left * 2.0 - 1.0), _f_dish[i]) * pull.still
		if out < 0.0:
			pull.inside(y, -out, _seen(p, p - v, y, pull.near.cuts, null))
		else:
			# 굽이 안쪽에서는 멀어질수록 마주 보는 자리가 좁아지다 사라진다. 그 전에 홈을 거둔다
			var bend := _f_bend[i].lerp(_f_bend[i + 1], t)
			var open: float = smoothstep(0.35, 0.8, 1.0 - far * lerpf(bend.y, bend.x, left))
			_push(p, p - v, y, Vector4(out, lerpf(edge.z, edge.w, left), _f_room[i], left * 2.3), open, null, pull)


func _pull_pad(p: Vector2, pad: Pad, pull: Pull) -> void:
	var at: float = pad.rim(p)
	var i: int = int(at)
	var q := pad.poly[i] + pad.ab[i] * (at - i)
	var far: float = p.distance_to(q)
	var within: bool = pad.holds(p)
	var y: float = pad.level(p if within else q)
	if within or far < TOE:
		for band: Band in pull.near.cuts:
			if band.denies(p, y):
				return
		pull.inside(y, TOE + (far if within else -far), 1.0)
	elif pull.weight <= 0.0:
		var next: int = (i + 1) % pad.slope.size()
		var fall: float = lerpf(pad.slope[i], pad.slope[next], at - i)
		_push(p, q, y, Vector4(far - TOE, fall, pad.room, 1.1), lerpf(pad.open[i], pad.open[next], at - i), null, pull)


## 벽선 구간 안에서는 경계가 발치 띠와 꼭대기 띠를 완전히 가른다.
## 양 끝 바깥에는 경계가 없으므로 벽선에서 뒤로 10 m 사이에서만 두 띠를 사면으로 잇는다.
func _pull_band(p: Vector2, band: Band, spot: PackedFloat32Array, pull: Pull) -> void:
	var behind: float = spot[0]
	var over: float = spot[1]
	var q := Vector2(spot[5], spot[6])
	for tier: int in 2:
		var share: float = clampf(2.0 - behind / BACK if tier == 0 else behind / BACK, 0.0, 1.0)
		if over <= 0.0:
			share = 1.0 if (behind <= BACK) == (tier == 0) else 0.0
		if share <= 0.0:
			continue
		var y: float = spot[3 + tier]
		var from: float = -band.apron if tier == 0 else BACK
		var to: float = BACK if tier == 0 else TOP_END
		var side: float = maxf(0.0, maxf(from - behind, behind - to))
		var out: float = Vector2(over, side).length() - TOE
		if out < 0.0:
			var rim: float = behind - from if tier == 0 else to - behind
			var depth: float = maxf(0.0, minf(spot[2], rim)) - out
			pull.inside(y, depth, _seen(p, q, y, pull.near.cuts, band) * 4.0)  # 벽과 맞닿는 자리라 겹친 floor보다 우선한다
		elif pull.weight <= 0.0:
			_push(p, q, y, Vector4(out, BAND_TAN / share, 0.0, 0.0), 0.0, band, pull)


## face의 room이 0이면 적은 사면 그대로다. 벽 띠의 사면은 wall.gd와 맞물리므로 늘 0이다.
## 걷는 어깨는 산 쪽으로 끝이 있다. 끝이 없으면 30도 평면이 주능선을 자르고 맵 가장자리까지 간다. SHOULDER쯤부터는
## 거기를 밑으로 하는 막힌 비탈로 다룬다. 아래쪽은 다른 바닥까지 걸어 내려가는 둑이므로 적은 각도를 그대로 지킨다. T-06
func _push(p: Vector2, q: Vector2, y: float, face: Vector4, open: float, own: Band, pull: Pull) -> void:
	var d: float = face.x * face.y
	if pull.inner or not pull.near.matters(y, y, d):
		return
	var seen: float = _seen(p, q, y, pull.near.cuts, own)
	if seen <= 0.0:
		return
	var up: float = d
	var gentle: float = clampf((SHUT - face.y) / (SHUT - WALKS), 0.0, 1.0)  # 걷는 어깨면 1, 막힌 사면이면 0
	if gentle > 0.0:
		var knee: float = gentle * (SHOULDER + 5.0 * _waves.get_noise_2d(p.x / 45.0, p.y / 45.0 + 70.0))
		up = minf(face.x, knee) * face.y
		face.x = maxf(face.x - knee, 0.0)
		face.y = lerpf(face.y, RISE, gentle)
		up += face.x * face.y
	pull.outside(p - q, y, d / seen, up / seen, face, open)


## 벽 뒤 경계에 가린 floor는 0, 경계 끝에서 SHADOW 넘게 비켜 보이면 1.
## 위층 길이 벽 앞을 돋우거나 아래층 길이 벽 뒤를 깎지 못하게 한다.
static func _seen(p: Vector2, q: Vector2, y: float, cuts: Array[Band], own: Band) -> float:
	var seen: float = 1.0
	if cuts.is_empty():
		return seen
	var sight := Rect2(p, Vector2.ZERO).expand(q).grow(SHADOW)
	for band: Band in cuts:
		if band == own or not sight.intersects(band.box):
			continue
		if band.denies(q, y):
			return 0.0
		var cut := band.cut
		for k: int in cut.size() - 1:
			if Geometry2D.segment_intersects_segment(p, q, cut[k], cut[k + 1]) != null:
				return 0.0
		for end: Vector2 in [cut[0], cut[-1]]:
			var near := Geometry2D.get_closest_point_to_segment(end, p, q)
			seen = minf(seen, near.distance_to(end) / SHADOW)
	return seen


# 가린 시선 ------------------------------------------------------------------

## 데이터가 가린다고 적은 시선을 침식이 열었으면 그 앞을 가리던 산만 적은 대로 되돌린다. T-14
## 적은 산으로도 열리는 시선은 배치의 문제다. 그대로 두고 검사가 알리게 한다.
func _keep_hidden(data: Dictionary) -> void:
	var spots := _targets(data)
	var eyes := PackedVector3Array()
	var goals := PackedVector3Array()
	for beat: Dictionary in data.get("beats", []):
		for id: String in beat["hide"]:
			if spots.has(id):
				eyes.append(beat["pos"] + Vector3.UP * 1.6)
				goals.append(spots[id] + Vector3.UP)
	var cover := func(n: int) -> Vector2: return _cover(eyes[n], goals[n])
	var calms := PackedVector2Array()
	for calm: Vector2 in _each(eyes.size(), cover):
		if calm.is_finite():
			calms.append(calm)

	var rects: Array[Rect2i] = []
	for calm: Vector2 in calms:
		var from := Vector2i(((calm - origin) / CELL - Vector2.ONE * CALM / CELL).floor())
		var rect := Rect2i(from, Vector2i.ONE * (ceili(CALM * 2.0 / CELL) + 2))
		rects.append(rect.intersection(Rect2i(Vector2i.ZERO, size)))
	var solve := func(n: int) -> PackedFloat32Array: return _solve(_sift(_all, origin, rects[n]), origin, calms)
	var parts := _each(rects.size(), solve)
	for n: int in rects.size():
		var part: PackedFloat32Array = parts[n]
		var wide: int = rects[n].size.x
		for i: int in part.size():
			var at := rects[n].position + Vector2i(i % wide, floori(float(i) / wide))
			heights[at.y * size.x + at.x] = part[i]


## 시선의 표적이 될 수 있는 것들의 자리. 규칙은 map_root.gd의 anchor()와 같다.
## 벽 전체와 발판에 얹은 물건처럼 벽의 모양까지 셈해야 하는 것은 없다. 원뿔과 부채꼴은 뿌리와 끝의 가운데로 어림한다.
func _targets(data: Dictionary) -> Dictionary:
	var out := {}
	for row: Dictionary in data.get("props", []):
		if row["pos"] is Vector3:
			out[row["id"]] = row["pos"]
	for row: Dictionary in data.get("arenas", []):
		out[row["id"]] = row["center"]
	for row: Dictionary in data.get("solids", []):
		out[row["id"]] = Vector3(row["at"][0][0], row["at"][0][1], row["at"][0][2])
	for row: Dictionary in data["floors"]:
		if row["kind"] != "pad":
			var mid: Array = row["pts"][row["pts"].size() >> 1]
			out[row["id"]] = Vector3(mid[0], mid[1], mid[2])
	for n: int in _all.bands.size():
		for bump: Dictionary in data["walls"][n].get("relief", []):
			if bump["kind"] in ["cone", "fan"]:
				var at := _all.bands[n].point(bump["u"], bump["out"] * 0.5)
				out[bump["id"]] = Vector3(at.x, bump["y"], at.y)
	return out


## 눈과 표적 사이가 열렸으면, 적은 산이 그 선을 가장 높이 막는 자리. 닫혀 있거나 적은 산으로도 열리면 Vector2.INF다.
func _cover(eye: Vector3, goal: Vector3) -> Vector2:
	var steps: int = floori(eye.distance_to(goal) - 3.5)  # 표적의 3 m 앞부터는 가린 것으로 치지 않는다
	for n: int in range(1, steps + 1):
		var q := eye.move_toward(goal, n)
		if height(q.x, q.z) > q.y + 0.3:
			return Vector2.INF
	var pull := Pull.new()
	var out := Vector2.INF
	var best: float = 0.6
	for n: int in range(1, steps + 1):
		var q := eye.move_toward(goal, n)
		var p := Vector2(q.x, q.z)
		pull.near = _near(p)
		if pull.near == null:
			continue
		pull.calms = PackedVector2Array([p])  # 적은 산 그대로
		var over: float = _level(p, pull) - q.y
		if over > best:
			best = over
			out = p
	return out


# 물가의 둑 ------------------------------------------------------------------

## 물길 곁의 땅을 그 물길에 물이 서는 높이보다 bank m 높게 세운다. 적지 않은 맵은 부르지 않는다. T-17
## 물길은 길처럼 폭만 적으므로 곁의 땅이 낮으면 둑 없는 둑길이 된다. 물은 하류의 목까지 차는데 가장자리에는 막아 줄 땅이 없다.
## 막아 줄 땅이 이미 SHORE 안에 있으면 그대로 두고, 없는 자리에만 돋운다. 낮추지 않는다.
func _add_banks(data: Dictionary) -> void:
	var rivers: Array[River] = []
	for row: Dictionary in data["floors"]:
		if row["kind"] == "stream":
			rivers.append(_river(row))
	for river: River in rivers:
		var end := river.at[-1]
		var best: float = INF
		for other: River in rivers:
			if other == river or not other.box.intersects(river.box):
				continue
			for n: int in other.at.size():
				if river.box.has_point(other.at[n]):
					river.others.append(Vector3(other.at[n].x, other.at[n].y, minf(other.wide[n].x, other.wide[n].y)))
			var n: int = other.nearest(end)
			var gap: float = other.at[n].distance_to(end)
			# 같은 자리에서 그치는 물길은 받는 물길이 아니다
			if other.at[-1].distance_to(end) > 1.0 and gap < minf(best, maxf(other.wide[n].x, other.wide[n].y)) \
					and absf(other.hold[n] - river.hold[-1]) < 2.0:
				best = gap
				river.into = other
				river.meets = n
	for river: River in rivers:
		_dam(river)
		river.last = river.at.size() - 1
		while river.last > 0 and river.into == null and river.at[river.last].distance_to(river.at[-1]) < LIP:  # LIP보다 짧은 물길에는 둑이 서지 않는다
			river.last -= 1
	var heaps: Array[Dictionary] = []  # 물길마다 격자점 번호 -> [길과 평지에서의 높이, 산비탈에서의 높이]
	for river: River in rivers:
		var marks := {}
		for side: int in 2:
			_line_bank(river, side, float(data["bank"]), marks)
		heaps.append(marks)
	for i: int in rivers.size():
		for at: int in heaps[i]:
			var p := origin + Vector2(at % size.x, floori(float(at) / size.x)) * CELL
			if not rivers[i].crossed(p) and not rivers[i].falls(p):
				var mark: Vector2 = heaps[i][at]
				heights[at] = maxf(heights[at], minf(mark.x if floor_at(p.x, p.y) != "" else mark.y, _guard(p)))


func _river(row: Dictionary) -> River:
	var out := River.new()
	var rows := trace(row["pts"], CELL * 0.5)
	# 떨어지는 물을 받는 소는 벽 밑까지 찬다
	var first := rows[0]
	var from := Vector2(first[0], first[2])
	for band: Band in _all.bands:
		var spot := band.locate(from)
		if spot[1] > 0.0 or spot[0] > 0.0 or spot[0] < -band.apron or absf(spot[3] - first[1]) > 2.0:
			continue
		var foot := Vector2(spot[5], spot[6])
		foot += from.direction_to(foot) * CELL  # 암벽의 발치는 벽선보다 조금 뒤다
		for k: int in ceili(from.distance_to(foot) / (CELL * 0.5)):
			var more := first.duplicate()
			var p := from.move_toward(foot, (k + 1) * CELL * 0.5)
			more[0] = p.x
			more[2] = p.y
			rows.push_front(more)
	out.box = Rect2(from, Vector2.ZERO)
	for n: int in rows.size():
		var here := rows[n]
		var a := rows[maxi(n - 1, 0)]
		var b := rows[mini(n + 1, rows.size() - 1)]
		var at := Vector2(here[0], here[2])
		var left := Vector2(b[2] - a[2], a[0] - b[0]).normalized()
		out.at.append(at)
		out.left.append(left)
		out.wide.append(Vector2(here[5], here[4]))
		out.fall.append(Vector2(tan(deg_to_rad(here[7])), tan(deg_to_rad(here[6]))))
		out.box = out.box.expand(at)
		var low: float = INF
		var side: float = -here[5] * 0.7  # 낮은 줄은 가운데에서 폭의 0.6배까지만 비낀다. T-08
		while side <= here[4] * 0.7:
			var p := at + left * side
			low = minf(low, height(p.x, p.y))
			side += 0.5
		out.hold.append(low)
	out.box = out.box.grow(SHORE + 6.0)
	return out


## 하류에서 거슬러 오르며 물이 서는 높이를 정한다. 목이나 여울보다 상류의 바닥이 낮으면 거기까지 찬다.
func _dam(river: River) -> void:
	if river.filled:
		return
	river.filled = true
	var up: float = -INF
	if river.into != null:
		_dam(river.into)
		up = river.into.hold[river.meets]
	for n: int in range(river.hold.size() - 1, -1, -1):
		up = maxf(up, river.hold[n])
		river.hold[n] = up


## 물길 한쪽(오른쪽 0, 왼쪽 1)에 둑이 드는 자리를 찾아 marks에 적는다.
func _line_bank(river: River, side: int, bank: float, marks: Dictionary) -> void:
	var count: int = river.at.size()
	var crest := PackedVector2Array()  # 둑마루
	var most := PackedFloat32Array()  # 거기에 둘 수 있는 고도. 둑을 세우지 않는 자리는 -INF
	var open := PackedByteArray()  # 막아 줄 땅이 없는 자리
	crest.resize(count)
	most.resize(count)
	most.fill(-INF)
	open.resize(count)
	for n: int in river.last + 1:
		var way := river.left[n] * (side * 2.0 - 1.0)
		var edge := river.at[n] + way * river.wide[n][side]
		var wave: float = _waves.get_noise_2d(edge.x / 9.0 + side * 40.0, edge.y / 9.0 + 200.0)  # 물가가 적은 폭과 나란한 줄이 되지 않게 한다
		var out: float = 1.0 + 0.4 * wave
		crest[n] = edge + way * out
		if river.crossed(edge + way * 0.3):
			continue
		var top: float = river.hold[n] + bank + 0.05 * wave
		var land: float = -INF
		for k: int in 6:
			var p := edge + way * (SHORE * k * 0.2)
			land = maxf(land, height(p.x, p.y))
		open[n] = int(land < top - 0.1)
		var foot: float = _foot(crest[n])
		while foot + HEAP < top and out < SHORE + 0.25:
			out += 0.25
			crest[n] = edge + way * out
			foot = _foot(crest[n])
		most[n] = minf(top, foot + HEAP)
	# 양 끝은 막아 주는 땅까지 한 칸 겹치고, 거기서 물길을 따라 낮아지며 묻힌다
	var tops := PackedFloat32Array()
	tops.resize(count)
	tops.fill(-INF)
	for n: int in count:
		if open[n] == 1:
			for k: int in range(maxi(n - 2, 0), mini(n + 3, count)):
				tops[k] = most[k]
	for n: int in range(1, count):
		tops[n] = minf(most[n], maxf(tops[n], tops[n - 1] - crest[n].distance_to(crest[n - 1]) * RAMP))
	for n: int in range(count - 2, -1, -1):
		tops[n] = minf(most[n], maxf(tops[n], tops[n + 1] - crest[n].distance_to(crest[n + 1]) * RAMP))
	for n: int in count - 1:
		if minf(tops[n] - river.hold[n], tops[n + 1] - river.hold[n + 1]) > 0.0:
			_heap(crest[n], crest[n + 1], tops[n], tops[n + 1], river.left[n] * (side * 2.0 - 1.0), river.fall[n][side], marks)


## 벽 앞 평지와 암벽 밑이면 선언한 발치의 고도, 아니면 INF.
func _foot(p: Vector2) -> float:
	for band: Band in _all.bands:
		var spot := band.locate(p)
		if spot[1] <= 0.0 and spot[0] <= BACK * 0.5 and spot[0] >= -band.apron:
			return spot[3]
	return INF


## 벽 앞에서 둑이 넘지 못하는 고도. 보호선 안은 선언한 발치이고 거기서 RAMP로 솟으므로, 소의 양옆을 따라온 둑이 벽에 닿기 전에
## 낮아지며 그친다. 격자가 이 면을 잘라 이어도 보호선의 지면은 0.22 m 넘게 솟지 않는다. 벽 앞이 아니면 INF.
func _guard(p: Vector2) -> float:
	var out: float = INF
	for band: Band in _all.bands:
		var spot := band.locate(p)
		if spot[1] <= 0.0 and spot[0] <= BACK * 0.5 and spot[0] >= -band.apron:
			out = minf(out, spot[3] + maxf(-spot[0] - GUARD, 0.0) * RAMP)
	return out


## 둑마루 한 도막이 덮는 격자점. way는 물에서 멀어지는 쪽이고 fall은 산비탈로 떨어지는 쪽의 사면이다.
func _heap(a: Vector2, b: Vector2, from: float, to: float, way: Vector2, fall: float, marks: Dictionary) -> void:
	var ab := b - a
	var inv: float = 1.0 / maxf(ab.length_squared(), 0.0001)
	var low := Vector2i(((a.min(b) - Vector2.ONE * 5.0 - origin) / CELL).ceil()).max(Vector2i.ZERO)
	var high := Vector2i(((a.max(b) + Vector2.ONE * 5.0 - origin) / CELL).floor()).min(size - Vector2i.ONE)
	for iz: int in range(low.y, high.y + 1):
		for ix: int in range(low.x, high.x + 1):
			var p := origin + Vector2(ix, iz) * CELL
			var t: float = clampf((p - a).dot(ab) * inv, 0.0, 1.0)
			var v := p - a - ab * t
			var past: float = maxf(v.length() - LEVEE, 0.0)
			var top: float = lerpf(from, to, t)
			var within: bool = v.dot(way) < 0.0
			var soft: float = top - past * (BEACH if within else RAMP)
			var at: int = iz * size.x + ix
			if soft <= heights[at] or _seen(p, a + ab * t, top, _all.cuts, null) <= 0.0:
				continue
			var mark: Vector2 = marks.get(at, Vector2(-INF, -INF))
			marks[at] = mark.max(Vector2(soft, soft if within else top - past * fall))


# 홀로 솟은 점 ---------------------------------------------------------------

## 삼각형으로 이어진 이웃 모두보다 LONE 넘게 솟은 격자점을 그만큼만 남기고 낮춘다. 얇은 날등이 격자와 비스듬하면 점이 띄엄띄엄 걸려
## 저마다 바늘로 선다. LONE이 남으므로 이 점에 닿은 면은 계속 걷지 못하고, 이웃이 새로 홀로 서지도 않아 한 번만 훑는다. T-18
func _trim() -> void:
	var pull := Pull.new()
	pull.near = _all
	pull.inner = true
	for iz: int in range(1, size.y - 1):
		for at: int in range(iz * size.x + 1, (iz + 1) * size.x - 1):
			var y: float = heights[at]
			if minf(y - heights[at - 1], y - heights[at + 1]) <= LONE:
				continue
			var to: float = _stoop(at)
			if to < y and not _written(origin + Vector2(at - iz * size.x, iz) * CELL, y, pull):
				heights[at] = to


## 격자점 at이 낮아질 수 있는 가장 낮은 높이. 홀로 솟지 않았으면 제 높이다. 대각선은 height()와 같은 규칙으로 고르고, 그 대각선이
## 바뀌는 높이까지는 내려가지 않는다.
func _stoop(at: int) -> float:
	var y: float = heights[at]
	var top: float = -INF  # 이어진 이웃 가운데 가장 높은 것
	var hold: float = -INF  # 칸의 대각선이 그대로인 가장 낮은 높이
	for side: int in [-1, 1]:
		for row: int in [-size.x, size.x]:
			var a: float = heights[at + side]
			var b: float = heights[at + row]
			var far: float = heights[at + side + row]
			var gap: float = absf(y - far) - absf(a - b)
			top = maxf(top, maxf(a, b))
			if gap < 0.0 or gap == 0.0 and (side < 0) == (row < 0):
				top = maxf(top, far)
			elif far < y:
				hold = maxf(hold, far + absf(a - b))
	return y if y - top <= LONE else minf(y, maxf(top + LONE - 0.01, hold + 0.01))


## 데이터가 높이를 적은 자리인가. 길, 벽 띠와 둘레 4 m(T-09), 깎이지 않은 마루다.
func _written(p: Vector2, y: float, pull: Pull) -> bool:
	_gather(p, pull)
	if pull.weight > 0.0 or pull.still <= 0.0:
		return true
	var crest: float = -INF  # 한 칸 안을 지나는 가장 높은 마루
	for i: int in _r_at.size():
		var t: float = clampf((p - _r_at[i]).dot(_r_way[i]), 0.0, 1.0)
		if p.distance_to(_r_at[i] + _r_ab[i] * t) < CELL:
			crest = maxf(crest, _r_form[i].x + _r_turn[i].x * t)
	return absf(crest - y) < 1.0


# 조회와 충돌 ----------------------------------------------------------------

## 충돌 면의 높이. bounds 밖은 같은 규칙으로 그 점만 계산한다.
func height(x: float, z: float) -> float:
	var gx: float = (x - origin.x) / cell
	var gz: float = (z - origin.y) / cell
	if gx < 0.0 or gz < 0.0 or gx > size.x - 1 or gz > size.y - 1:
		var p := Vector2(x, z)
		return _solve(_sift(_all, p, Rect2i(0, 0, 1, 1)), p)[0]
	var ix: int = mini(int(gx), size.x - 2)
	var iz: int = mini(int(gz), size.y - 2)
	var fx: float = gx - ix
	var fz: float = gz - iz
	var at: int = iz * size.x + ix
	var a: float = heights[at]
	var b: float = heights[at + 1]
	var c: float = heights[at + size.x]
	var d: float = heights[at + size.x + 1]
	if absf(a - d) <= absf(b - c):
		if fx >= fz:
			return a + (b - a) * fx + (d - b) * fz
		return a + (d - c) * fx + (c - a) * fz
	if fx + fz <= 1.0:
		return a + (b - a) * fx + (c - a) * fz
	return d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)


## 충돌 삼각형의 법선. height()와 같은 면이고, bounds 밖에서는 가장 가까운 칸의 면이다.
func normal(x: float, z: float) -> Vector3:
	var gx: float = (x - origin.x) / cell
	var gz: float = (z - origin.y) / cell
	var ix: int = clampi(int(gx), 0, size.x - 2)
	var iz: int = clampi(int(gz), 0, size.y - 2)
	var fx: float = gx - ix
	var fz: float = gz - iz
	var at: int = iz * size.x + ix
	var a: float = heights[at]
	var b: float = heights[at + 1]
	var c: float = heights[at + size.x]
	var d: float = heights[at + size.x + 1]
	var rise := Vector2(d - c, d - b)
	if absf(a - d) <= absf(b - c):
		rise = Vector2(b - a, d - b) if fx >= fz else Vector2(d - c, c - a)
	elif fx + fz <= 1.0:
		rise = Vector2(b - a, c - a)
	return Vector3(-rise.x, cell, -rise.y).normalized()


## open의 칸에서 상하좌우로 걸어서 이어지는 칸마다 state에 mark를 더한다. shut이 적힌 칸과, 두 삼각형 가운데 하나라도 tan이 most를
## 넘는 칸에서 멈춘다. state는 칸마다 하나로 서쪽에서 동쪽으로, 북쪽 줄부터 적고 open은 비워진다. 나누는 대각선은 height()와 같다.
func flood(state: PackedByteArray, open: PackedInt32Array, mark: int, shut: int, most: float) -> void:
	var wide: int = size.x - 1
	most *= cell
	while not open.is_empty():
		var i: int = open[-1]
		open.resize(open.size() - 1)
		if (state[i] & (mark | shut)) != 0:
			continue
		var at: int = i + floori(float(i) / wide)
		var a: float = heights[at]
		var b: float = heights[at + 1]
		var c: float = heights[at + size.x]
		var d: float = heights[at + size.x + 1]
		var one := Vector2(b - a, d - b)
		var two := Vector2(d - c, c - a)
		if absf(a - d) > absf(b - c):
			one = Vector2(b - a, c - a)
			two = Vector2(d - c, d - b)
		if one.length() > most or two.length() > most:
			continue
		state[i] |= mark
		for step: int in [-1, 1, -wide, wide]:
			var j: int = i + step
			if j >= 0 and j < state.size() and (absi(step) != 1 or absi(j % wide - i % wide) == 1):
				open.append(j)


## 이 자리를 폭 안에 둔 floor의 id. 겹치면 더 깊이 들어간 쪽이다.
## floor가 없고 벽의 발치나 꼭대기 띠면 벽 id, 어느 쪽도 아니면 "".
func floor_at(x: float, z: float) -> String:
	var p := Vector2(x, z)
	var pull := Pull.new()
	pull.near = _all
	pull.inner = true
	var found: String = ""
	var deepest: float = TOE
	var wall: String = ""
	for place: Place in _places:
		if not place.box.grow(place.wide).has_point(p):
			continue
		pull.clear()
		if place is Band:
			var band := place as Band
			_pull_band(p, band, band.locate(p), pull)
			if pull.deep >= TOE:
				wall = place.id
			continue
		if place is Pad:
			_pull_pad(p, place as Pad, pull)
		else:
			var strip := place as Strip
			_pull_steps(p, PackedInt32Array(range(strip.first, strip.last)), pull)
		if pull.deep >= deepest:
			deepest = pull.deep
			found = place.id
	return found if found != "" else wall


## 빈 조각에 48 m 구획별 물체를 붙인다. 좌표는 맵 좌표 그대로다. 표현은 만들지 않는다.
## 삼각면은 여러 스레드가 만들고, 물체는 부른 스레드가 순서대로 붙인다.
func build(piece: Node3D) -> void:
	var spots: Array[Vector2i] = []
	for iz: int in range(0, size.y - 1, CHUNK):
		for ix: int in range(0, size.x - 1, CHUNK):
			spots.append(Vector2i(ix, iz))
	var weave := func(n: int) -> PackedVector3Array:
		return _faces(spots[n], (spots[n] + Vector2i(CHUNK, CHUNK)).min(size - Vector2i.ONE))
	var soups := _each(spots.size(), weave)
	for n: int in spots.size():
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(soups[n])
		var holder := CollisionShape3D.new()
		holder.name = "shape"
		holder.shape = shape
		var body := StaticBody3D.new()
		body.name = "ground_%d_%d" % [spots[n].x, spots[n].y]
		body.collision_layer = 1
		body.collision_mask = 0
		body.add_child(holder)
		piece.add_child(body)


## 칸마다 높이차가 작은 대각선으로 나눈다. height()와 같은 규칙이어야 한다.
## 위에서 보아 시계 방향이 앞면이다. 이웃한 구획은 같은 격자점을 쓰므로 틈이 없다.
func _faces(from: Vector2i, to: Vector2i) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize((to.x - from.x) * (to.y - from.y) * 6)
	var n: int = 0
	for iz: int in range(from.y, to.y):
		var z0: float = origin.y + iz * cell
		var z1: float = origin.y + (iz + 1) * cell
		for ix: int in range(from.x, to.x):
			var x0: float = origin.x + ix * cell
			var x1: float = origin.x + (ix + 1) * cell
			var at: int = iz * size.x + ix
			var a := Vector3(x0, heights[at], z0)
			var b := Vector3(x1, heights[at + 1], z0)
			var c := Vector3(x0, heights[at + size.x], z1)
			var d := Vector3(x1, heights[at + size.x + 1], z1)
			out[n] = a
			out[n + 1] = b
			if absf(a.y - d.y) <= absf(b.y - c.y):
				out[n + 2] = d
				out[n + 3] = a
				out[n + 4] = d
				out[n + 5] = c
			else:
				out[n + 2] = c
				out[n + 3] = b
				out[n + 4] = d
				out[n + 5] = c
			n += 6
	return out
