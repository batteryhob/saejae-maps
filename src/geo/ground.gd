extends RefCounted
## 산을 세운 뒤 길로 깎은 높이 격자. 데이터만 읽고 장면, 표현, 진행 상태는 모른다.
## 형태마다의 근거와 제약은 docs/terrain.md의 T 번호에 있다.
##
## 맨산 = base_y와 능선들의 부드러운 최댓값. 데이터가 정한 산이다. 마루에 촘촘히 적은 톱니만 사면으로 내려가며 닳는다. T-12
## 산   = 맨산 - 물골과 바위 띠. 두 능선이 만나는 골바닥과 길 옆의 낮은 둑은 그대로 두어 새 통로를 내지 않는다
## 지면 = 산을 floor마다의 범위 [y - d, y + d - 물러난 몫]으로 자른 값. d는 계약서의 e * tan(사면)이다
## 걷는 어깨로 적은 사면은 산 쪽으로 SHOULDER쯤에서 끝나고 그 뒤로 산이 다시 선다. T-06
## 층이 다른 두 floor의 범위가 어긋나면 d의 비율로 잇는다.
## 침식은 깎기만 한다. 데이터대로 트인 시선은 그대로 트인다. 가린 시선은 마루나 두 길 사이의 코에 기대야 남는다.
## 길 옆 비탈의 중턱에만 기대면 물러난 자리에서 열릴 수 있다. 돋우는 곳은 둥글린 마루의 양옆뿐이다. T-11

const CELL := 1.5
const CHUNK := 32  # 충돌 구획 한 변의 칸 수. 48 m
const PLOT := 48  # 작업 하나가 맡는 구획 한 변의 칸 수. 72 m. 절반씩 쪼개며 능선과 floor를 추린다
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

const GRAIN := 6.0  # 물골과 바위 홈의 바닥을 둥글리는 정도. 너비가 격자 세 칸쯤이라 바닥이 점선으로 끊기지 않는다
const LEAN := 0.25  # 1 m 내려가는 동안 물골이 옆으로 비끼는 거리
const SIDE := 1.55  # 마루의 왼쪽과 오른쪽 사면이 서로 다른 물골을 갖게 무늬의 줄을 벌리는 폭
const RILL := 0.75  # 잔 물골이 큰 물골로 모이며 내려가는 거리. 큰 물골 간격의 배수다
const BLEND := 8.0  # 사면의 한 점이 마루의 어느 자리에 딸렸는지를 이 높이차 안의 조각들로 평균한다
const DEEP := 18.0  # 침식이 산을 낮추는 한계
const SINK := VALLEY + DEEP * 4.0  # 가장 높은 능선보다 이만큼 낮은 능선은 높이도 침식도 바꾸지 못한다
const BANK := 8.0  # 길 옆에서 이 높이까지의 둑은 조금만 깎는다
const BASE_REACH := 18.0  # 길이 침식을 붙드는 범위. e * tan(사면)으로 잰다
const SHEER := 1.0  # tan 45도. 이보다 완만한 산에는 사면을 비껴 파는 잔 물골이 없다
const STAND := 1.15  # tan 49도. 바위 띠의 단도, 길 옆 비탈에 파인 홈의 바닥도 이보다 눕지 않아 걷는 길이 되지 않는다
const LEDGE := 14.0  # 바위 띠의 평균 간격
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
const SEAM := 0.3  # 굽은 능선에서 이웃한 조각의 이음매를 둥글리는 높이차
const ROUND := 3.5  # 마루를 둥글리는 반경의 배수. 여기서 끊어도 어긋남이 1 mm에 못 미친다
const TOOTH := 10.0  # 마루의 톱니가 사면에서 닳는 높이의 한계. 이보다 크게 솟은 꼭지는 남는 만큼 지능선으로 이어진다
const WEAR := 12.0  # 마루에서 이만큼 멀어지면 톱니 밑의 갈비가 절반쯤 닳는다
const HUSH := 14.0  # 벽 띠에서 4 m 밖부터 침식이 온전해지기까지의 거리
const ROOM := {"trail": 3.2, "gully": 3.2, "stream": 3.6, "shelf": 1.5, "pad": 2.8}  # 비탈 밑이 물러나는 거리. 너른 자리는 1.4배까지 간다
const DISH := {"trail": 0.3, "gully": 0.42, "stream": 0.42, "shelf": 0.16}  # 길바닥의 낮은 줄이 적은 고도보다 낮은 깊이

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
var _r_beat := PackedVector4Array()  # [첫 점부터 여기까지 든 큰 물골의 수, 1 m에 드는 수, 잔골의 수, 1 m에 드는 수]. T-01
var _r_total := PackedFloat32Array()  # 능선의 길이. 아래 셋은 능선 하나 안에서 같다
var _r_lean := PackedFloat32Array()
var _r_lane := PackedFloat32Array()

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
var _parts: Array[PackedFloat32Array] = []
var _lock := Mutex.new()

static var _solved: Dictionary[int, PackedFloat32Array] = {}  # 데이터의 해시마다 풀어 둔 높이. 한 번 연 맵으로 돌아오면 산을 다시 세우지 않는다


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


## 구획 하나의 지면을 정할 수 있는 것들. 큰 구획의 목록을 작은 구획이 이어받아 다시 추린다.
class Near:
	var flanks: Dictionary[int, PackedInt32Array] = {}  # 능선마다 구획에 닿는 조각. 가장 높을 수 있는 능선은 자리를 평균할 조각까지 든다
	var peaks := PackedInt32Array()  # 그 가운데 높이를 정할 수 있는 조각. 능선이 끝날 때마다 -1 - 능선 번호로 끊는다
	var steps := PackedInt32Array()  # 길 선분
	var pads: Array[Pad] = []
	var bands: Array[Band] = []
	var quiet: Array[Band] = []  # 지면을 정하지는 않고 침식만 재우는 벽
	var cuts: Array[Band] = []  # 구획과 floor 사이를 가릴 수 있는 벽
	var least: float = 0.0  # 구획 안 어디서나 맨산은 least보다 높고, 능선은 most보다 낮다
	var most: float = 0.0
	var low: float = -INF
	var high: float = INF

	## 고도가 [from, to]이고 d가 rise보다 큰 floor가 지면을 바꿀 수 있는가.
	## y + d가 high를 넘고 y - d가 low에 못 미치면 어느 한계도 정하지 못한다. rise가 작으면 침식을 붙들 수 있어 남긴다.
	func matters(from: float, to: float, rise: float) -> bool:
		return rise < BASE_REACH + DEEP or from + rise < high or to - rise > low


## 작업 하나가 채우는 높이. 스레드마다 제 것만 쓴다.
class Sheet:
	var from := Vector2.ZERO
	var wide: int = 1  # 한 줄의 칸 수
	var cells := PackedFloat32Array()
	var pull := Pull.new()


## 한 점에 걸린 요구. 점마다 비워 다시 쓴다.
class Pull:
	var near: Near
	var inner: bool = false  # floor 안쪽만 알면 될 때 켠다
	var still: float = 1.0  # 벽 가까이에서 침식을 재우는 몫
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
	## BASE_REACH 밖에서는 천천히 놓는다. 한 번에 놓으면 길 옆의 둑이 턱으로 남고 그 뒤가 꺼진다.
	func spare(bare: float) -> float:
		var out: float = DEEP
		for n: int in ys.size():
			var bank: float = absf(bare - ys[n])
			var past: float = maxf(ds[n] - BASE_REACH, 0.0)
			out = minf(out, minf(bank, BANK) * 0.15 + maxf(bank - BANK, 0.0) * 0.5 + past * past / DEEP)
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


func setup(data: Dictionary) -> void:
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
	var key: int = data.hash()
	if not _solved.has(key):
		_compute()
		_solved[key] = heights
	heights = _solved[key].duplicate()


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
	var lane: float = float(hash(ridge["id"]) % 997)  # id만 따르므로 다른 능선을 넣거나 빼도 이 능선의 모양은 그대로다
	var slack := PackedFloat32Array([0.0])  # 제어점에서 0, 사이에서 1
	for i: int in pts.size() - 1:
		var a := Vector2(float(pts[i][0]), float(pts[i][2]))
		var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][2]))
		var count: int = maxi(1, ceili(a.distance_to(b) / RIDGE_STEP))  # trace()와 같은 나눗셈
		for k: int in range(1, count + 1):
			slack.append(sin(PI * k / count) * minf(1.0, count / 6.0))
	var spots := PackedVector2Array()
	var runs := PackedFloat32Array([0.0])  # 마루를 따라 온 거리
	var spans := PackedFloat32Array()  # 큰 물골의 간격. 능선 하나 안에서도 마루가 낮아져 사면이 짧은 자리일수록 촘촘하다. T-01
	var beats := PackedVector2Array([Vector2.ZERO])  # 여기까지 든 큰 물골과 잔골의 수. 사면과 마루의 무늬는 이 값으로 자리를 센다
	var forms := PackedVector4Array()
	var lefts := PackedFloat32Array()
	var rights := PackedFloat32Array()
	for n: int in rows.size():
		var row := rows[n]
		var a := rows[maxi(n - 1, 0)]
		var b := rows[mini(n + 1, rows.size() - 1)]
		var left := Vector2(b[2] - a[2], a[0] - b[0]).normalized()
		lefts.append(tan(deg_to_rad(row[4])))
		rights.append(tan(deg_to_rad(row[5])))
		# 길 가까운 마루는 시선과 하늘선을 정하므로 1 m 남짓만 파고, 길에서 멀고 높은 마루일수록 크게 흩뜨린다.
		# 틈은 물골이 시작하는 자리에 난다. 하늘선의 틈 밑으로 골이 이어져야 산줄기가 갈라진 것으로 읽힌다
		var at := Vector2(row[0], row[2])
		var high: float = row[1] - _base
		var gap: float = INF
		for place: Place in _places:
			gap = minf(gap, place.away(at) - place.wide)
		var loose: float = clampf((high - 60.0) * 0.08, 0.0, 10.0) * clampf((gap - 20.0) / 40.0, 0.0, 1.0)
		loose *= slack[n] * _gain
		var sway: float = 0.6 * loose * _waves.get_noise_2d(row[3] / 60.0, lane + 40.0)
		loose += clampf((high - 40.0) * 0.025, 0.0, 1.0) * slack[n] * _gain
		spots.append(at + left * sway)
		spans.append(clampf(high * 0.5, 20.0, 56.0))
		if n > 0:
			var step: float = spots[n - 1].distance_to(spots[n])
			runs.append(runs[n - 1] + step)
			beats.append(beats[n - 1] + _pace((spans[n - 1] + spans[n]) * 0.5) * step)
		# 비낀 쪽 사면이 데이터보다 솟지 않게 비낀 만큼 함께 낮춘다
		var sink: float = absf(sway) * (lefts[n] if sway > 0.0 else rights[n])
		# 둥근 정수리와 칼날 마루가 번갈아 나온다. 둥근 마루만 이어지면 능선이 걷는 길이 되므로 반 가까이는 좁게 둔다. T-11
		var blunt: float = clampf(high * 0.02, 0.0, 2.0)
		blunt *= smoothstep(-0.1, 0.5, _waves.get_noise_2d(row[3] / 75.0, lane + 120.0))
		var steep: float = (lefts[n] + rights[n]) * 0.5
		# 격자점은 마루에서 1 m까지 비껴 놓인다. 가파른 마루는 그만큼 낮게 잡혀 톱니가 서므로 걷지 못하는 한도까지 더 둥글린다
		var tip: float = maxf(1.5 + blunt, steep * 1.1)
		forms.append(Vector4(
			row[1] - sink - loose * _saddle(beats[n].x, lane, spans[n]),
			steep, (lefts[n] - rights[n]) * 0.5, maxf(tip * minf(_gain, 1.0), 0.01)))
	var ribs := _teeth(rows, lefts, rights, lane)
	# 지능선은 주능선이 낮아지는 쪽으로 비껴 내려온다
	var lean: float = -LEAN if forms[0].x > forms[-1].x else LEAN
	var pieces := PackedInt32Array()
	for n: int in rows.size():
		var m: int = mini(n + 1, rows.size() - 1)
		if m > n:
			pieces.append(_r_at.size())
		var ab := spots[m] - spots[n]
		var form := forms[n]
		var next := forms[m]
		var sharp: float = maxf(maxf(lefts[n], rights[n]), maxf(lefts[m], rights[m]))
		var gentle: float = minf(minf(lefts[n], rights[n]), minf(lefts[m], rights[m]))
		# 능선을 따라가면 마루가 오르내리고, 바뀌는 사면각이 사면의 길이만큼 곱해진다
		var reach: float = maxf(maxf(form.x, next.x) - _base, 0.0) / maxf(gentle, 0.05)
		var turn: float = maxf(absf(lefts[m] - lefts[n]), absf(rights[m] - rights[n]))
		var drift: float = (absf(next.x - form.x) + reach * turn) / maxf(ab.length(), 0.01)
		var soft: float = maxf(form.w, next.w)
		_r_at.append(spots[n])
		_r_ab.append(ab)
		_r_way.append(ab / maxf(ab.length_squared(), 0.0001))
		_r_left.append(Vector2(ab.y, -ab.x).normalized())
		_r_form.append(form)
		_r_turn.append(next - form)
		var more := ribs[m] - ribs[n]
		_r_rib.append(Vector4(ribs[n].x, ribs[n].y, more.x, more.y))
		_r_steep.append(Vector2(sharp, drift).length())
		_r_knee.append(minf(form.x, next.x) - soft * ROUND * sharp)
		_r_swell.append(soft * 0.28 * sharp)
		_r_run.append(runs[n])
		_r_long.append(ab.length())
		var pace := _pace((spans[n] + spans[m]) * 0.5)
		_r_beat.append(Vector4(beats[n].x, pace.x, beats[n].y, pace.y))
		_r_total.append(runs[-1])
		_r_lean.append(lean)
		_r_lane.append(lane)
	_all.flanks[key] = pieces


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


func _compute() -> void:
	var across: int = ceili(float(size.x) / PLOT)
	_parts.resize(across * ceili(float(size.y) / PLOT))
	var task: int = WorkerThreadPool.add_group_task(_compute_plot, _parts.size(), -1, true, "ground")
	WorkerThreadPool.wait_for_group_task_completion(task)
	heights = PackedFloat32Array()
	for iz: int in size.y:
		var row: int = iz % PLOT
		for n: int in across:
			var wide: int = mini(PLOT, size.x - n * PLOT)
			var part := _parts[floori(float(iz) / PLOT) * across + n]
			heights.append_array(part.slice(row * wide, (row + 1) * wide))
	_parts.clear()


## 작업자 스레드에서 돈다. 공용 배열은 읽기만 하고 결과는 제 칸에만 넣는다.
func _compute_plot(n: int) -> void:
	var across: int = ceili(float(size.x) / PLOT)
	var at := Vector2i(n % across, floori(float(n) / across)) * PLOT
	var part := _solve(origin + Vector2(at) * CELL, (size - at).min(Vector2i(PLOT, PLOT)))
	_lock.lock()
	_parts[n] = part
	_lock.unlock()


## from에서 CELL 간격으로 count만큼의 높이.
func _solve(from: Vector2, count: Vector2i) -> PackedFloat32Array:
	var sheet := Sheet.new()
	sheet.from = from
	sheet.wide = count.x
	sheet.cells.resize(count.x * count.y)
	_fill(sheet, _all, Vector2i.ZERO, count)
	return sheet.cells


## 구획을 절반씩 쪼개며 목록을 추리고, 가장 작은 구획에서 점마다 높이를 낸다.
## 점마다 도는 목록이 짧을수록 빨라지고 결과는 같다.
func _fill(sheet: Sheet, wide: Near, at: Vector2i, count: Vector2i) -> void:
	var near := Near.new()
	var span := Vector2(count - Vector2i.ONE) * CELL
	var mid := sheet.from + Vector2(at) * CELL + span * 0.5
	var reach: float = span.length() * 0.5 + 0.01  # 반올림 여유
	_sift_peaks(wide, near, mid, reach)
	_sift_floors(wide, near, mid, reach)
	var most: int = maxi(count.x, count.y)
	if most > BLOCK:
		var side: int = BLOCK
		while side * 2 < most:
			side *= 2
		for top: int in range(0, count.y, side):
			for left: int in range(0, count.x, side):
				var shift := Vector2i(left, top)
				_fill(sheet, near, at + shift, (count - shift).min(Vector2i(side, side)))
		return
	sheet.pull.near = near
	for iz: int in range(at.y, at.y + count.y):
		for ix: int in range(at.x, at.x + count.x):
			sheet.cells[iz * sheet.wide + ix] = _level(sheet.from + Vector2(ix, iz) * CELL, sheet.pull)


func _level(p: Vector2, pull: Pull) -> float:
	var near := pull.near
	pull.clear()
	pull.still = minf(_gain, 1.0)
	for band: Band in near.quiet:
		pull.still = minf(pull.still, band.hush(band.locate(p)))
	for band: Band in near.bands:
		var spot := band.locate(p)
		pull.still = minf(pull.still, band.hush(spot))
		_pull_band(p, band, spot, pull)
	for pad: Pad in near.pads:
		_pull_pad(p, pad, pull)
	_pull_steps(p, near.steps, pull)
	if pull.weight > 0.0:
		return pull.sum / pull.weight

	var rock := _mountain(p, near.peaks)
	var bare: float = rock.x
	var lead: float = rock.y - rock.z  # 가장 높은 능선이 둘째 능선보다 높은 만큼. 골바닥에서 0이다
	var lid: float = minf(pull.cap, bare)
	# 더 낮은 비탈이나 산에 이미 덮인 면은 얼마나 깎이든 지면을 바꾸지 못한다
	var faced: bool = pull.brow - LOSS - CORNER < lid
	var shown: bool = lead > VALLEY and bare - DEEP - RIM < pull.cap
	var cut: float = 0.0
	var flute: float = 0.0
	var way := Vector2.ZERO  # 산비탈이 내려가는 쪽
	var rest: float = 0.0  # 산비탈이 여기서 마루까지 더 오르는 높이
	if pull.still > 0.0 and lead > 0.0 and (faced or shown):
		var vein := _erode(p, near.flanks[int(rock.w)], rock.y, shown)
		var sure: float = minf(lead / VALLEY, 1.0)
		way = Vector2(vein.z, vein.w)
		rest = way.length() * sure
		way = way.normalized()
		flute = vein.y * sure
		if shown:
			cut = minf(vein.x, minf((lead - VALLEY) * 0.25, pull.spare(bare))) * pull.still
	var plain: float = PLAIN * clampf(1.0 - (bare - _base) / VALLEY, 0.0, 1.0)
	var losses := PackedVector2Array()
	for n: int in pull.ys.size():
		var loss := Vector2(0.0, bare)
		var face := pull.faces[n]
		var top: float = pull.ys[n] + pull.ups[n]
		if faced and face.z > 0.0 and pull.still > 0.0 and top - LOSS - CORNER < lid:
			var climb: float = -way.dot(pull.aways[n])  # 비탈 뒤로 산이 곧게 더 오르면 1, 산등을 가로질러 팠으면 0, 산등 너머로 낮아지면 -1
			# 산비탈과 길 옆 비탈이 같은 쪽으로 내려갈 때만 산의 물골이 이어진다
			var along: float = maxf(climb, 0.0)
			loss.x = _recess(p, pull, n, flute * along * along)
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
		if near.matters(band.low, band.high, band_rises[n]):
			near.bands.append(band)
			hull = hull.merge(band.box)
		elif band.away(mid) - reach < band.wide + HUSH + 4.0:
			near.quiet.append(band)
	for band: Band in wide.quiet:
		if band.away(mid) - reach < band.wide + HUSH + 4.0:
			near.quiet.append(band)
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


## 능선 하나의 사면에서 [덜어 내는 높이, 물골이면 1이고 지능선의 등이면 0, 내려가는 방향 x, z]. 방향의 길이는 마루까지 더 오르는 높이다.
## 덜어 내는 높이는 마루에서 0으로 시작해 내려갈수록 깊어진다. 산이 지면에 드러나는 자리(shown)에서만 구한다. T-01
## 물골은 사면을 거의 곧게 내려가므로 적은 경사가 크게 눕지 않는다. 40도보다 완만하게 적은 능선은 걷는 둔덕이라 깎지 않는다.
## 마루의 어느 자리에 딸린 사면인지는 가까운 조각들의 평균으로 정한다. 조각마다 따로 정하면 8 m마다 줄무늬가 선다.
func _erode(p: Vector2, pieces: PackedInt32Array, top: float, shown: bool) -> Vector4:
	var head: int = pieces[0]
	var total: float = _r_total[head]
	var spots := Vector4.ZERO  # 가중치, 마루 위의 자리, 자리의 제곱, 마루까지의 거리
	var beats := Vector4.ZERO  # 마루의 그 자리에서 _r_beat를 읽은 값
	var tilts := Vector4.ZERO  # 왼쪽이면 1이고 오른쪽이면 -1, 사면의 tan, 내려가는 방향 x, z
	var cut: float = 0.0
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
		var w: float = 1.0 - (top - form.x + gap * steep + _worn(_r_rib[i], t, aside, gap)) / BLEND
		if w <= 0.0:
			continue
		w *= w
		var at: float = _r_run[i] + _r_long[i] * along  # 선분을 벗어나도 그 직선 위의 자리로 세어 이웃과 이어진다
		var past: float = maxf(at - total, minf(at, 0.0))
		at -= past * (1.0 - 12.0 / maxf(gap, 12.0))  # 능선 끝을 돌 때는 방향만 따른다. 거리를 따르면 코 앞에 가로 단이 선다
		var beat := _r_beat[i]
		var on: float = at - _r_run[i]
		beats += Vector4(beat.x + on * beat.y, beat.y, beat.z + on * beat.w, beat.w) * w
		spots += Vector4(1.0, at, at * at, gap) * w
		tilts += Vector4(side, steep, v.x / gap, v.y / gap) * w
		cut += minf(maxf(form.x - _base, 0.0) * 0.12, 12.0) * w
	if spots.x <= 0.0:
		return Vector4.ZERO
	beats /= spots.x
	tilts /= spots.x
	cut /= spots.x
	spots /= spots.x
	var far: float = spots.w
	var fall: float = tilts.y
	# 굽은 능선 안쪽에서 멀리 떨어진 두 자리가 함께 잡히면 평균한 자리에 뜻이 없다. 그만큼 침식을 줄인다
	var spread: float = (spots.z - spots.y * spots.y) / 400.0
	var sense: float = 1.0 / (1.0 + spread * spread)
	var span: float = 1.0 / beats.y
	var blunt: float = _blunt(span)
	var lane: float = _r_lane[head] + tilts.x * SIDE + far / 240.0
	var down: float = far * _r_lean[head]
	var seat: float = beats.x + down * beats.y
	var across: float = _bend(seat, far, lane)
	var trunk: float = _waves.get_noise_2d(across, lane)  # 0이 큰 물골의 바닥이다
	var hollow: float = _hollow(trunk, blunt)
	var bent: float = (across - seat) * span  # 큰 물골이 휜 거리. 잔골도 함께 휜다
	var rill: float = _gully(beats.z + (down + bent) * beats.w, lane + 20.0, _blunt(1.0 / beats.w))
	var flute: float = (1.0 - (1.0 - hollow) * (1.0 - 0.7 * rill)) * sense * minf(far / 10.0, 1.0)
	var out: float = 0.0
	var bold: float = sense * clampf((fall - 0.85) / 0.35, 0.0, 1.0)
	cut *= _gain * bold
	if shown and cut > 0.0:
		var reach: float = far + cut * 1.6
		var grown: float = cut * far / reach
		# 지능선을 다시 나누는 잔골은 낮은 산에서도 음영이 지게 큰 물골의 절반 넘게 파고, 높은 산에서는 3.6 m에서 멈춘다
		out = hollow * grown + rill * minf(grown * 0.6, 3.6)
		# 바위 띠와 비껴 모이는 잔 물골은 둘 다 사면을 눕힌다. 겹치면 걷는 칸이 부스러기처럼 흩어지므로 자리를 나눈다
		var band: float = _patch(p) * minf((fall - STAND) * 10.0, 1.0) if fall > STAND else 0.0
		# 잔 물골은 지능선의 어깨에서 시작해 내려갈수록 큰 물골로 모인다. 등에서는 사면을 가로지르는 단이 되므로 파지 않는다.
		# 모이는 각을 더 좁히면 잔골의 너비가 격자 한두 칸이 되어 큰 물골의 바닥을 따라 지퍼처럼 끊긴다
		var feed: float = clampf((0.5 - absf(trunk)) * 4.0, 0.0, 1.0) * (1.0 - band)
		if feed > 0.0 and fall > SHEER:
			var bend: float = sqrt(trunk * trunk + blunt * blunt) * span * 0.025
			feed *= _gully(far / (span * RILL) + bend, lane + across * 0.9 + 50.0, _blunt(span * RILL))
			# 잔골 안에서는 합쳐져 얕다. 두 골의 아래쪽 둑이 겹치면 사면이 40도 밑으로 누워 걷는 칸이 점점이 생긴다
			out += feed * (1.0 - 0.6 * rill) * minf(grown * 0.35, (fall - SHEER) * span * 0.1)
		# 바위 띠는 등과 코에 드러나고 물골에서는 묻힌다
		out = minf(out + _ledge(p, top - out, fall, band) * (1.0 - 0.7 * hollow), DEEP)
	var way := Vector2(tilts.z, tilts.w).normalized() * maxf(far * fall * bold, 0.001)
	return Vector4(out, flute, way.x, way.y)


## 큰 물골의 간격이 span일 때 마루 1 m에 드는 큰 물골과 잔골의 수. 잔골의 간격은 14 m보다 좁아지지 않는다.
static func _pace(span: float) -> Vector2:
	return Vector2(1.0 / span, 1.0 / maxf(span / 2.6, 14.0))


## 이웃한 물골이 나란한 빗살이 되지 않게 저마다 다르게 휘며 내려가다 만나거나 갈라진다. at은 큰 물골의 수로 센 마루의 자리다.
func _bend(at: float, far: float, lane: float) -> float:
	return at + 0.12 * _waves.get_noise_2d(far / 75.0, lane + at * 0.6 + 300.0)


## 마루의 이 자리에서 갈라지는 물골의 깊이 0~1. 한쪽 사면의 골머리에서는 얕고 두 사면의 골머리가 등을 맞대면 깊다. T-02
func _saddle(at: float, lane: float, span: float) -> float:
	var heads := Vector2.ZERO
	for n: int in 2:
		var row: float = lane + SIDE * (1.0 - 2.0 * n)
		heads[n] = _gully(_bend(at, 0.0, row), row, _blunt(span))
	return 0.6 * maxf(heads.x, heads.y) + 0.4 * minf(heads.x, heads.y)


func _gully(x: float, lane: float, blunt: float) -> float:
	return _hollow(_waves.get_noise_2d(x, lane), blunt)


## 노이즈 한 칸이 unit m일 때 물골 바닥에 줄 둥글림.
static func _blunt(unit: float) -> float:
	return clampf(GRAIN / unit, 0.08, 0.4)


## 0은 지능선의 등, 1은 그 사이 물골의 바닥. 등은 둥글고, 바닥은 blunt가 작을수록 V자로 꺾인다.
static func _hollow(n: float, blunt: float) -> float:
	return pow(maxf(0.0, 1.0 - (sqrt(n * n + blunt * blunt) - blunt) / 0.55), 1.3)


## 바위 띠. 넓은 비탈 둘에 짧은 벼랑 하나가 이어지고 고도를 따라 이웃한 지능선과 골을 가로지른다. T-03
## 간격이 고르지 않고 band가 0인 자리에서 끊긴다. 비탈은 STAND보다 눕지 않고, 벼랑은 격자 두 칸 가까이에 걸쳐 선다.
func _ledge(p: Vector2, y: float, fall: float, band: float) -> float:
	var soft: float = clampf((1.0 - STAND / maxf(fall, 0.01)) * 0.67, 0.0, 0.4) * band
	if soft <= 0.0:
		return 0.0
	var u: float = (y + p.x * 0.09 - p.y * 0.06) / LEDGE + 0.8 * _waves.get_noise_2d(p.x / 60.0, p.y / 60.0 + y / 70.0)
	u -= floorf(u)
	return LEDGE * soft * minf(u, (1.0 - u) * 2.0)


## 바위 띠가 드러나는 정도. 맵의 절반쯤에 90 m 안팎의 덩어리로 있다.
func _patch(p: Vector2) -> float:
	return clampf(_waves.get_noise_2d(p.x / 90.0 + 31.0, p.y / 90.0) * 2.0, 0.0, 1.0)


# 길 옆 비탈 ----------------------------------------------------------------

## n번째 막힌 비탈이 덜어 내려는 높이. 바위 코는 길 가까이 나오고 그 사이는 room까지 물러난다. T-05
## 발치는 걷는 너덜에서 걷지 못하는 비탈을 거쳐 벽으로 선다. 한 번에 꺾으면 격자가 바닥과 벽의 경계를 톱니로 자른다.
## 산의 물골(flute)은 비탈을 따라 내려와 어귀에서 가장 넓게 벌어지고, 등에만 바위 띠가 선다. 물골 바닥도 STAND보다 눕지 않는다. T-10
## 넓은 무늬는 p의 자리만 따른다. 가장 가까운 길의 점을 따르면 굽은 길 안쪽에서 그 점이 건너뛸 때 벼랑이 끊긴다.
## 좁은 홈만 비탈의 밑동을 따라 곧게 세운다. p의 자리를 따르면 길과 나란히 누운 홈이 걷는 턱과 도랑이 된다. T-13
func _recess(p: Vector2, pull: Pull, n: int, flute: float) -> float:
	var face := pull.faces[n]
	var out: float = face.x
	var fall: float = face.y
	var side: float = face.w  # 길 양쪽의 무늬를 서로 다르게 한다
	if out <= 0.0:
		return 0.0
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
		var wall: float = up * SKIRT + (fall - SKIRT) * up * up / (up + 0.8)
		# 홈의 바닥은 STAND로 오르다가 SLOT만큼 깊어지면 앞면과 나란히 선다. 가파른 벽일수록 빨리 깊어진다
		var slot: float = minf(wall, maxf(up * STAND, (up - SLOT * (1.0 + flute)) * fall))
		# 앞면은 넓고 그 사이의 홈은 좁다. 밑동에서 조금만 비끼게 해 자로 그은 줄이 되지 않게 한다
		var cleft: float = 0.0
		if pull.opens[n] > 0.0:
			var root := (p - pull.aways[n] * out * 0.88) / CLEFT
			cleft = smoothstep(0.45, 0.95, _gully(root.x + side, root.y - 60.0, 0.1))
			cleft *= pull.opens[n] * (1.0 - 0.6 * minf(bay / 2.5, 1.0))  # 너덜이 쌓인 자리에서는 얕다
			# 홈마다 머리의 높이가 다르다. 절반쯤은 30 m가 되기 전에 가파르게 막히고 몇 줄만 높은 벽의 윗선까지 간다
			var tall: float = clampf(0.5 + _waves.get_noise_2d(root.x * 0.4 + side, root.y * 0.4 + 90.0), 0.0, 1.0)
			tall = 8.0 + 80.0 * tall * tall
			cleft *= clampf((tall - rise - slot) / (tall * 0.4), 0.0, 1.0)
		var share: float = maxf(maxf(flute, cleft * 0.95), maxf(wide * 0.3, nook * 0.45))
		rise += lerpf(wall, slot, share)
		var steep: float = lerpf(fall, STAND, share) * 0.9
		if steep > STAND:
			var y: float = pull.ys[n] + pull.ups[n] - out * fall
			rise -= _ledge(p, y + rise, steep, _patch(p)) * minf(up / 6.0, 1.0)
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


# 조회와 충돌 ----------------------------------------------------------------

## 충돌 면의 높이. bounds 밖은 같은 규칙으로 그 점만 계산한다.
func height(x: float, z: float) -> float:
	var gx: float = (x - origin.x) / cell
	var gz: float = (z - origin.y) / cell
	if gx < 0.0 or gz < 0.0 or gx > size.x - 1 or gz > size.y - 1:
		return _solve(Vector2(x, z), Vector2i.ONE)[0]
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
	var soups: Array[PackedVector3Array] = []
	soups.resize(spots.size())
	var weave := func(n: int) -> void:
		var faces := _faces(spots[n], (spots[n] + Vector2i(CHUNK, CHUNK)).min(size - Vector2i.ONE))
		_lock.lock()
		soups[n] = faces
		_lock.unlock()
	WorkerThreadPool.wait_for_group_task_completion(
			WorkerThreadPool.add_group_task(weave, spots.size(), -1, true, "ground"))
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
