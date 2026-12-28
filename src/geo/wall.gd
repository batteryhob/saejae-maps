extends RefCounted
## 등반벽 하나의 충돌면. 입력은 docs/contracts.md 4절 `walls`의 한 행이고, 모양의 근거와 한계는 docs/rock.md에 있다.
##
## 모양은 벽 좌표 (u, y, depth)에서 짓고 _world()로만 맵 좌표에 옮긴다. u는 line을 따라간 길이, y는 절대 고도,
## depth는 line에서 바깥으로 나온 거리다. u가 0보다 작거나 벽 길이보다 큰 곳은 바위 쪽으로 꺾어 양 끝을 막은 옆면이다.
##
## 벽은 이어진 한 장이다. 세로줄마다 제 높이에 점을 놓고 이웃한 두 줄을 지퍼처럼 잇는다. 돌출부의 턱과 뿌리도 같은
## 장의 점이라 겹친 껍데기도, 묻은 가장자리도, 이음매도 없다. 삼각형마다 한 변이 세로줄 위에 있으므로 줄에서
## 기울기를 묶으면 모든 면이 처마와 비탈의 한계를 지킨다.
##
## 모양을 가르는 모서리는 그물의 변이다. 등줄기의 마루와 비탈의 끝선, 층과 절리가 줄을 지나는 자리마다 이름 붙인 점을 두고,
## 이웃한 줄의 같은 선끼리 잇는다. 그래서 비스듬한 선이 세로 조각으로 부서지지 않고, 그 사이는 넓은 면으로 남는다.
##
## depth = 절리와 층으로 어긋난 면 + 등줄기(능각, 돌출부의 뿌리, 버팀벽, 꼭대기의 머리) + 잔등 - 골 + 완만한 물결. 꼭대기에서는
## 둥글게 물러난다. 돌출부와 젖은 면은 데이터의 자리를 지키고 나머지는 그 사이의 빈 벽을 채운다. ways는 검사용이므로 읽지 않는다.
## 보이기 위한 면은 따로 만들지 않는다.

const RETURN := 9.0  # 양 끝을 바위 쪽으로 꺾는 길이
# 선 뒤로 꼭대기 덮개의 줄을 두는 거리. 옆면도 같은 자리에서 나눈다. 벼랑 끝의 비탈은 첫 줄에서 꼭대기 고도에 닿는다.
# 앞의 셋은 0.1 m 눈금에서 비켜 둔다. 눈금마다 쏘는 검사 광선이 두 면이 맞닿은 모서리를 따라가면 어느 면에도 맞지 않은 것으로 나온다.
const CAP: Array[float] = [2.15, 5.35, 7.25, 8.0, RETURN]
const CAP_LIFT := 0.03  # 덮개를 같은 고도의 지면보다 띄우는 높이. 겹친 두 면이 번갈아 보이지 않는다
const CAP_DROP := 0.4  # 덮개의 마지막 줄을 지면 아래로 내리는 깊이
const HEM := Vector2(1.0, 0.8)  # 덮개 끝에서 지면 속으로 더 묻는 (거리, 깊이). 지면이 꼭대기보다 낮아도 턱 대신 비탈이 남는다
const FOOTING := 2.0  # 발치 아래로 묻는 깊이
const BEVEL := 0.7  # 옆면으로 꺾는 모서리를 양쪽에서 깎는 폭
const LINE_GAP := 2.2  # 세로줄의 간격. 면 하나가 몸보다 커서 큰 등이 잔 면으로 부서지지 않고, 손발은 두세 면에 걸린다
const SPOT_GAP := 4.0  # 줄에서 모서리가 지나지 않는 사이가 이보다 길면 나눈다
const LEAN_OUT := 0.3  # 1 m 오르는 동안 벽이 내미는 거리의 한계. 수직에서 17°
const UNDERCUT := 0.44  # 돌출부 밑면의 같은 한계. 24°라 벽보다 깊은 그늘이 지고, 위를 볼 때 돌출부만 도드라진다
const LEAN_BACK := 0.6  # 1 m 오르는 동안 물러나는 거리의 한계. 수평에서 59°라 붙을 수는 있어도 쉴 수는 없다
const DEEPEST := -1.9  # 선 안쪽으로 들어가는 한계. 발치의 땅은 선 뒤 2.9 m까지 평평하고, 단면을 재는 검사는 2 m까지 본다
const FURTHEST := 5.4  # 등줄기가 나오는 한계
const BRINK := 3.0  # 꼭대기에서 선 밖으로 나오는 한계. 벼랑 끝이 위에서 볼 때 곧은 선으로 남지 않는다
const BOSS := 2.0  # 등이 없는 마른 꼭대기에 내미는 머리의 한계
const SLIP := Vector2(0.3, 2.2)  # 벼랑 끝이 그 아래의 벽면보다 물러나는 거리의 최소와 최대. 자리마다 달라 머리의 둥근 정도가 갈린다
const ROLL := 8.0  # 벼랑 끝에서 이만큼 내려가면 도로 나오는 기울기가 0.45에서 절반쯤으로 준다. 낮은 벽에서는 함께 줄인다
const WORN := Vector2(0.4, 1.0)  # 벼랑 끝이 꼭대기 고도보다 낮은 높이의 최소와 최대. 턱에 선 가슴(1.25 m)에서 안쪽이 트여 있다
const SLOPE := 0.6  # 벼랑 끝에서 안쪽으로 1 m 가는 동안 오르는 높이의 한계. 31°
const STEEP := 0.7  # 벼랑 끝이 옆으로도 기운 자리에서 두 기울기를 합친 한계. 35°라 발이 서는 40°까지 여유가 남는다
const WING := 6.5  # 벽 끝이 선의 연장 쪽으로 벌어지는 한계
const HEADROOM := 3.2  # 돌출부 윗면에서 벽을 고르게 비우는 높이
const GLANCE := 24.0  # 쉬는 턱에서 위쪽 돌출부까지 시선을 비우는 거리. 계약서가 정한 쉬는 간격 22 m보다 조금 길다
const RINGS: Array[float] = [0.4, 0.72, 1.0]  # 돌출부의 뿌리를 가로로 두르는 선. 뿌리 길이에서 내려간 비율
const FAINT := 0.2  # 이보다 얕은 줄기는 모서리를 따로 두지 않는다
const WET := 1.6  # 젖은 면이 패이는 깊이
const ROW := 2.0  # 젖은 면의 좌우 끝을 적어 두는 띠의 높이
const BODY := 0.35  # 플레이어 캡슐의 반지름
const BIN := 3.0  # point()가 삼각형을 찾는 칸의 크기

# 세로줄에 놓은 점의 이름. 이웃한 두 줄은 이름이 같은 점끼리 맞댄다. 돌출부마다 열 개씩 쓰고 뜻은 아래 순서다.
# 줄기는 NODE부터 하나에 64마디, 마디마다 여덟 개다. 앞의 하나는 마디, 뒤의 넷은 마디 사이에서 줄을 건너는 네 모서리다.
# 금은 음수이고 무리마다 SEAM개다. 절리가 앞 무리다.
const LIP := 0  # 턱
const BACK := 1  # 윗면의 안쪽 끝
const BROW := 2  # 곧은 이마의 아래
const RING := 3  # RINGS의 차례로 셋
const SIDE := 6  # 뿌리의 왼쪽과 오른쪽 옆선
const HEAD := 8  # 머리 위를 비운 끝
const DOME := 480  # 벼랑 끝의 둥근 머리를 두르는 두 선과 그 아래의 목
const VIEW := 500
const NODE := 1000
const SEAM := 400

# 벽을 타고 내리는 등이나 골 한 줄기. 가로로 자르면 사다리꼴이고, 네 모서리는 마디마다 세로줄 위에 놓인다. 마디 사이는 곧다.
class Spur:
	var home := 0.0  # 마디의 고도를 재는 u
	var dip := 0.0  # 오른쪽으로 1 m 가는 동안 마디가 내려가는 높이. 어깨와 처마가 비탈을 비스듬히 지난다
	var level := PackedFloat64Array()  # home에서 잰 마디의 고도. 위에서 아래로
	var depth := PackedFloat64Array()
	var rails: Array[Vector4i] = []  # 왼쪽 끝, 이마의 왼쪽과 오른쪽, 오른쪽 끝이 놓인 세로줄
	var far_left := PackedFloat64Array()  # rails의 u
	var left := PackedFloat64Array()
	var right := PackedFloat64Array()
	var far_right := PackedFloat64Array()
	var side := 1.0  # 골은 -1
	var given := false  # 데이터의 능각. 돌출부 곁에서도 제 깊이를 지킨다
	var fine := false  # 큰 등 사이와 위에 놓이는 잔등
	var tag := 0  # _spurs의 순번
	var from := INF  # 줄기가 덮는 u의 범위
	var to := -INF

	func add(us: Array[float], y: float, out: float, edge: Vector4i) -> void:
		level.append(y)
		depth.append(out)
		rails.append(edge)
		far_left.append(us[edge.x])
		left.append(us[edge.y])
		right.append(us[edge.z])
		far_right.append(us[edge.w])
		from = minf(from, us[edge.x])
		to = maxf(to, us[edge.w])

	# u가 줄기 밖으로 떨어진 거리. 안이면 음수다.
	func away(u: float) -> float:
		return maxf(from - u, u - to)

	# 마디 i를 지나는 선 위, u에서 나온 거리
	func node(i: int, u: float) -> float:
		return _across(u, depth[i], far_left[i], left[i], right[i], far_right[i])

	# (u, y)에서 나온 거리. 골은 음수다. 세로줄 위에서는 미리 추린 Track이 대신한다.
	func rise(u: float, y: float) -> float:
		if u <= from or u >= to:
			return 0.0
		y += dip * (u - home)
		if y >= level[0] or y <= level[-1]:
			return 0.0
		var i := 0
		while y < level[i + 1]:
			i += 1
		var j := i + 1
		var t := (level[i] - y) / (level[i] - level[j])
		return side * _across(u, lerpf(depth[i], depth[j], t), lerpf(far_left[i], far_left[j], t), lerpf(left[i], left[j], t),
				lerpf(right[i], right[j], t), lerpf(far_right[i], far_right[j], t))

	static func _across(u: float, out: float, l: float, a: float, b: float, r: float) -> float:
		if u <= l or u >= r:
			return 0.0
		if u < a:
			return out * (u - l) / (a - l)
		if u > b:
			return out * (r - u) / (r - b)
		return out

# 세로줄 하나에서 본 줄기. 마디와, 마디 사이에서 모서리가 이 줄을 건너는 자리를 위에서 아래로 적는다. 그 사이는 곧다.
class Track:
	var spur: Spur
	var y := PackedFloat64Array()
	var out := PackedFloat64Array()  # 골도 양수로 적는다
	var name := PackedInt32Array()

	func add(at: float, depth: float, tag: int) -> void:
		y.append(at)
		out.append(depth)
		name.append(tag)

	func rise(at: float) -> float:
		if y.is_empty() or at >= y[0] or at <= y[-1]:
			return 0.0
		var i := 1
		while at < y[i]:
			i += 1
		return lerpf(out[i], out[i - 1], (at - y[i]) / (y[i - 1] - y[i]))

# 벽에서 자란 고깔(cone)이나 부채(fan). 값의 뜻은 relief 행과 같다.
class Perch:
	var id: String
	var u: float
	var y: float
	var out: float
	var half: float
	var root: float
	var reach: float  # 벽면에서 잰 반폭. half에서 벽까지 얇아지는 옆자락을 더했다
	var wide: float  # 뿌리 끝까지 셈한 반폭
	var pitch: float  # 윗면이 벽 쪽으로 1 m 가는 동안 오르는 높이. 17~21°
	var crown: float  # 윗면이 가운데 줄에서 양옆으로 1 m 가는 동안 내려가는 높이. 턱의 양 끝이 코끝보다 처져 앞에서 봐도 고깔이다
	var tilt: float  # 윗면이 옆으로 기운 정도
	var brow: float  # 코끝 바로 아래 곧은 이마의 높이. 턱이 처지는 옆으로 가며 얇아진다
	var blunt: Vector2  # 위에서 본 윤곽의 왼쪽과 오른쪽. 작을수록 뾰족하다
	var taper: float  # 뿌리가 얇아지는 곡선. 1보다 크면 아래로 갈수록 천천히 스민다
	var flare: float  # 뿌리 끝에서 늘어난 너비의 비율
	var skew: float  # 뿌리가 한쪽으로 쏠린 거리
	var pleat: float  # 뿌리에서 턱까지 뻗는 주름의 깊이
	var lobes := PackedFloat64Array()  # 주름 골마다 pleat에 곱하는 배율. 오른쪽 넷, 왼쪽 넷. 가운데에서 바깥으로
	var fold: float  # 주름 사이의 거리
	var sides: int  # 가운데에서 한쪽 끝까지 주름의 수
	var seat := 0.0  # 돌출부가 자란 벽면의 depth

	func _init(row: Dictionary) -> void:
		id = row["id"]
		u = row["u"]
		y = row["y"]
		out = row["out"]
		half = row["half"]
		root = row["root"]
		reach = half + minf(half / 3.0, out * 0.5)
		pitch = tan(deg_to_rad(17.0 + hash(id) % 41 * 0.1))
		crown = clampf((out * pitch + clampf(0.22 * half, 0.35, 0.9)) / reach, 0.12, 0.42)
		brow = clampf(root * 0.12, 0.5, 1.0)
		sides = clampi(roundi(reach / 1.5), 2, 5)
		fold = reach / sides
		var fan: bool = row["kind"] == "fan"
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(id)
		tilt = rng.randf_range(-0.05, 0.05)
		# 아래에서 보면 고깔은 두 면이 만나는 뱃머리, 부채는 부챗살이 퍼진 면으로 갈린다. 좌우의 휘어진 정도는 서로 다르다.
		blunt = Vector2(rng.randf_range(1.55, 2.0), rng.randf_range(1.55, 2.0)) if fan else Vector2(rng.randf_range(1.15, 1.5), rng.randf_range(1.15, 1.5))
		pleat = rng.randf_range(0.16, 0.26) if fan else rng.randf_range(0.0, 0.05)
		flare = rng.randf_range(0.3, 0.55)
		# 밑면은 턱 바로 아래가 가장 가파르다. 거기서 UNDERCUT을 넘지 않는 곡선 가운데 가장 많이 휜 것을 쓴다.
		taper = clampf(UNDERCUT * (root - brow) / out, 1.0, 1.8)
		# 한쪽으로 쏠려도 양쪽 옆선이 모두 아래로 벌어진다
		skew = rng.randf_range(-1.0, 1.0) * minf(0.07 * (root - brow) * reach / (out * maxf(blunt.x, blunt.y)), 0.6 * flare * reach)
		wide = reach * (1.0 + flare) + absf(skew)
		for _n in 8:  # 같은 깊이의 골이 톱니처럼 되풀이되지 않는다. 더 파기만 하므로 다른 돌출부를 새로 가리지 않는다
			lobes.append(rng.randf_range(1.0, 1.7))

	# 윗면 바깥 끝이 seat에서 나온 거리. across는 윤곽을, x는 주름을 정하는 자리다. 둘 다 가운데에서 옆으로 잰다.
	func jut(across: float, x: float) -> float:
		if absf(across) >= reach:
			return 0.0
		var curve := blunt.x if across < 0.0 else blunt.y
		var lobe := lobes[mini(floori(absf(x) / (2.0 * fold)), 3) + (4 if x < 0.0 else 0)]  # 마루에서 바뀌므로 면이 끊기지 않는다
		return out * (1.0 - pow(absf(across) / reach, curve)) * (1.0 - pleat * lobe * (0.5 - 0.5 * cos(PI * x / fold)))

	# 윗면은 벽에 꼭지를 대고 누운 낮은 고깔이다. 벽 쪽으로 오르고 가운데 줄에서 양옆으로 내려간다. depth만큼 나온 자리의 고도.
	func top(x: float, depth: float) -> float:
		return y + tilt * x - crown * absf(x) + (seat + out - depth) * pitch

	# 턱 아래의 표면. 뿌리로 내려가며 옆으로 벌어지고 얇아져 깊이가 wall인 벽에 스민다. 닿지 않는 자리는 벽 그대로다.
	func bulge(x: float, at_y: float, wall: float) -> float:
		var fall := clampf(y - at_y, 0.0, root)
		var t := fall / root
		var across := (x - skew * t) / (1.0 + flare * t)
		if t >= 1.0 or absf(across) >= reach:
			return wall
		var left := pow(1.0 - maxf(fall - brow, 0.0) / (root - brow), taper)
		return maxf(wall, lerpf(wall, seat + jut(across, x), left))

# 쉬는 턱에 선 눈에서 위쪽 돌출부의 밑동까지 비워 두는 시선. 자동으로 채운 모양만 비켜 간다.
class View:
	var near: Perch
	var far: Perch
	var from: Vector2  # 눈의 (u, y)
	var to: Vector2

	func _init(a: Perch, b: Perch) -> void:
		near = a
		far = b
		from = Vector2(a.u, a.y + 1.6)
		to = Vector2(b.u, b.y - 0.5)

	# 벽이 (u, y)에서 시선을 가리지 않고 나올 수 있는 깊이. 설 자리 가운데 가장 얕은 0.7 m를 따라간다.
	# 비우는 폭은 위로 가며 돌출부만큼 넓어지고, 그 밖에서는 42°로 다시 나온다.
	func clear(u: float, y: float) -> float:
		var here := Vector2(u, y)
		var spot := Geometry2D.get_closest_point_to_segment(here, from, to)
		var t := (spot.y - from.y) / (to.y - from.y)
		var aside := here.distance_to(spot) - lerpf(1.0, minf(far.half, 2.4), t)
		return lerpf(near.seat, far.seat, t) + 0.7 + 0.9 * maxf(aside, 0.0)

# 벽 전체를 가르는 나란한 금 한 무리. 금과 금 사이의 면은 번갈아 나오고 들어간다.
class Cracks:
	var dip := 0.0  # 오른쪽으로 1 m 가는 동안 금이 오르는 높이
	var deep := 1.0  # 면이 나오고 들어가는 깊이의 배율
	var salt := 0
	var seams := PackedFloat64Array()  # 벽 가운데에서 잰 금의 고도. 아래에서 위로

# 세로줄 하나에서 본 금 한 무리. 이 줄의 높이 안을 지나는 금만 담는다.
class Band:
	var base := 0.0  # 맨 아래 면이 나온 거리
	var index := PackedInt32Array()  # Cracks.seams의 순번
	var seams := PackedFloat64Array()  # 금이 이 줄을 지나는 고도
	var steps := PackedFloat64Array()  # 그 금을 넘어 오르며 나오는 거리. 물러나면 음수다
	var ramps := PackedFloat64Array()  # 그만큼 옮기는 데 드는 높이

	func depth(y: float) -> float:
		var sum := base
		for i in seams.size():
			if y <= seams[i]:
				break
			sum += steps[i] * minf((y - seams[i]) / ramps[i], 1.0)
		return sum

# 벽을 위아래로 가르는 줄 하나. 이 줄에 걸치는 것만 미리 추려 둔다.
class Line:
	var n: int  # _us의 순번
	var u: float
	var foot: float
	var top: float  # 데이터의 꼭대기 고도
	var rim: float  # 벼랑 끝의 고도. _lay_crest()가 낮추기 전에는 top과 같다
	var lie: float  # 꼭대기 선이 기운 곳에서 꼭대기까지의 높이를 선까지의 거리로 줄이는 비율
	var brink: float  # 꼭대기에서 선 밖으로 나올 수 있는 거리
	var boss := 0.0  # 꼭대기의 머리가 벽면에서 나온 거리
	var neck := 0.0  # 꼭대기에서 머리가 벽으로 도로 들어가기 시작하는 자리까지의 높이
	var lip := 0.0  # 둥글게 물러난 벼랑 끝의 깊이
	var dome := 0.0  # 벼랑 끝에서 물러나기 시작하는 자리까지의 높이. 옆면은 0이다
	var bands: Array[Band] = []  # _cracks와 같은 순서
	var tracks: Array[Track] = []
	var perches := PackedInt32Array()  # 윗면이나 뿌리가 걸치는 돌출부. _perches의 순번이다
	var near: Array[Perch] = []  # 둘레의 벽을 고르게 묶는 돌출부
	var views: Array[View] = []  # 이 줄의 깊이를 묶을 만큼 가까운 시선
	var pools := PackedInt32Array()  # 이 줄이 지나는 젖은 면. _pools의 순번이다
	var still: Array[Vector3] = []  # 줄이 흔들리지 않을 자리. (옆으로 떨어진 거리, 아래, 위)

# 줄 하나에 놓을 점의 고도와 이름. 한 점이 이름을 여럿 가질 수 있다.
class Marks:
	var y := PackedFloat64Array()  # 처음 둘은 줄의 맨 아래와 맨 위다
	var names: Dictionary = {}  # 이름 -> y의 순번
	var taken: Array[Vector2] = []  # 돌출부가 차지한 높이. 다른 점을 놓지 않는다

	func _init(low: float, high: float) -> void:
		y.append(low)
		y.append(high)

	# 고도 at에 점을 놓는다. gap 안에 이미 점이 있으면 이름만 더해 두 선이 그 점을 함께 지나게 한다.
	func put(name: int, at: float, gap: float) -> void:
		if at < y[0] or at > y[1]:
			return
		for span in taken:
			if at > span.x and at < span.y:
				return
		var spot := -1
		for i in y.size():
			if absf(y[i] - at) < gap:
				gap = absf(y[i] - at)
				spot = i
		if spot < 0:
			spot = y.size()
			y.append(at)
		names[name] = spot

# 지퍼의 한쪽. 꼭짓점의 번호와 맞은편과 견줄 자리, 맞은편의 같은 이름과 맞댈 점이다.
class Rail:
	var at := PackedInt32Array()
	var mark := PackedFloat64Array()
	var names: Dictionary = {}  # 이름 -> at의 순번

	func add(vertex: int, where: float, name := 0) -> void:
		if name != 0:
			names[name] = at.size()
		at.append(vertex)
		mark.append(where)

var _id := ""
var _salt := 0

# 벽의 뼈대. 꺾임점 k와 k + 1 사이가 변 k이고, 첫 변과 마지막 변은 옆면이다.
var _knots := PackedVector2Array()  # (x, z)
var _reach := PackedFloat64Array()  # 꺾임점의 u
var _foot := PackedFloat64Array()
var _rim := PackedFloat64Array()
var _sides := PackedVector2Array()  # 변마다 바깥을 보는 법선

var _tall := 0.0  # 가장 높은 곳의 높이
var _scale := 1.0  # 낮은 벽은 층과 골도 얕다
var _toe := 0.0  # 발치에서 선 밖으로 나오는 한계. apron을 좁히지 않을 만큼이다

var _us: Array[float] = []  # 세로줄의 u. 왼쪽에서 오른쪽으로
var _first := 0  # 본벽의 첫 줄과 끝 줄. 그 바깥은 옆면이다
var _last := 0
var _lines: Array[Line] = []  # _us와 같은 순서. 짓는 동안에만 둔다

var _ribs: Array[Spur] = []  # 데이터의 rib과 groove
var _perches: Array[Perch] = []
var _views: Array[View] = []
var _pools: Array[PackedVector2Array] = []  # 젖은 면의 (u, y) 다각형
var _pool_boxes: Array[Rect2] = []
var _pool_rows: Array[PackedVector2Array] = []  # 젖은 면마다 _rows()가 적은 좌우 끝
var _spurs: Array[Spur] = []  # _ribs까지 포함한 모든 줄기
var _folds: Array = []  # 줄 n과 n + 1 사이를 비스듬히 건너는 줄기의 모서리. (왼쪽 이름, 오른쪽 이름, 잇는 차례)의 목록
var _joined: Dictionary = {}  # Vector2i(줄, 이름) -> true. _folds가 쓰는 점이다
var _dip := 0.0  # 층이 옆으로 기운 정도
var _cracks: Array[Cracks] = []  # 절리와 층의 순서

# 암벽의 삼각형. 꼭짓점마다 벽 좌표와 맵 좌표를 짝으로 둔다.
var _spot := PackedVector3Array()  # (u, y, depth)
var _at := PackedVector3Array()
var _tri := PackedInt32Array()  # 세 개씩 한 면. 바깥에서 볼 때 시계 방향이다

var _grip := PackedVector3Array()  # 물체 grip의 면
var _slick := PackedVector3Array()  # 물체 slick의 면
var _bins: Dictionary = {}  # Vector2i 칸 -> 그 칸에 걸친 삼각형의 _tri 시작 번호 목록. point()가 처음 불릴 때 만든다
var _stands: Dictionary = {}  # 돌출부 id -> 설 자리


## 면을 모두 계산한다. 노드를 만들지 않으므로 다른 스레드에서 불러도 된다.
func setup(row: Dictionary) -> void:
	_id = row["id"]
	_salt = hash(_id) & 0xffff
	_lay_frame(posts(row["line"]))
	_toe = clampf(float(row["apron"]) * 0.12, 0.4, 1.3)
	var ribs: Array[Dictionary] = []
	for feature: Dictionary in row.get("relief", []):
		match feature["kind"]:
			"rib", "groove":
				ribs.append(feature)
			"cone", "fan":
				_perches.append(Perch.new(feature))
	for slick: Dictionary in row.get("slick", []):
		_pools.append(PackedVector2Array(slick["poly"]))
		_pool_boxes.append(_box(_pools[-1]))
		_pool_rows.append(_rows(_pools[-1], _pool_boxes[-1]))
	_lay_lines(ribs)
	for rib in ribs:
		_ribs.append(_rib(rib))
	_lay_cracks()
	_lay_views()
	_lay_spurs()
	for n in _us.size():
		_lines.append(_line(n))
	for perch in _perches:  # 꼭대기를 빚기 전에 앉힌다. 설 자리는 머리의 모양에 끌려가지 않는다
		_settle(perch)
	_lay_crest()
	_lay_face()
	_lines.clear()


## 맵 원점에 놓인 빈 조각에 잡히는 벽과 젖은 벽을 붙인다.
func build(piece: Node3D) -> void:
	_attach(piece, "grip", 3, _grip)
	if not _slick.is_empty():
		_attach(piece, "slick", 1, _slick)


## 벽 좌표 (u, y)에서 가장 바깥에 있는 충돌면 위의 점. y는 묻힌 발치와 꼭대기 바로 아래 사이로 맞춘다.
func point(u: float, y: float) -> Vector3:
	if _bins.is_empty():
		_index()
	y = clampf(y, _level(_foot, u) - FOOTING + 0.02, _level(_rim, u) - 0.02)
	var base := _on_line(u)
	var out := _outward(u)
	var depth := -INF
	var bin: Array = _bins.get(Vector2i(floori(u / BIN), floori(y / BIN)), [])
	for t: int in bin:
		var a := _seen(_tri[t], base, out, y)
		var b := _seen(_tri[t + 1], base, out, y)
		var c := _seen(_tri[t + 2], base, out, y)
		var wa := b.x * c.y - b.y * c.x
		var wb := c.x * a.y - c.y * a.x
		var wc := a.x * b.y - a.y * b.x
		var area := wa + wb + wc
		# 바깥을 보는 면은 area가 음수다. 두 면이 맞닿은 선 위에서도 놓치지 않게 조금 넘친다.
		if area < -1e-6 and maxf(wa, maxf(wb, wc)) < -area * 1e-4:
			depth = maxf(depth, (wa * a.z + wb * b.z + wc * c.z) / area)
	if depth == -INF:
		depth = 0.0
	return Vector3(base.x + out.x * depth, y, base.y + out.y * depth)


## 돌출부 윗면에서 캡슐이 벽에 닿지 않고 설 수 있는 발바닥 위치.
func stand(perch_id: String) -> Vector3:
	return _stands[perch_id]


# 뼈대 ----------------------------------------------------------------------

## 바위를 세우는 점. 앞뒤 점을 이은 직선 위에 있고 꼭대기도 그 직선을 따르는 점은 발치의 높낮이만 적은 것이라 뺀다.
## 폭포 밑 소의 둘레처럼 벽이 꺾이는 간격보다 촘촘히 오르내리는 땅을 적어도 바위와 등반면은 그대로다.
static func posts(line: Array) -> Array:
	var out: Array = [line[0]]
	for n: int in range(1, line.size() - 1):
		var here := Vector3(line[n][0], line[n][1], line[n][3])
		var from := Vector3(out[-1][0], out[-1][1], out[-1][3])
		var to := Vector3(line[n + 1][0], line[n + 1][1], line[n + 1][3])
		if Geometry3D.get_closest_point_to_segment(here, from, to).distance_to(here) > 0.01:  # 소수 셋째 자리로 적은 반올림의 여유
			out.append(line[n])
	out.append(line[-1])
	return out


# line의 양 끝에 바위 쪽으로 꺾은 옆면을 더한다.
func _lay_frame(line: Array) -> void:
	for p: Array in line:
		_knots.append(Vector2(float(p[0]), float(p[1])))
		_foot.append(float(p[2]))
		_rim.append(float(p[3]))
		_reach.append(0.0 if _reach.is_empty() else _reach[-1] + _knots[-2].distance_to(_knots[-1]))
		_tall = maxf(_tall, _rim[-1] - _foot[-1])
	_scale = clampf(_tall / 45.0, 0.35, 1.0)
	var left := _facing(_knots[0], _knots[1])
	var right := _facing(_knots[-2], _knots[-1])
	_knots.insert(0, _knots[0] - left * RETURN)
	_knots.append(_knots[-1] - right * RETURN)
	_reach.insert(0, -RETURN)
	_reach.append(_reach[-1] + RETURN)
	_foot.insert(0, _foot[0])
	_foot.append(_foot[-1])
	_rim.insert(0, _rim[0])
	_rim.append(_rim[-1])
	for k in _knots.size() - 1:
		_sides.append(_facing(_knots[k], _knots[k + 1]))


# 왼쪽에서 오른쪽으로 적은 변이 바라보는 쪽. x는 동쪽, y 성분은 남쪽(z)이다.
static func _facing(from: Vector2, to: Vector2) -> Vector2:
	var along := (to - from).normalized()
	return Vector2(-along.y, along.x)


# 세로줄을 놓는다. 꺾임점, 돌출부의 가운데와 양 끝, 능각, 뿌리의 양 끝, 돌출부의 주름 순서로 자리를 잡고
# 남은 사이를 LINE_GAP으로 채운다. 앞뒤로 CAP.size() + 1개씩은 옆면이다.
func _lay_lines(ribs: Array[Dictionary]) -> void:
	var length := _reach[-2]
	var pins: Array[float] = [BEVEL, length - BEVEL]
	for k in range(2, _reach.size() - 2):
		pins.append(_reach[k])
	for perch in _perches:
		_pin(pins, perch.u, 0.2)
	for perch in _perches:
		_pin(pins, perch.u - perch.reach, 0.6)
		_pin(pins, perch.u + perch.reach, 0.6)
	for rib in ribs:
		_pin(pins, float(rib["u"]), 0.6)
	for perch in _perches:
		_pin(pins, perch.u + perch.skew - perch.reach * (1.0 + perch.flare), 0.9)
		_pin(pins, perch.u + perch.skew + perch.reach * (1.0 + perch.flare), 0.9)
	for perch in _perches:
		for n in range(1, perch.sides):
			_pin(pins, perch.u - perch.fold * n, 0.9)
			_pin(pins, perch.u + perch.fold * n, 0.9)
	pins.sort()

	for ring in range(CAP.size() - 1, -1, -1):
		_us.append(-CAP[ring])
	_us.append(-BEVEL)
	_first = _us.size()
	for i in pins.size() - 1:
		_us.append(pins[i])
		var gap := pins[i + 1] - pins[i]
		var parts := maxi(roundi(gap / LINE_GAP), 1)
		for n in range(1, parts):
			_us.append(pins[i] + gap * (n + 0.34 * (_dice(i, n, 9) - 0.5)) / parts)
	_last = _us.size()
	_us.append(pins[-1])
	_us.append(length + BEVEL)
	for back in CAP:
		_us.append(length + back)


# 먼저 놓은 줄과 gap보다 가까우면 그 줄을 함께 쓴다.
func _pin(pins: Array[float], u: float, gap: float) -> void:
	if u < BEVEL or u > _reach[-2] - BEVEL:
		return
	for pin in pins:
		if absf(pin - u) < gap:
			return
	pins.append(u)


# 본벽에서 u에 가장 가까운 세로줄
func _near(u: float) -> int:
	var n := clampi(_us.bsearch(u), _first + 1, _last)
	return n - 1 if u - _us[n - 1] < _us[n] - u else n


# u에 가장 가까운 세로줄 가운데 양옆에 비탈을 놓을 수 있는 줄
func _crest(u: float) -> int:
	return clampi(_near(u), _first + 1, _last - 1)


# 줄 r에서 way 쪽으로 LINE_GAP쯤 떨어진 줄. 돌출부 둘레처럼 줄이 촘촘한 곳에서는 몇 줄을 건너뛴다.
func _hop(r: int, way: int) -> int:
	var t := _near(_us[r] + way * LINE_GAP)
	return clampi(t if (t - r) * way > 0 else r + way, _first, _last)


func _segment(u: float) -> int:
	var k := _sides.size() - 1
	while k > 0 and u < _reach[k]:
		k -= 1
	return k


func _level(levels: PackedFloat64Array, u: float) -> float:
	var k := _segment(u)
	return remap(u, _reach[k], _reach[k + 1], levels[k], levels[k + 1])


# 변 k에서 꼭대기 선이 1 m 가는 동안 오르는 높이
func _grade(k: int) -> float:
	return (_rim[k + 1] - _rim[k]) / (_reach[k + 1] - _reach[k])


# 벼랑 끝을 깎는 정도 1~0.25. 꼭대기 선이 가파르게 기운 곳에서는 덮개가 이미 비탈이라, 더 깎으면 설 수 없는 기울기가 된다.
func _gentle(u: float) -> float:
	var steep := 0.0
	for at: float in [u - 1.0, u + 1.0]:
		steep = maxf(steep, absf(_grade(_segment(clampf(at, 0.0, _reach[-2] - 0.01)))))
	return clampf(1.0 - 1.3 * steep, 0.25, 1.0)


# 벼랑 끝이 꼭대기 고도에서 닳아 내려간 높이의 바탕. _lay_crest()가 자리에 따라 더 낮춘다. 내리기만 하므로 벽머리 위로 지나는
# 시선을 새로 막지 않는다.
func _worn(u: float) -> float:
	return _gentle(u) * lerpf(WORN.x, WORN.y, 0.5 + 0.5 * _drift(u / 6.0, 0.0, 15))


func _on_line(u: float) -> Vector2:
	var k := _segment(u)
	return _knots[k].lerp(_knots[k + 1], inverse_lerp(_reach[k], _reach[k + 1], u))


# 꺾임점 둘레에서는 법선을 서서히 돌린다. 튀어나온 바위가 볼록한 꺾임에서 벌어지거나
# 오목한 꺾임에서 서로 파고들지 않는다.
func _outward(u: float) -> Vector2:
	var k := _segment(u)
	var next := k
	var turn := 0.0
	if k > 0 and u - _reach[k] < _bend(k):
		next = k - 1
		turn = 1.0 - (u - _reach[k]) / _bend(k)
	elif k < _sides.size() - 1 and _reach[k + 1] - u < _bend(k + 1):
		next = k + 1
		turn = 1.0 - (_reach[k + 1] - u) / _bend(k + 1)
	return _sides[k].lerp(_sides[next], turn * 0.5).normalized()


# 꺾임점 k의 양쪽에서 법선을 돌리는 거리. 옆면으로 꺾는 두 모서리는 짧게 돈다.
func _bend(k: int) -> float:
	return 1.0 if k == 1 or k == _sides.size() - 1 else 3.0


func _world(u: float, y: float, depth: float) -> Vector3:
	var p := _on_line(u) + _outward(u) * depth
	return Vector3(p.x, y, p.y)


# 벽 id와 세 번호로 정해지는 0~1. 언제 다시 지어도 같은 바위가 나온다.
func _dice(a: int, b: int, c: int) -> float:
	var h := (a * 374761393 + b * 668265263 + c * 1103515245 + _salt * 1274126177) & 0x7fffffff
	h = ((h ^ (h >> 15)) * 1103515245 + 12345) & 0x7fffffff
	return (h ^ (h >> 13)) / 2147483647.0


# 격자점의 주사위를 부드럽게 이은 -1~1. 이웃한 자리는 비슷한 값을 받는다.
func _drift(x: float, y: float, salt: int) -> float:
	var i := floori(x)
	var j := floori(y)
	var s := smoothstep(0.0, 1.0, x - i)
	var low := lerpf(_dice(i, j, salt), _dice(i + 1, j, salt), s)
	var high := lerpf(_dice(i, j + 1, salt), _dice(i + 1, j + 1, salt), s)
	return 2.0 * lerpf(low, high, smoothstep(0.0, 1.0, y - j)) - 1.0


func _put(u: float, y: float, depth: float) -> int:
	_spot.append(Vector3(u, y, depth))
	_at.append(_world(u, y, depth))
	return _at.size() - 1


# 큰 모양 --------------------------------------------------------------------

# 데이터의 능각과 홈. 이마는 늘 u를 품고, 이마의 모서리와 비탈의 끝은 마디마다 옆으로 옮겨 곧은 기둥으로 보이지 않는다.
# half보다 좁히지 않고 돌출부 둘레로는 번지지 않는다. 위아래 끝은 벽으로 스며들어 턱을 남기지 않는다.
func _rib(row: Dictionary) -> Spur:
	var u: float = row["u"]
	var out: float = row["out"]
	var y0: float = row["y0"]
	var y1: float = row["y1"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(row["id"])
	var spur := Spur.new()
	spur.side = signf(out)
	spur.given = out > 0.0
	spur.dip = rng.randf_range(-0.3, 0.3)
	var r := _crest(u)
	spur.home = _us[r]
	# 위로 가며 내미는 끝을 더 길게 푼다. LEAN_OUT과 LEAN_BACK 안에 드는 길이다. 짧은 능각은 깊이를 줄인다.
	var below := 3.6 if out > 0.0 else 2.0
	var above := 2.0 if out > 0.0 else 3.6
	var peak := minf(absf(out), (y1 - y0) / (below + above))
	var high := y1 - peak * above
	var low := y0 + peak * below
	# 등마루를 옆으로 넘는 손발이 두 비탈에 함께 닿도록 비탈을 58° 안팎까지만 세운다. 좁은 능각은 넓힌다.
	var least := peak / 1.6
	var half := maxf(float(row["half"]), least)
	# 모서리가 옆으로 LINE_GAP만큼 옮겨도 그 위가 LEAN_OUT 안에 남는 마디의 길이
	var steps := roundi((high - low) / clampf(peak * LINE_GAP / (0.28 * half), 5.0, 10.0))
	var step := (high - low) / maxi(steps, 1)
	# u가 두 줄 사이면 이마를 그쪽 줄까지 넓혀 그 자리의 깊이를 지킨다
	var a := maxi(r - 1, _first + 1) if u < _us[r] - 0.15 else r
	var b := mini(r + 1, _last - 1) if u > _us[r] + 0.15 else r
	var now := Vector4i.ZERO
	var edges: Array[Vector4i] = []
	for n in steps + 1:
		var y := lerpf(high, low, float(n) / steps if steps > 0 else 0.5)
		var want_l := minf(half * rng.randf_range(1.0, 1.6), maxf(_spare(u, y, -1), half))
		var want_r := minf(half * rng.randf_range(1.0, 1.6), maxf(_spare(u, y, 1), half))
		var brow := Vector2i(a, b)
		var way := rng.randi_range(-1, 1)
		if a == b and way < 0 and _hop(a, -1) > _first and want_l >= u - _us[_hop(a, -1)] + least:
			brow.x = _hop(a, -1)
		elif a == b and way > 0 and _hop(b, 1) < _last and want_r >= _us[_hop(b, 1)] - u + least:
			brow.y = _hop(b, 1)
		if n == 0:
			now = Vector4i(clampi(_near(u - want_l), _first, brow.x - 1), brow.x, brow.y, clampi(_near(u + want_r), brow.y + 1, _last))
		else:
			if brow.x > now.y and peak * (_us[brow.x] - _us[now.y]) > 0.28 * step * (_us[brow.x] - _us[now.x]):
				brow.x = now.y
			if brow.y < now.z and peak * (_us[now.z] - _us[brow.y]) > 0.28 * step * (_us[now.w] - _us[brow.y]):
				brow.y = now.z
			now = Vector4i(_spread(brow.x, -1, _us[brow.x] - u + want_l, now.x, peak, step), brow.x, brow.y,
					_spread(brow.y, 1, u + want_r - _us[brow.y], now.w, peak, step))
		while now.x > _first and _us[now.y] - _us[now.x] < 0.85 * least:
			now.x -= 1
		while now.w < _last and _us[now.w] - _us[now.z] < 0.85 * least:
			now.w += 1
		edges.append(now)
	var top := edges[0]
	spur.add(_us, y1, 0.0, Vector4i(mini(_hop(top.x, 1), top.y), top.y, top.z, maxi(_hop(top.w, -1), top.z)))
	for n in edges.size():
		var worn := rng.randf() * minf(0.3 * peak, 0.8) if n > 0 and n < steps else 0.0
		spur.add(_us, lerpf(high, low, float(n) / steps if steps > 0 else 0.5), peak - worn, edges[n])
	spur.add(_us, y0 - 0.01, 0.0, Vector4i(mini(_hop(now.x, 1), now.y), now.y, now.z, maxi(_hop(now.w, -1), now.z)))
	return spur


# 쉬는 턱마다 GLANCE 안의 위쪽 돌출부로 시선을 잇는다. ways를 읽지 않으므로 보상이 없는 턱도 똑같이 보인다.
# 벽선의 볼록한 꺾임과 데이터의 능각은 시선을 가리려고 둔 것일 수 있어 그대로 둔다.
func _lay_views() -> void:
	for a in _perches:
		for b in _perches:
			if b.y - a.y > 5.0 and Vector2(b.u - a.u, b.y - a.y).length() < GLANCE:
				_views.append(View.new(a, b))


# 고도 y에서 u의 way 쪽으로 돌출부에 닿기까지 비어 있는 거리
func _spare(u: float, y: float, way: int) -> float:
	var spare := INF
	for perch in _perches:
		var aside := (perch.u - u) * way
		if aside > -perch.reach and y < perch.y + 8.0 and y > perch.y - perch.root - 8.0:
			spare = minf(spare, aside - perch.reach - 0.6)
	return spare


# 벽 전체를 비스듬히 지나는 금 두 무리. 누운 층이 벽을 켜로 나누고, 반대쪽으로 가파르게 선 절리가 켜를 가로질러 어긋나게 한다.
func _lay_cracks() -> void:
	var way := 1.0 if _dice(1, 0, 10) < 0.5 else -1.0
	var thick := clampf(_tall * 0.22, 5.5, 17.0)  # 낮은 벽에서는 층도 얇다
	_dip = (0.1 + 0.18 * _dice(0, 0, 10)) * way
	_cracks.append(_crack(-(1.1 + 0.5 * _dice(2, 0, 10)) * way, 1.5 * thick, 1.6, 20))
	_cracks.append(_crack(_dip, thick, 1.0, 0))


# 기울기 dip, 세로 간격 gap인 금 한 무리
func _crack(dip: float, gap: float, deep: float, salt: int) -> Cracks:
	var cracks := Cracks.new()
	cracks.dip = dip
	cracks.deep = deep
	cracks.salt = salt
	var low := INF
	var high := -INF
	for k in _foot.size():
		low = minf(low, _foot[k])
		high = maxf(high, _rim[k])
	var slant := absf(dip) * (_reach[-2] * 0.5 + RETURN)  # 가운데에서 옆면 끝까지 가는 동안 오르내리는 높이
	var z := low - slant - gap * _dice(3, salt, 10)
	while z < high + slant:
		z += gap * lerpf(0.75, 1.25, _dice(cracks.seams.size(), salt + 1, 10))
		cracks.seams.append(z)
	return cracks


# i번째 금 아래의 면이 u에서 나온 거리. 나온 면과 들어간 면이 번갈아 놓이고, 면마다 옆으로 가며 벽에 스몄다가 다시 나온다.
# 그래서 금이 벽 끝까지 한 줄로 이어지지 않는다.
func _swing(cracks: Cracks, i: int, u: float) -> float:
	var face := 0.5 if i % 2 == 0 else -0.45
	return _scale * cracks.deep * (0.1 + face * clampf(0.5 + 1.1 * _drift(u / 15.0, i * 3.0, 8 + cracks.salt), 0.0, 1.0))


# 줄기를 큰 것부터 놓는다. 돌출부는 모두 벽을 타고 내려오는 등의 머리에 앉고, 빈 벽에는 갈라지는 버팀벽과 골이 선다.
func _lay_spurs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _salt
	_spurs.append_array(_ribs)
	for perch in _perches:
		# 돌출부의 뿌리 속에서 시작한다. 뿌리가 얇아지는 만큼 등이 드러나 끊긴 자리가 없다.
		# 등은 얕게 둔다. 깊으면 밑면의 그늘을 메워 아래에서 돌출부가 벽에 묻힌다.
		var peak := minf(0.2 * perch.out + 0.25, 0.9)
		_spurs.append(_walk(rng, _crest(perch.u), perch.y - 0.5 * perch.root, 0.22 * perch.out, peak, _drawn(perch), perch.reach * 1.15, 1.0, perch))
	var length := _reach[-2]
	var bare := length  # 데이터의 능각이 차지하지 않은 너비
	var crests: Array[Vector2] = [Vector2.ZERO, Vector2(length, 0.0)]  # 벽 끝과 등마다 (u, 1 m 내려가는 동안 옆으로 가는 거리)
	for rib in _ribs:
		bare -= rib.to - rib.from
		if rib.given:
			crests.append(Vector2(rib.home, 0.0))
	var count := maxi(roundi(bare / (9.0 + 9.0 * _scale)), 1)
	for n in count:
		var r := _crest(_widest(length * (n + 0.1) / count, length * (n + 0.9) / count))
		var foot := _level(_foot, _us[r])
		var tall := _level(_rim, _us[r]) - foot
		# 하나 걸러 하나는 꼭대기 위에서 시작해 다 벌어진 채로 벼랑 끝을 내밀고, 사이의 등은 벽 가운데에서 어깨로 끝난다.
		var high := tall + rng.randf_range(6.0, 14.0) if n % 2 == 0 else tall * rng.randf_range(0.5, 0.9)
		var peak := clampf(0.055 * tall + 0.6, 0.9, 4.6) * rng.randf_range(0.65, 1.0)
		var trend := rng.randf_range(-0.42, 0.42)
		var main := _walk(rng, r, foot + high, 0.0, peak, trend, peak * 1.5, 1.0, null)
		crests.append(Vector2(_us[r], trend))
		_spurs.append(main)
		# 등은 아래로 가며 갈라진다. 깊은 등은 양쪽으로, 얕은 등은 한쪽으로만 낸다.
		# 갈래는 어미보다 얕게 시작해 등마루 속에서 나온다.
		var aside := 1 if rng.randf() < 0.5 else -1
		for fork in (2 if peak > 2.6 else 1):
			var i := rng.randi_range(1, maxi(main.level.size() >> 1, 1))
			var out := main.depth[i]
			if out > 1.2:
				var way := aside if fork == 0 else -aside
				var from := main.rails[i].y if way < 0 else main.rails[i].z
				_spurs.append(_walk(rng, from, main.level[i] - main.dip * (_us[from] - main.home), 0.9 * out, 0.75 * out, 0.5 * way, out, 1.0, null))
	# 이웃한 등 사이마다 골을 낸다. 꼭대기 위에서 시작해 벼랑 끝을 파고 두 등과 나란히 발치까지 내려가므로 등이 저마다 떨어져 선다.
	crests.sort()
	for n in crests.size() - 1:
		var gap := crests[n + 1].x - crests[n].x
		if gap > 8.0:
			var r := _crest((crests[n].x + crests[n + 1].x) * 0.5)
			var deep := lerpf(0.6, 1.8, _scale) * clampf(gap / 16.0, 0.5, 1.0) * rng.randf_range(0.75, 1.0)
			_spurs.append(_walk(rng, r, _level(_rim, _us[r]) + 1.5, 0.0, deep, (crests[n].y + crests[n + 1].y) * 0.5, 2.6, -1.0, null))
	for n in clampi(roundi(length * _tall / 800.0), 2, 14):  # 잦으면 큰 면이 구겨진 종이처럼 부서진다
		var fin := _fin(rng)
		if fin != null:
			_spurs.append(fin)
	for i in _spurs.size():
		_spurs[i].tag = i
	_lay_folds()


# 세로줄 r의 고도 y에서 발치까지 등 하나를 놓는다. 짧은 어깨에서 나오고 긴 벽면에서 깊이를 지키기를 되풀이한다.
# 어깨는 줄을 따라 곧게 내려가고, 벽면은 빈 벽이 넓은 쪽으로 비스듬히 건너가며 돌출부와 젖은 면을 비켜 간다.
# 다 나온 뒤의 어깨는 도로 들어가 위쪽 면의 처마가 된다.
# head는 시작점의 깊이, trend는 1 m 내려가는 동안 옆으로 가려는 거리, broad는 비탈 하나의 너비, side는 등이면 1, 골이면 -1이다.
func _walk(rng: RandomNumberGenerator, r: int, y: float, head: float, peak: float, trend: float, broad: float, side: float, own: Perch) -> Spur:
	var spur := Spur.new()
	spur.side = side
	spur.home = _us[r]
	spur.dip = -_dip * rng.randf_range(0.6, 1.8)  # 어깨가 층과 같은 쪽으로 기운다
	var now := Vector4i(r, r, r, r)
	spur.add(_us, y, head, now)
	var grow := 0.85 * (LEAN_BACK if side > 0.0 else LEAN_OUT)
	var sink := 0.85 * (LEAN_OUT if side > 0.0 else LEAN_BACK)
	var top := y
	var out := head
	var left := broad
	var right := broad
	var shoulder := true
	var stride := clampf((y - _level(_foot, _us[r])) / 8.0, 2.5, 6.5)
	# 마디의 선이 옆으로 가며 오르내리므로 묻힌 발치보다 4 m 더 내려가야 비탈 끝에서도 땅 위에서 끊기지 않는다
	while y > _level(_foot, _us[now.y]) - FOOTING - 4.0:
		var step := maxf(stride * rng.randf_range(0.8, 1.2) * (0.6 if shoulder else 1.0), 1.6)
		var brow := Vector2i(now.y, now.z)
		if not shoulder:
			var goal := spur.home + trend * (top - y + step) + rng.randf_range(-0.5, 0.5) * LINE_GAP
			brow = _shift(rng, now, goal, y - step, peak, own, side)
			step = maxf(step, 2.0 * maxf(absf(_us[brow.x] - _us[now.y]), absf(_us[brow.y] - _us[now.z])))
			# 등이 기울면 아래를 보는 비탈이 처마가 된다. LEAN_OUT 안에 들 만큼 길게 건너간다.
			if brow.x > now.y:
				step = maxf(step, out * (_us[brow.x] - _us[now.y]) / (0.26 * (_us[brow.x] - _us[now.x])))
			elif brow.y < now.z:
				step = maxf(step, out * (_us[now.z] - _us[brow.y]) / (0.26 * (_us[now.w] - _us[brow.y])))
		y -= step
		if not shoulder:
			out *= rng.randf_range(0.92, 1.0)
		elif out < 0.9 * peak:
			out = minf(out + grow * step, peak)
		else:
			out = maxf(out * rng.randf_range(0.78, 0.92), out - sink * step)
		shoulder = not shoulder and rng.randf() < 0.65
		var u := (_us[brow.x] + _us[brow.y]) * 0.5
		var room := _room(u, y, own, side)
		# 발치에서는 _depth()의 한계보다 얕게 놓아야 등마루가 평평하게 잘리지 않는다. 그 위로도 10°로만 내밀어
		# 등마다 같은 높이에 그늘진 처마가 생기지 않는다. 골은 땅까지 패어 벽과 마당이 만나는 선을 굽힌다.
		if side > 0.0:
			out = minf(out, 0.8 * _toe + 0.17 * maxf(y - _level(_foot, u) - 7.5, 0.0))
		out = maxf(minf(out, 0.85 * room), 0.0)
		# 비탈은 좌우가 따로, 앞 마디를 이어받으며 넓어졌다 좁아진다. 42°보다 세우지 않는다.
		left = lerpf(left, broad * rng.randf_range(0.5, 1.5), 0.6)
		right = lerpf(right, broad * rng.randf_range(0.5, 1.5), 0.6)
		now = Vector4i(_spread(brow.x, -1, maxf(minf(left, room), out / 0.9), now.x, out, step), brow.x, brow.y,
				_spread(brow.y, 1, maxf(minf(right, room), out / 0.9), now.w, out, step))
		out = minf(out, 0.9 * minf(_us[now.y] - _us[now.x], _us[now.w] - _us[now.z]))
		spur.add(_us, y + spur.dip * (_us[now.y] - spur.home), out, now)
	return spur


# 고도 y에 놓을 다음 마디의 이마. 두 모서리가 저마다 LINE_GAP 안팎으로 움직이는 자리 가운데 goal에 가깝고 빈 벽이 넓은 쪽이다.
func _shift(rng: RandomNumberGenerator, now: Vector4i, goal: float, y: float, peak: float, own: Perch, side := 1.0) -> Vector2i:
	var best := -INF
	var found := Vector2i(now.y, now.z)
	for from: int in [_hop(now.y, -1), now.y, _hop(now.y, 1)]:
		var a := clampi(from, _first + 1, _last - 1)
		for b: int in [a, _hop(a, 1)]:
			if b >= _last or absf(_us[b] - _us[now.z]) > 1.5 * LINE_GAP:
				continue
			var u := (_us[a] + _us[b]) * 0.5
			var score := minf(_room(u, y, own, side), peak * 1.2 + 1.0) - absf(u - goal) + 0.8 * rng.randf()
			if score > best:
				best = score
				found = Vector2i(a, b)
	return found


# 이마의 줄 r에서 way 쪽으로 want만큼 벌어진 비탈의 끝 줄. 앞 마디의 끝 줄 last에서 LINE_GAP쯤까지만 옮긴다.
# 아래로 가며 좁아지면 그 위가 처마가 되므로 step에 걸쳐 눕힐 수 있을 때만 좁힌다.
func _spread(r: int, way: int, want: float, last: int, out: float, step: float) -> int:
	var t := clampi(_near(_us[r] + way * want), _hop(last, -1), _hop(last, 1))
	if (t - last) * way < 0 and out * absf(_us[t] - _us[last]) > 0.26 * step * want:
		t = last
	return clampi(t, _first, r - 1) if way < 0 else clampi(t, r + 1, _last)


# 큰 면을 비스듬히 나누는 잔등. 꼭지에서 나와 한 칸씩 옆으로 건너 내려가다 벽에 스민다. 높은 벽일수록 길다.
func _fin(rng: RandomNumberGenerator) -> Spur:
	var r := rng.randi_range(_first + 1, _last - 1)
	var way := 1 if rng.randf() < 0.5 else -1
	var links := rng.randi_range(1, clampi(roundi(_tall / 16.0), 1, 4))
	var high := _level(_rim, _us[r]) - 1.0
	var y := rng.randf_range(minf(_level(_foot, _us[r]) + 6.0 * links, high), high)
	var peak := rng.randf_range(0.7, 1.3)
	var fin := Spur.new()
	fin.fine = true
	fin.home = _us[r]
	fin.dip = -_dip * rng.randf_range(0.6, 1.8)
	fin.add(_us, y, 0.0, Vector4i(r, r, r, r))
	for k in links + 1:
		var next := r if k == 0 else clampi(_hop(r, way), _first + 1, _last - 1)
		var fall := maxf(rng.randf_range(3.0, 4.5), absf(_us[next] - _us[r]) * rng.randf_range(1.8, 2.8))
		var edge := Vector4i(_hop(next, -1), next, next, _hop(next, 1))
		var out := minf(minf(peak, 0.4 * _room(_us[next], y - fall, null)), 0.8 * minf(_us[next] - _us[edge.x], _us[edge.w] - _us[next]))
		if out < 0.35:
			break
		r = next
		y -= fall
		fin.add(_us, y + fin.dip * (_us[r] - fin.home), out, edge)
	if fin.level.size() < 2:
		return null
	y -= maxf(4.0, fin.depth[-1] / (0.85 * LEAN_OUT))
	fin.add(_us, y + fin.dip * (_us[r] - fin.home), 0.0, Vector4i(r, r, r, r))
	return fin


# 줄기의 모서리가 옆줄로 건너가는 길을 적는다. _stitch()가 이 점들을 차례로 이어 비스듬한 모서리를 삼각형의 변으로 만든다.
func _lay_folds() -> void:
	for n in _us.size() - 1:
		_folds.append([])
	for spur in _spurs:
		for i in spur.rails.size() - 1:
			if maxf(spur.depth[i], spur.depth[i + 1]) < FAINT:
				continue
			var here := spur.rails[i]
			var below := spur.rails[i + 1]
			var name := NODE + 8 * (64 * spur.tag + i)
			for c in 4:
				var p := here[c]
				var q := below[c]
				if p == q or (c == 2 and here.y == here.z and below.y == below.z):
					continue
				var rank := 1 if not spur.fine and (c == 1 or c == 2) else 5  # 큰 등의 마루가 가장 먼저다
				var ends := Vector2i(name, name + 8) if p < q else Vector2i(name + 8, name)
				for n in range(mini(p, q), maxi(p, q)):
					var l := ends.x if n == mini(p, q) else name + 1 + c
					var r := ends.y if n + 1 == maxi(p, q) else name + 1 + c
					_folds[n].append(Vector3i(l, r, rank))
					_joined[Vector2i(n, l)] = true
					_joined[Vector2i(n + 1, r)] = true


# (u, y) 둘레에서 비어 있는 반폭. 돌출부와 그 머리 위, 데이터의 능각과 홈, 젖은 면, 벽 양 끝을 뺀다.
# 등(side가 1)은 시선도 비켜 간다. 골(-1)은 시선을 더 틔우므로 지나가도 된다.
func _room(u: float, y: float, own: Perch, side := 1.0) -> float:
	var room := minf(u, _reach[-2] - u) - 1.5
	if side > 0.0:
		for view in _views:
			if y > view.from.y - 6.0 and y < view.to.y + 6.0:
				room = minf(room, view.clear(u, y) / 0.85)  # _walk()가 등을 이 반폭의 0.85배까지만 내민다
	for perch in _perches:
		if perch == own or y >= perch.y + 5.0:
			continue
		var aside := absf(u - perch.u) - perch.reach
		if y > perch.y - perch.root:
			room = minf(room, aside - 0.8 - perch.reach * perch.flare * maxf(perch.y - y, 0.0) / perch.root)
		elif y > perch.y - perch.root - 16.0:
			room = minf(room, maxf(aside, 0.0) + 0.7)  # 아래에서 올려다보는 길을 깊은 등으로 막지 않는다
	for rib in _ribs:
		if y < rib.level[0] and y > rib.level[-1]:
			room = minf(room, rib.away(u) - 0.8)
	for i in _pools.size():
		if y > _pool_boxes[i].position.y - 1.0 and y < _pool_boxes[i].end.y + 1.0:
			room = minf(room, _from_pool(i, u, y) - 0.8)
	# 오목한 꺾임에서는 바깥 법선이 모인다. 거기서 깊은 등은 스스로 접힌다.
	for k in range(2, _reach.size() - 2):
		var turn := _sides[k - 1].cross(_sides[k])
		if turn > 0.1:
			room = minf(room, absf(u - _reach[k]) + 1.5 / turn)
	return room


# from과 to 사이에서 위아래로 가장 넓게 빈 u
func _widest(from: float, to: float) -> float:
	var best := -INF
	var found := from
	for n in 7:
		var u := lerpf(from, to, (n + 0.5) / 7.0)
		var foot := _level(_foot, u)
		var rim := _level(_rim, u)
		var open := 4.0 * _dice(roundi(u * 10.0), 0, 11)
		for i in 8:
			open += clampf(_room(u, lerpf(foot, rim, (i + 0.5) / 8.0), null), 0.0, 5.0)
		if open > best:
			best = open
			found = u
	return found


# 가장 가까운 아래 돌출부 쪽으로 기우는 정도. 두 돌출부가 한 등으로 이어져 보인다. 없으면 곧게 내려간다.
func _drawn(perch: Perch) -> float:
	var near := 32.0
	var trend := 0.0
	for other in _perches:
		var fall := perch.y - other.y
		var aside := other.u - perch.u
		if fall > perch.root + 3.0 and absf(aside) < 0.7 * fall and Vector2(aside, fall).length() < near:
			near = Vector2(aside, fall).length()
			trend = clampf(aside / fall, -0.5, 0.5)
	return trend


# 벽 좌표의 깊이 ---------------------------------------------------------------

func _line(n: int) -> Line:
	var line := Line.new()
	var u := _us[n]
	line.n = n
	line.u = u
	line.foot = _level(_foot, u)
	line.top = _level(_rim, u)
	line.rim = line.top
	var grade := _grade(_segment(u))
	line.lie = 1.0 / sqrt(1.0 + grade * grade)
	# 꼭대기 중앙은 anchor()가 벽의 표식으로 준다. 아래에서 그 자리가 보이도록 가운데의 벼랑 끝은 선에 붙여 둔다.
	line.brink = clampf(0.8 * (absf(u - _reach[-2] * 0.5) - 1.5), 0.6, BRINK * _scale) * line.lie
	for cracks in _cracks:
		line.bands.append(_band(cracks, line))
	for spur in _spurs:
		if spur.away(u) < 0.01:
			line.tracks.append(_track(n, spur))
	for i in _perches.size():
		var perch := _perches[i]
		var aside := absf(u - perch.u)
		if aside < perch.wide + 0.6:
			line.perches.append(i)
		if aside < perch.half + 5.6:  # 이보다 멀면 _depth()가 돌출부마다 두는 한계가 벽 전체의 한계보다 느슨하다
			line.near.append(perch)
		_still(line, aside - perch.wide - 0.6, perch.y - perch.root, perch.y + HEADROOM + 0.8)
	for view in _views:
		if u > minf(view.from.x, view.to.x) - 11.0 and u < maxf(view.from.x, view.to.x) + 11.0:  # 이보다 멀면 FURTHEST가 더 빡빡하다
			line.views.append(view)
	for rib in _ribs:
		_still(line, rib.away(u), rib.level[-1], rib.level[0])
	for i in _pools.size():
		if u > _pool_boxes[i].position.x and u < _pool_boxes[i].end.x:
			line.pools.append(i)
	return line


static func _still(line: Line, aside: float, low: float, high: float) -> void:
	if aside < 4.0:  # 이보다 멀면 _sway()를 줄이지 않는다
		line.still.append(Vector3(aside, low, high))


# 줄기가 세로줄 n을 지나는 모양. 이 줄에 닿지 않는 마디는 뺀다.
func _track(n: int, spur: Spur) -> Track:
	var track := Track.new()
	track.spur = spur
	var u := _us[n]
	var sink := spur.dip * (u - spur.home)
	var last := spur.level.size() - 1
	var over := false  # 바로 위의 마디 사이가 이 줄에 닿았다
	for i in last + 1:
		var here := spur.rails[i]
		var below := spur.rails[mini(i + 1, last)]
		var under := mini(here.x, below.x) <= n and n <= maxi(here.w, below.w)
		if over or under:
			var name := NODE + 8 * (64 * spur.tag + i)
			track.add(spur.level[i] - sink, spur.node(i, u), name)
			if under:
				var cuts: Array[Vector2] = []  # (두 마디 사이에서 내려간 비율, 모서리)
				for c in 4:
					if (here[c] - n) * (below[c] - n) < 0 and not (c == 2 and here.y == here.z and below.y == below.z):
						cuts.append(Vector2((u - _us[here[c]]) / (_us[below[c]] - _us[here[c]]), c))
				cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
				for cut in cuts:
					var c := int(cut.y)
					var out := lerpf(spur.depth[i], spur.depth[i + 1], cut.x) if c == 1 or c == 2 else 0.0
					track.add(lerpf(spur.level[i], spur.level[i + 1], cut.x) - sink, out, name + 1 + c)
		over = under
	return track


# 금 한 무리가 세로줄을 지나는 자리
func _band(cracks: Cracks, line: Line) -> Band:
	var band := Band.new()
	var u := line.u
	var lift := cracks.dip * (u - _reach[-2] * 0.5)
	# 위로 가며 나오는 금은 얕은 처마, 물러나는 금은 어깨다. 가파른 절리의 어깨는 옆으로도 기울어 있으므로 더 눕힌다.
	# 등의 비탈과 겹쳐도 손발이 닿는 기울기에 남는다.
	var back := minf(0.9 * LEAN_BACK, 0.6 / absf(cracks.dip))
	var i := 0
	while i < cracks.seams.size() - 1 and cracks.seams[i] + lift < line.foot - 20.0:  # 발치에 닿기 전에 다 옮긴 금
		i += 1
	band.base = _swing(cracks, i, u)
	while i < cracks.seams.size():
		var seam := cracks.seams[i] + lift + 2.0 * _scale * _drift(u / 13.0, i, 5 + cracks.salt)
		if seam > line.rim:
			break
		var step := _swing(cracks, i + 1, u) - _swing(cracks, i, u)
		var long := lerpf(1.0, 2.2, 0.5 + 0.5 * _drift(u / 9.0, i, 14 + cracks.salt))  # 같은 금도 어디서는 짧고 어디서는 길다
		band.index.append(i)
		band.seams.append(seam)
		band.steps.append(step)
		band.ramps.append(maxf(absf(step) * long / (0.8 * LEAN_OUT if step > 0.0 else back), 0.01))
		i += 1
	return band


# 금으로 어긋난 면만으로 정해지는 깊이
static func _strata(line: Line, y: float) -> float:
	var depth := 0.0
	for band in line.bands:
		depth += band.depth(y)
	return depth


# 돌출부와 가장자리를 헤아리기 전의 깊이
func _raw(line: Line, y: float) -> float:
	var ridge := 0.0
	var fin := 0.0
	var gully := 0.0
	for track in line.tracks:
		var rise := track.rise(y)
		if track.spur.side < 0.0:
			gully = maxf(gully, rise)
		elif track.spur.fine:
			fin = maxf(fin, rise)
		else:
			ridge = maxf(ridge, rise)
	# 꼭대기의 머리는 목에서부터 13°로 벽에 도로 스민다. 등이 더 나온 자리에서는 등에 묻힌다.
	ridge = maxf(ridge, clampf(line.boss + 0.24 * (line.neck - (line.top - y)), 0.0, line.boss))
	# 발치에서는 잔등을 눕힌다. 길에서 벽으로 곧장 밀고 들어온 몸이 옆으로 선 면을 만나지 않는다.
	fin *= clampf((y - line.foot) / 3.0, 0.25, 1.0)
	var depth := _strata(line, y) + maxf(ridge + 0.4 * fin, fin) - gully
	# 물결은 몸보다 훨씬 길다. 잔 요철은 면마다 명암을 갈라 큰 등과 골을 묻으므로 두지 않는다.
	depth += 0.35 * _scale * _drift(line.u / 14.0, y / 18.0, 1)
	# 젖은 면은 물에 닳아 안으로 갈수록 오목하다. 그 사이의 마른 자리가 등으로 남아 길을 가리키고, 위쪽 끝은 처마가 된다.
	for i in line.pools:
		if y > _pool_boxes[i].position.y and y < _pool_boxes[i].end.y:
			depth -= minf(0.4 * _inside(_pools[i], Vector2(line.u, y)), lerpf(0.5, WET, _scale))
	return depth


# 다각형을 높이 ROW의 띠로 잘라 띠마다 걸치는 u의 (왼쪽 끝, 오른쪽 끝)을 아래에서 위로 적는다.
static func _rows(poly: PackedVector2Array, box: Rect2) -> PackedVector2Array:
	var rows := PackedVector2Array()
	for n in ceili(box.size.y / ROW):
		var low := box.position.y + n * ROW
		var row := Vector2(INF, -INF)
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			var from := maxf(minf(a.y, b.y), low)
			var to := minf(maxf(a.y, b.y), low + ROW)
			if from >= to:  # 띠 밖이거나 누운 변이다. 누운 변의 양 끝은 이웃한 변이 맡는다
				continue
			for y: float in [from, to]:
				var u := remap(y, a.y, b.y, a.x, b.x)
				row = Vector2(minf(row.x, u), maxf(row.y, u))
		rows.append(row)
	return rows


# 젖은 면 i가 고도 y의 띠에서 차지한 (왼쪽 끝, 오른쪽 끝)
func _pool_row(i: int, y: float) -> Vector2:
	var rows := _pool_rows[i]
	return rows[clampi(floori((y - _pool_boxes[i].position.y) / ROW), 0, rows.size() - 1)]


# 젖은 면 i가 고도 y에서 차지한 자리까지 옆으로 떨어진 거리. 안이면 음수다.
func _from_pool(i: int, u: float, y: float) -> float:
	var row := _pool_row(i, y)
	return maxf(row.x - u, u - row.y)


# 다각형 안으로 들어온 거리. 바깥이면 0이다. 물이 빠지는 아래쪽 변에서는 0.4배로 센다. 그래서 홈의 아래 끝은 턱 없이 열리고,
# 발치에서 가파르게 올려다봐도 젖은 면이 턱 뒤로 숨지 않는다.
static func _inside(poly: PackedVector2Array, p: Vector2) -> float:
	if not Geometry2D.is_point_in_polygon(p, poly):
		return 0.0
	var near := INF
	for i in poly.size():
		var q := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
		near = minf(near, p.distance_to(q) - 0.6 * maxf(p.y - q.y, 0.0))
	return near


# 벽 끝의 옆면이 선의 연장 쪽으로 벌어진 거리. back은 모서리에서 바위 쪽으로 물러난 거리다. 꼭대기에서도 둥글게 나오고,
# 어깨로 누우며 넓어져 가운데가 가장 넓고, 발치로 가며 도로 좁아진다. 위에서 보면 모서리부터 비스듬히 벌어졌다가 뒤에서
# 닫힌다. 그래서 벽이 곧게 잘린 판이 아니라 산비탈에서 불거진 바위로 보인다. 지면에 묻히는 맨 뒤의 줄은 제자리에 둔다.
func _wing(line: Line, y: float, back: float) -> float:
	var up := y - line.foot
	var down := line.rim - y
	var end := 0 if line.u < 0.0 else 1
	var bow := sin(PI * back / RETURN)
	var head := BRINK * _scale * lerpf(0.2, 0.5, _dice(end, 1, 12))
	var shoulder := _scale * lerpf(2.0, 7.0, _dice(end, 0, 12))
	# 발치에서는 11°로만 내민다. 벽 끝을 돌아가는 길 위로 몸 높이까지 바위가 나오지 않는다.
	var out := minf(0.8 * _toe + 0.2 * maxf(up - 7.5, 0.0), head + 0.5 * minf(down, shoulder) + 0.14 * maxf(down - shoulder, 0.0))
	out = minf(out + 1.4 * _strata(line, y), WING) * bow  # 같은 금이 돌아 나와 끝선이 켜마다 어긋난다
	return clampf(out, 0.0, minf(_toe + LEAN_OUT * maxf(up - 6.5, 0.0), head * bow + LEAN_BACK * down))


# 데이터의 능각이 이 줄의 고도 y에서 나온 거리. 없으면 0이다.
static func _given(line: Line, y: float) -> float:
	var given := 0.0
	for track in line.tracks:
		if track.spur.given:
			given = maxf(given, track.rise(y))
	return given


# 벼랑 끝에서 head만큼 내려간 자리에서 벽이 나올 수 있는 깊이. 끝에서는 66°로 눕고 아래로 갈수록 선다. 그래서 등의 머리가
# 탁자 모서리로 잘리지 않고 둥글게 물러난다.
func _roll(line: Line, head: float, given: float) -> float:
	var most := line.lip + head * (0.1 + 0.35 / (1.0 + head / (ROLL * _scale)))
	return maxf(most, given) if given > 0.0 else most


# 돌출부의 턱과 뿌리를 뺀 벽면의 깊이. 뒤에 적은 한계가 앞의 모양을 이긴다.
func _depth(line: Line, y: float) -> float:
	var edge := minf(line.u, _reach[-2] - line.u)
	var climbed := maxf(y - line.foot, 0.0)
	y = maxf(y, line.foot)
	if edge < 0.0:
		return _wing(line, y, -edge)
	var depth := _raw(line, y)
	var given := _given(line, y)  # 시선과 돌출부 둘레와 둥근 머리의 한계도 데이터의 능각은 깎지 않는다
	for view in line.views:
		depth = minf(depth, maxf(view.clear(line.u, y), given))
	# 돌출부의 윗면과 머리 위는 벽이 고르다. 몸이 들어가고 바로 아래에서 올려다봐도 턱이 가려지지 않는다.
	# 뿌리 둘레의 벽도 얕게 두어 밑면이 다른 바위에 끊기지 않고 한 덩어리의 그늘로 남는다.
	for perch in line.near:
		var aside := maxf(absf(line.u - perch.u) - perch.half - 0.4, 0.0)
		var up := maxf(y - perch.y - HEADROOM, 0.0)
		var down := maxf(perch.y - 0.3 - y, 0.0)
		var past := maxf(down - perch.root, 0.0)  # 뿌리 끝에서 더 내려간 거리
		depth = clampf(depth, perch.seat - 0.2 - 0.9 * aside - 0.5 * up - 0.03 * down - LEAN_OUT * past,
				maxf(perch.seat + 0.08 + 1.1 * aside + LEAN_OUT * up + 0.12 * down + 0.4 * past, given))
	# 발치 6.5 m는 apron을 침범하지 않고, 꼭대기는 둥글게 물러나되 덮개가 0.8 m 뒤부터 온전하도록 깊이 파지 않는다. 물길 위로
	# 벼랑 끝이 처마처럼 덮이지 않게 바로 아래도 얕게 둔다. 양 끝은 선으로 돌아온다.
	var head := maxf(line.rim - y, 0.0) * line.lie
	depth = minf(depth, _toe + LEAN_OUT * maxf(climbed - 6.5, 0.0))
	depth = minf(depth, _roll(line, head, given))
	depth = clampf(depth, -0.45 - 0.1 * head, line.brink + 0.45 * head)
	depth = clampf(depth, -0.1 - 0.55 * edge, 0.5 * _scale + 0.9 * edge)
	return clampf(depth, DEEPEST, FURTHEST)


# 돌출부가 앉을 깊이와 설 자리를 정한다. 능각 위의 돌출부는 능각이 나온 만큼 더 나온다.
func _settle(perch: Perch) -> void:
	var held := 0.45
	var wall := -INF  # 머리 위로 지나는 데이터의 능각
	for rib in _ribs:
		held = maxf(held, rib.rise(perch.u, perch.y + 1.0))
		for up: float in [0.5, 1.4, 2.3, 3.0]:
			for aside: float in [-BODY, 0.0, BODY]:
				wall = maxf(wall, rib.rise(perch.u + aside, perch.y + up))
	perch.seat = clampf(_raw(_lines[_near(perch.u)], perch.y + 1.0), -0.25, held)
	# 뒤로는 캡슐이 벽에 닿지 않고 앞으로는 윗면이 남는 자리. 능각이 아닌 벽은 _depth()가 seat + 0.08 안에 묶는다.
	# 0.04 m는 둥근 캡슐 바닥이 비탈에 파묻히지 않을 높이다.
	var nose := perch.seat + perch.out
	var nearest := maxf(perch.seat + 0.08, wall) + BODY + 0.27
	if nearest > nose - 0.3:
		push_warning("%s: 바로 위 능각이 튀어나와 윗면에 설 자리가 없다" % perch.id)
	var depth := minf(maxf(nearest, nose - 0.58 * perch.out), nose - 0.3)
	_stands[perch.id] = _world(perch.u, perch.top(0.0, depth) + 0.04, depth)


# 면 -----------------------------------------------------------------------

func _lay_face() -> void:
	var rails: Array[Rail] = []
	for n in _us.size():
		rails.append(_rail(n))
	for n in rails.size() - 1:
		_tri.append_array(_stitch(rails[n], rails[n + 1], _folds[n]))
	_split()
	_lay_cap(rails)


# 세로줄 하나의 꼭짓점을 아래에서 위로 놓는다. 깊이는 줄의 제자리에서 재고 점만 옆으로 흔들므로 모서리가 줄을 벗어나지 않는다.
func _rail(n: int) -> Rail:
	var line := _lines[n]
	if n == 0 or n == _us.size() - 1:
		line.rim -= CAP_DROP
	var marks := _marks(line)
	var us := PackedFloat64Array()
	var depths := PackedFloat64Array()
	for y in marks.y:
		us.append(line.u + _sway(line, y))
		depths.append(_depth(line, y))
	# 줄이 옆으로 기운 만큼 비탈의 기울기가 세로 기울기에 더해진다. 물러나는 쪽은 쉴 수 없는 각도까지 여유가 작아 미리 뺀다.
	for m in range(1, depths.size()):
		depths[m] = minf(depths[m], depths[m - 1] + LEAN_OUT * (marks.y[m] - marks.y[m - 1]))
	for m in range(depths.size() - 2, -1, -1):
		var sag := 0.4 * absf(us[m] - us[m + 1])
		depths[m] = minf(depths[m], depths[m + 1] + LEAN_BACK * (marks.y[m + 1] - marks.y[m]) - sag)

	var rail := Rail.new()
	for m in depths.size():
		var y := marks.y[m]
		var depth := depths[m]
		for i in line.perches:
			var perch := _perches[i]
			var x := line.u - perch.u
			var lip := perch.seat + perch.jut(x, x)
			if marks.names.get(10 * (i + 1) + LIP, -1) == m:
				depth = maxf(depth, lip)
			elif marks.names.get(10 * (i + 1) + BACK, -1) == m:
				y = maxf(perch.top(x, depth), rail.mark[-1] + 0.01)  # 곁의 능각에 턱이 묻힌 자리에서도 순서를 지킨다
			elif y < perch.top(x, lip):
				depth = perch.bulge(x, y, depth)
		rail.add(_put(us[m], y, depth), y)
	rail.names = marks.names
	return rail


# 줄에 점을 놓는다. 돌출부, 큰 줄기, 시선, 절리와 층, 잔등, 꼭대기의 머리 순서이고 남은 사이가 SPOT_GAP보다 길면 나눈다.
func _marks(line: Line) -> Marks:
	var marks := Marks.new(line.foot - FOOTING, line.rim)
	for i in line.perches:
		_mark_perch(marks, line, i)
	for i in line.perches:  # 머리 위를 비운 끝에도 점을 둔다. 여기서부터 다시 나오는 면이 설 자리로 처지지 않는다
		if absf(line.u - _perches[i].u) < _perches[i].reach:
			marks.put(10 * (i + 1) + HEAD, _perches[i].y + HEADROOM, 0.6)
	for track in line.tracks:
		if not track.spur.fine:
			_mark_track(marks, line, track)
	for i in _views.size():
		# 시선이 줄을 건너는 자리에 점을 두어 그 사이의 등이 시선을 넘지 않게 한다. 가파른 시선을 옆줄과 이으면 층이
		# 끊기므로 이웃한 줄끼리 이름을 다르게 쓴다.
		var view := _views[i]
		if (line.u - view.from.x) * (line.u - view.to.x) < 0.0:
			marks.put(VIEW + 2 * i + line.n % 2, remap(line.u, view.from.x, view.to.x, view.from.y, view.to.y), 0.6)
	for k in line.bands.size():
		var band := line.bands[k]
		for i in band.seams.size():
			if absf(band.steps[i]) < 0.15:  # 면이 벽에 스며 금이 드러나지 않는다
				continue
			var name := -SEAM * k - 2 * band.index[i] - 1
			marks.put(name, band.seams[i], 0.6)
			marks.put(name - 1, band.seams[i] + band.ramps[i], 0.3)
	for track in line.tracks:
		if track.spur.fine:
			_mark_track(marks, line, track)
	if line.dome > 0.0:  # 둥근 머리를 두르는 두 선과 그 아래의 목
		marks.put(DOME, line.rim - 0.28 * line.dome, 0.6)
		marks.put(DOME + 1, line.rim - 0.65 * line.dome, 0.6)
		if line.boss > 0.5:
			marks.put(DOME + 2, line.top - line.neck, 0.6)

	# 아래에서 위로 늘어놓으며 사이를 채운다
	var order: Array[Vector2] = []
	for i in marks.y.size():
		order.append(Vector2(marks.y[i], i))
	order.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var spots := PackedFloat64Array()
	var moved := PackedInt32Array()
	moved.resize(order.size())
	for next in order:
		var y := marks.y[int(next.y)]
		if not spots.is_empty():
			var low := spots[-1]
			var parts := maxi(ceili((y - low) / SPOT_GAP), 1)
			for p in range(1, parts):
				spots.append(lerpf(low, y, (p + 0.4 * (_dice(line.n, spots.size(), 6) - 0.5)) / parts))
		moved[int(next.y)] = spots.size()
		spots.append(y)
	for name: int in marks.names.keys():
		marks.names[name] = moved[marks.names[name]]
	marks.y = spots
	return marks


# 돌출부의 턱과 윗면의 안쪽 끝, 이마, 뿌리를 두르는 선과 옆선에 점을 놓는다. 그 안에는 다른 선을 들이지 않는다.
func _mark_perch(marks: Marks, line: Line, i: int) -> void:
	var perch := _perches[i]
	var name := 10 * (i + 1)
	var x := line.u - perch.u
	var way := 1 if x > 0.0 else -1
	var side := name + SIDE + (1 if way > 0 else 0)
	var past := 0.0  # 이 줄이 뿌리에 들기 시작하는 자리. 턱에서 뿌리 끝까지의 비율이다
	var high := 0.0
	if absf(x) <= perch.reach + 0.02:
		var jut := perch.jut(x, x)
		var lip := perch.top(x, perch.seat + jut)
		high = lip
		marks.put(name + LIP, lip, 0.0)
		if jut > 0.15:
			high = perch.top(x, perch.seat)
			marks.put(name + BACK, high, 0.0)
		if jut > 0.3:
			marks.put(name + BROW, minf(lip - 0.3, perch.y - perch.brow), 0.0)
		high += 0.8
		if absf(_us[line.n + way] - perch.u) > perch.reach + 0.02 and marks.names.has(name + LIP):
			marks.names[side] = marks.names[name + LIP]  # 옆선은 턱의 끝에서 시작한다
	else:
		past = (x - way * perch.reach) / (perch.skew + way * perch.reach * perch.flare)
		if past > 1.5:
			return
		past = minf(past, 1.0)  # 다른 줄과 함께 쓰느라 조금 비껴 난 줄도 옆선의 끝으로 삼는다
		high = perch.y - perch.root * past + 0.3
		marks.put(side, high - 0.3, 0.6)
	for k in RINGS.size():
		if RINGS[k] > past - 0.001:
			marks.put(name + RING + k, perch.y - perch.root * RINGS[k], 0.6)
	marks.taken.append(Vector2(perch.y - perch.root + 0.3, high))


# 줄기가 이 줄에서 꺾이는 자리와 모서리가 건너가는 자리에 점을 놓는다. 벽에 스몄거나 더 나온 등에 묻힌 자리는 뺀다.
func _mark_track(marks: Marks, line: Line, track: Track) -> void:
	var last := track.y.size() - 1
	for i in last + 1:
		var out := track.out[i]
		var above := track.out[maxi(i - 1, 0)]
		var below := track.out[mini(i + 1, last)]
		if maxf(out, maxf(above, below)) < FAINT:
			continue
		var bend := above + below  # 줄기의 끝에서는 거기서부터 나오는 만큼 꺾인다
		if i > 0 and i < last:
			bend = absf(out - lerpf(above, below, (track.y[i - 1] - track.y[i]) / (track.y[i - 1] - track.y[i + 1])))
		if bend < 0.12 and not _joined.has(Vector2i(line.n, track.name[i])):
			continue
		if track.spur.fine or _shown(line, track, track.y[i], out):
			marks.put(track.name[i], track.y[i], 0.6)


# 이 줄의 고도 y에서 out만큼 나온 줄기가 벽면을 정하는가. 더 나온 줄기에 묻혔으면 아니다.
static func _shown(line: Line, track: Track, y: float, out: float) -> bool:
	for other in line.tracks:
		if other != track and not other.spur.fine and other.spur.side == track.spur.side and other.rise(y) > out + 0.05:
			return false
	return true


# 세로줄이 옆으로 흔들리는 거리. 이웃한 줄이 함께 기울어 벽을 가르는 곧은 세로선이 남지 않는다.
# 돌출부와 능각, 꼭대기, 양 끝에서는 데이터의 자리를 지킨다. 젖은 면은 점을 옮긴 뒤에 제 다각형대로 잘라 낸다.
func _sway(line: Line, y: float) -> float:
	var calm := minf(minf(line.u, _reach[-2] - line.u) - 1.5, line.rim - y)
	for spot in line.still:
		calm = minf(calm, maxf(spot.x, maxf(spot.y - y, y - spot.z)))
	if calm <= 0.0:
		return 0.0
	return 0.8 * minf(calm / 4.0, 1.0) * _drift(line.u / 9.0, y / 7.0, 7)


# 이웃한 두 줄 사이를 삼각형으로 메운다. folds에 적은 모서리와 이름이 같은 점을 먼저 맞대고 그 사이를 채운다.
# 줄이 뻗는 쪽을 위로 놓고 바깥에서 볼 때 l이 왼쪽이면 앞면이 시계 방향이다.
static func _stitch(l: Rail, r: Rail, folds: Array) -> PackedInt32Array:
	var links: Array = [[], [], [], [], [], []]  # 잇는 차례마다 (l의 점, r의 점)
	for fold: Vector3i in folds:
		if l.names.has(fold.x) and r.names.has(fold.y):
			links[fold.z].append(Vector2i(l.names[fold.x], r.names[fold.y]))
	for name: int in l.names:
		if r.names.has(name):
			links[_rank(name)].append(Vector2i(l.names[name], r.names[name]))
	# 서로 넘나드는 선은 차례가 앞선 것만 잇는다
	var stops: Array[Vector2i] = []
	for group: Array in links:
		for link: Vector2i in group:
			var open := true
			for stop in stops:
				if (stop.x - link.x) * (stop.y - link.y) < 0:
					open = false
					break
			if open:
				stops.append(link)
	stops.append(Vector2i(l.at.size() - 1, r.at.size() - 1))
	stops.sort()  # x, y의 순서다

	var faces := PackedInt32Array()
	var i := 0
	var j := 0
	for stop in stops:
		# 맞댄 두 선 사이에서는 지나온 비율이 가까운 점끼리 잇는다. 선이 기울면 그 사이의 면도 함께 기운다.
		var l_low := l.mark[i]
		var r_low := r.mark[j]
		var l_span := maxf(l.mark[stop.x] - l_low, 1e-6)
		var r_span := maxf(r.mark[stop.y] - r_low, 1e-6)
		while i < stop.x or j < stop.y:
			var left := j == stop.y
			if i < stop.x and j < stop.y:
				left = (absf((l.mark[i + 1] - l_low) / l_span - (r.mark[j] - r_low) / r_span)
						< absf((l.mark[i] - l_low) / l_span - (r.mark[j + 1] - r_low) / r_span))
			var a := l.at[i]
			var b := l.at[i + 1] if left else r.at[j + 1]
			var c := r.at[j]
			if a != b and b != c and c != a:
				faces.append(a)
				faces.append(b)
				faces.append(c)
			if left:
				i += 1
			else:
				j += 1
	return faces


# 같은 이름을 잇는 차례. 돌출부와 시선과 덮개의 꺾임점이 0, 절리가 2, 층이 3, 줄기의 마디가 4, 꼭대기의 머리가 5다.
# 1과 5는 _lay_folds()도 쓴다. 머리를 두르는 선은 다른 모서리를 넘지 않는 자리에만 남는다.
static func _rank(name: int) -> int:
	if name < 0:
		return 2 if name > -SEAM else 3
	if name >= NODE:
		return 4
	return 5 if name >= DOME and name < VIEW else 0


# 꼭대기 -------------------------------------------------------------------

# 벼랑 끝의 높이와 깊이를 줄마다 정한다. 벼랑 끝은 아래의 벽면보다 물러나고 그 사이를 _roll()이 둥글린다. 등이 내민 코와 물길이
# 넘는 안부와 벽의 양 끝은 낮고 그 사이의 마른 머리는 높아, 윗모서리가 한 높이의 곧은 선으로 남지 않는다.
func _lay_crest() -> void:
	var length := _reach[-2]
	var tips: Array[Vector3] = []  # 본벽의 줄마다 벼랑 끝이 놓일 (u, y, depth)
	for line in _lines:
		var u := line.u
		var edge := minf(u, length - u)
		if edge < 0.0:  # 옆면의 윗모서리는 앞 모서리에서 가장 낮고 뒤로 가며 제 고도를 되찾는다
			line.rim -= maxf(0.7 * _worn(u), _gentle(u) * (1.0 + edge / 7.0))
			continue
		var wet := 0.0  # 물길이 꼭대기를 넘는 자리. 물길의 가장자리에서 0, 좁은 목의 가운데나 4 m 안에서 1이다
		for i in line.pools:
			if _pool_boxes[i].end.y > line.top - 0.5:
				var row := _pool_row(i, line.top - 0.5)
				wet = maxf(wet, smoothstep(0.0, clampf(0.5 * (row.y - row.x), 1.0, 4.0), minf(u - row.x, row.y - u)))
		# 벽의 표식이 놓이는 가운데와 물길에는 머리를 내밀지 않는다. 비스듬히 다가오는 길에서도 표식이 보인다.
		line.boss = (BOSS * _scale * smoothstep(-0.6, 0.8, _drift(u / 8.0, 0.0, 18)) * (1.0 - wet)
				* smoothstep(8.0, 16.0, absf(u - length * 0.5)) * smoothstep(1.0, 6.0, edge))
		line.neck = _scale * lerpf(3.5, 8.0, 0.5 + 0.5 * _drift(u / 12.0, 0.0, 19))
		var y := line.top - 1.5
		var out := _raw(line, y)
		var slip := maxf(_scale, 0.4) * lerpf(SLIP.x, SLIP.y, 0.5 + 0.5 * _drift(u / 9.0, 0.0, 16)) + 0.3 * maxf(out, 0.0)
		var least := lerpf(-0.45, -0.1, 0.5 + 0.5 * _drift(u / 4.0, 0.0, 17))
		line.lip = minf(maxf(out - slip, least), line.brink)
		var gap := maxf(out - line.lip, 0.0)
		line.dome = clampf(2.2 * gap + 0.65 * gap * gap, 2.4, 12.0)  # _roll()이 gap만큼 도로 나오는 높이에 가깝다
		out = clampf(minf(out, _roll(line, 0.0, _given(line, y))), -0.45, line.brink)
		var low := maxf(wet, maxf(smoothstep(0.5, 2.0, out), 1.0 - smoothstep(1.0, 5.0, edge)))
		var sunk := maxf(_worn(u), _gentle(u) * lerpf(WORN.x, WORN.y, low))
		tips.append(Vector3(u, line.top - sunk, out))
	# 안쪽 비탈이 걸을 수 있는 기울기에 남지 않는 자리는 덜 낮춘다. 한 줄을 올리면 옆줄의 기울기도 바뀌므로 두 번 훑는다.
	for _pass in 2:
		for i in tips.size():
			var tip := tips[i]
			var most := 0.9 * _slope(tips, i) * (tip.z + CAP[0]) + 0.12 * _worn(tip.x) - CAP_LIFT
			tips[i] = Vector3(tip.x, maxf(tip.y, _lines[_first + i].top - maxf(most, 0.1)), tip.z)
	for i in tips.size():
		_lines[_first + i].rim = tips[i].y


# 벼랑 끝 i에서 안쪽으로 1 m 가는 동안 오를 수 있는 높이. 벼랑 끝이 옆으로 기울거나 비스듬히 물러난 만큼 줄여, 합친 기울기가
# STEEP 안에 남는다. tips는 옆으로 늘어선 (u, y, depth)다.
static func _slope(tips: Array[Vector3], i: int) -> float:
	var slope := SLOPE
	for j: int in [maxi(i - 1, 0), mini(i + 1, tips.size() - 1)]:
		if j == i:
			continue
		var way := tips[j] - tips[i]
		var rise := way.y / way.x
		var skew := way.z / way.x
		var part := 1.0 + skew * skew
		var both := rise * skew
		slope = minf(slope, (sqrt(both * both + part * maxf(STEEP * STEEP - rise * rise, 0.0)) - both) / part)
	return slope


# 암벽의 윗줄을 뒤로 이어 꼭대기를 덮는다. 벼랑 끝을 둥글리는 두 줄 뒤로 선과 나란한 줄이 이어진다.
# 양 끝은 옆면의 윗점을 그대로 쓰므로 모서리가 벌어지지 않는다. 걷는 면이라 젖은 면으로 자르지 않고 바로 grip에 넣는다.
func _lay_cap(rails: Array[Rail]) -> void:
	var left := CAP.size()  # 옆면에서 모서리에 가장 가까운 줄의 순번
	var right := rails.size() - 1 - left
	var edge := Rail.new()
	for n in range(left, right + 1):
		var v := rails[n].at[-1]
		edge.add(v, _spot[v].x, _knot(_spot[v].x))
	var rows: Array[Rail] = [edge]
	rows.append_array(_wear(edge))
	for ring in CAP.size() + 1:
		var row := Rail.new()
		var buried := ring == CAP.size()  # 마지막 줄은 옆면이 없어 양 끝에서 앞줄에 모인다
		row.add(rows[-1].at[0] if buried else rails[left - 1 - ring].at[-1], edge.mark[0])
		_lay_ring(row, ring)
		row.add(rows[-1].at[-1] if buried else rails[right + 1 + ring].at[-1], edge.mark[-1])
		rows.append(row)
	for i in range(1, rows.size()):
		var faces := _stitch(rows[i], rows[i - 1], [])
		for v in faces:
			_grip.append(_at[v])
		if i < 4:  # 꼭대기 고도보다 낮은 자리다. point()가 이 면도 찾는다
			_tri.append_array(faces)


# 벼랑 끝에서 덮개의 첫 줄까지 오르는 비탈을 나누는 두 줄. 비탈은 끝에서 가장 가파르고 안으로 갈수록 눕는 볼록한 곡선이라
# 탁자의 모서리 대신 닳은 머리가 남는다. 그대로 걸어 넘고, 끝에는 벽을 보고 돌아 내려설 모서리가 있다. 벽 양 끝에서는 벼랑 끝에 모인다.
func _wear(edge: Rail) -> Array[Rail]:
	var tips: Array[Vector3] = []
	for v in edge.at:
		tips.append(_spot[v])
	var outer := Rail.new()
	var inner := Rail.new()
	for i in tips.size():
		var tip := tips[i]
		var a := edge.at[i]
		var b := a
		var most := 0.6 * minf(tip.x, _reach[-2] - tip.x)
		if most > 0.3:
			var run := tip.z + CAP[0]
			var rise := maxf(_level(_rim, tip.x) - 0.12 * _worn(tip.x) + CAP_LIFT - tip.y, 0.0)  # 첫 줄은 _put_cap()이 이 고도에 놓는다
			var curve := clampf(_slope(tips, i) * run / maxf(rise, 0.01), 1.0, 2.8)  # 1이면 곧은 비탈이다
			var near := (0.42 + 0.1 * run) * lerpf(0.93, 1.07, _dice(i, 0, 21))
			var far := near + minf(0.5 + 0.17 * run, 0.4 * run) * lerpf(0.93, 1.07, _dice(i, 1, 21))
			near = minf(near, 0.45 * most)
			far = minf(far, most)
			# 두 줄을 옆으로 0.07 m씩 어긋나게 둔다. 선과 직각으로 늘어선 검사 광선이 모서리를 따라가지 않는다
			a = _put(tip.x + 0.07, tip.y + rise * (1.0 - pow(1.0 - near / run, curve)), tip.z - near)
			b = _put(tip.x - 0.07, tip.y + rise * (1.0 - pow(1.0 - far / run, curve)), tip.z - far)
		outer.add(a, tip.x, _knot(tip.x))
		inner.add(b, tip.x, _knot(tip.x))
	return [outer, inner]


# u에 놓인 꺾임점의 번호. 양 끝을 뺀 꺾임점이 아니면 0이다.
func _knot(u: float) -> int:
	for k in range(2, _reach.size() - 2):
		if absf(u - _reach[k]) < 0.001:
			return k
	return 0


# 선과 나란한 덮개의 한 줄. 지면의 꼭대기 띠는 가장 가까운 선의 고도를 따르므로 그 고도가 꺾이는 자리마다 점을 둔다.
func _lay_ring(rail: Rail, ring: int) -> void:
	var back := _behind(ring)
	for k in range(1, _sides.size() - 1):
		var from := _mitre(k, back)
		var to := _mitre(k + 1, back)
		var along := (_knots[k + 1] - _knots[k]).normalized()
		var long := from.distance_to(to)
		var near := _kink(k, back)
		var far := long - _kink(k + 1, back)
		var stops: Array[float] = [near, far]
		for n in range(1, ceili((far - near) / 5.0)):
			stops.append(lerpf(near, far, n / ceilf((far - near) / 5.0)))
		stops.sort()
		if k > 1:
			var bend := _grade(k) - _grade(k - 1)
			if _hollow(k):  # 쐐기가 격자 한 칸보다 좁으면 곁의 꺾임이 모서리까지 지면을 띄운다
				bend = maxf(_grade(k), -_grade(k - 1)) * clampf(1.0 - near / 2.12, 0.0, 1.0)
			_put_cap(rail, from, _reach[k], ring, k, bend)
		var last := 0.0
		for stop in stops:
			if stop - last < 0.4 or stop > long - 0.4:
				continue
			last = stop
			var p := from.move_toward(to, stop)
			var swell := 0.0
			if stop == near and _hollow(k):
				swell = _grade(k)
			elif stop == far and _hollow(k + 1):
				swell = -_grade(k)
			_put_cap(rail, p, clampf(_reach[k] + (p - _knots[k]).dot(along), _reach[k], _reach[k + 1]), ring, 0, swell)


# 덮개의 줄이 선 뒤로 떨어진 거리. 마지막 줄은 지면 속에 묻힌다.
static func _behind(ring: int) -> float:
	return CAP[ring] if ring < CAP.size() else RETURN + HEM.x


# 꺾임점 k가 오목한가. 벽의 양 끝은 꺾임으로 치지 않는다.
func _hollow(k: int) -> bool:
	return k > 1 and k < _sides.size() - 1 and _sides[k - 1].cross(_sides[k]) > 0.0


# 꺾임점 k의 뒤에서 고도가 꺾이는 자리까지, 덮개의 모서리에서 잰 거리.
# 오목한 꺾임의 뒤는 두 변의 수선 사이가 꺾임점의 고도로 평평하다. 볼록한 꺾임의 뒤는 두 변의 고도가 이등분선에서 만난다.
# 벽 양 끝에서는 묻힌 마지막 줄이 1 m 안에 제 깊이를 얻게 한다.
func _kink(k: int, back: float) -> float:
	if k == 1 or k == _sides.size() - 1:
		return 1.0
	var a := _sides[k - 1]
	var b := _sides[k]
	if _hollow(k):
		return back * a.cross(b) / (1.0 + a.dot(b))
	return 2.3 / sqrt((1.0 + a.dot(b)) * 0.5)


# swell은 p에서 옆으로 1 m 가는 동안 꼭대기 띠가 오르는 높이다. 고도가 거기서 꺾여 오르면 1.5 m 격자의 지면은 모서리를
# 따르지 못하고 그 위로 뜬다. 뜨는 높이는 격자 대각선의 1/4에 오르는 정도를 곱한 값까지다.
func _put_cap(rail: Rail, p: Vector2, u: float, ring: int, knot: int, swell: float) -> void:
	var ground := _rim_behind(p)
	var jump := ground.z - ground.y
	var y := ground.x
	if ring == 0:  # 지면이 아직 발치에 있는 자리라 벼랑 끝 쪽으로 조금 기울인다
		y = (ground.y + ground.z) * 0.5 - 0.12 * _worn(u)
	elif ring < 3:
		y = ground.z + minf(jump, 0.1) + clampf(swell * 0.53, 0.0, 0.5)
	elif jump > 0.05:
		# 볼록한 꺾임의 뒤에서 지면은 낮은 고도와 높은 고도 사이를 한 칸에 건넌다. 덮개는 높은 쪽을 덮은 채 고르게
		# 내려가 낮은 쪽 밑에 묻히므로 어느 쪽에서도 턱이 드러나지 않는다.
		y = lerpf(ground.z, ground.y - 0.2, (_behind(ring) - CAP[2]) / (RETURN + HEM.x - CAP[2]))
	elif ring > 3:
		y -= CAP_DROP + (HEM.y if ring > 4 else 0.0)
	if ring < 4:
		y += CAP_LIFT
	_spot.append(Vector3(u, y, -p.distance_to(_on_line(u))))
	_at.append(Vector3(p.x, y, p.y))
	rail.add(_at.size() - 1, u, knot)


# 꺾임점 k에서 이어진 두 변의 뒤로 똑같이 back만큼 떨어진 점. 양 끝에서는 옆면을 빼고 본벽만 본다.
# 8 m 변이 40°씩 꺾여도 10 m 뒤의 줄이 뒤집히지 않는다.
func _mitre(k: int, back: float) -> Vector2:
	var a := _sides[maxi(k - 1, 1)]
	var b := _sides[mini(k, _sides.size() - 2)]
	return _knots[k] - (a + b) * back / (1.0 + a.dot(b))


# 벽 뒤 p에서 꼭대기 띠의 고도. x는 가장 가까운 변의 고도이고, y와 z는 지면 격자 한 칸이 걸칠 수 있는 이웃 변까지
# 셈한 낮은 고도와 높은 고도다. 고도가 이어지는 곳에서는 셋이 같다.
func _rim_behind(p: Vector2) -> Vector3:
	var gaps := PackedFloat64Array()
	var levels := PackedFloat64Array()
	var firm: Array[bool] = []  # 수선의 발이 변의 안쪽에 있다
	var best := 0
	for k in range(1, _sides.size() - 1):
		var q := Geometry2D.get_closest_point_to_segment(p, _knots[k], _knots[k + 1])
		var t := _knots[k].distance_to(q) / _knots[k].distance_to(_knots[k + 1])
		gaps.append(p.distance_to(q))
		levels.append(lerpf(_rim[k], _rim[k + 1], t))
		firm.append(t > 0.001 and t < 0.999)
		if gaps[-1] < gaps[best] - 0.0001:
			best = gaps.size() - 1
	var ground := Vector3(levels[best], levels[best], levels[best])
	for i in gaps.size():
		# 이등분선에서 2.2 m 안. 1.5 m 격자의 대각선이다.
		if firm[i] and gaps[i] < gaps[best] + 2.2 * _sides[i + 1].distance_to(_sides[best + 1]):
			ground.y = minf(ground.y, levels[i])
			ground.z = maxf(ground.z, levels[i])
	return ground


# 젖은 면과 찾기 --------------------------------------------------------------

# 삼각형을 slick 다각형의 변에서 잘라 안쪽은 젖은 벽, 바깥쪽은 잡히는 벽으로 보낸다.
func _split() -> void:
	var pools: Array[PackedVector2Array] = []  # 볼록 조각. 반시계 방향이라 변의 왼쪽이 안이다
	var frames: Array[Rect2] = []
	for whole in _pools:
		for pool in Geometry2D.decompose_polygon_in_convex(whole):
			pools.append(pool)
			frames.append(_box(pool))
	for t in range(0, _tri.size(), 3):
		var dry: Array[PackedInt32Array] = [_tri.slice(t, t + 3)]
		var box := _box_of(t)
		for p in pools.size():
			if not box.intersects(frames[p], true):
				continue
			var pool := pools[p]
			var rest: Array[PackedInt32Array] = []
			for shard in dry:
				var wet := shard
				var trimmed: Array[PackedInt32Array] = []
				for i in pool.size():
					var halves := _cut(wet, pool[i], pool[(i + 1) % pool.size()])
					wet = halves[0]
					if halves[1].size() >= 3:
						trimmed.append(halves[1])
					if wet.size() < 3:
						break
				if wet.size() < 3:
					rest.append(shard)  # 다각형에 닿지 않았으니 자르지 않은 채로 둔다
				else:
					rest.append_array(trimmed)
					_lay(_slick, wet)
			dry = rest
		for shard in dry:
			_lay(_grip, shard)


# 볼록 조각을 직선 a→b의 왼쪽과 오른쪽으로 나눈다. 새 점은 늘 왼쪽 점에서 오른쪽 점으로 보간한다.
# 이웃 삼각형도 똑같은 점을 얻으므로 이음매가 벌어지지 않는다.
func _cut(shard: PackedInt32Array, a: Vector2, b: Vector2) -> Array[PackedInt32Array]:
	var left := PackedInt32Array()
	var right := PackedInt32Array()
	for i in shard.size():
		var here := shard[i]
		var next := shard[(i + 1) % shard.size()]
		var s := _beside(here, a, b)
		var e := _beside(next, a, b)
		if s >= 0.0:
			left.append(here)
		if s <= 0.0:
			right.append(here)
		if s * e < 0.0:
			var seam := _between(here, next, s / (s - e)) if s > 0.0 else _between(next, here, e / (e - s))
			left.append(seam)
			right.append(seam)
	return [left, right]


# 꼭짓점이 직선 a→b에서 왼쪽으로 떨어진 거리. 0.1 mm 안이면 선 위로 본다.
func _beside(v: int, a: Vector2, b: Vector2) -> float:
	var gap := (b - a).normalized().cross(_flat(v) - a)
	return 0.0 if absf(gap) < 1e-4 else gap


func _between(from: int, to: int, weight: float) -> int:
	_spot.append(_spot[from].lerp(_spot[to], weight))
	_at.append(_at[from].lerp(_at[to], weight))
	return _at.size() - 1


func _flat(v: int) -> Vector2:
	return Vector2(_spot[v].x, _spot[v].y)


static func _box(points: PackedVector2Array) -> Rect2:
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	return box


# _tri의 t번에서 시작하는 삼각형이 벽 좌표에서 차지하는 네모
func _box_of(t: int) -> Rect2:
	return Rect2(_flat(_tri[t]), Vector2.ZERO).expand(_flat(_tri[t + 1])).expand(_flat(_tri[t + 2]))


# 볼록 조각을 부채꼴로 나눠 faces에 더한다.
func _lay(faces: PackedVector3Array, shard: PackedInt32Array) -> void:
	for i in range(1, shard.size() - 1):
		faces.append(_at[shard[0]])
		faces.append(_at[shard[i]])
		faces.append(_at[shard[i + 1]])


# 삼각형을 벽 좌표의 칸에 나눠 담는다. 꺾임 둘레에서 면이 조금 휘어 보이는 만큼 u 쪽에 여유를 둔다.
func _index() -> void:
	for t in range(0, _tri.size(), 3):
		var box := _box_of(t)
		for i in range(floori((box.position.x - 0.4) / BIN), floori((box.end.x + 0.4) / BIN) + 1):
			for j in range(floori((box.position.y - 0.01) / BIN), floori((box.end.y + 0.01) / BIN) + 1):
				var key := Vector2i(i, j)
				if not _bins.has(key):
					_bins[key] = []
				var bin: Array = _bins[key]
				bin.append(t)


# 벽 앞에서 (u, y)를 마주 볼 때 꼭짓점이 놓인 자리. x는 오른쪽, y는 위, z는 바깥으로 나온 거리다.
func _seen(v: int, base: Vector2, out: Vector2, y: float) -> Vector3:
	var from := Vector2(_at[v].x, _at[v].z) - base
	return Vector3(from.dot(Vector2(out.y, -out.x)), _at[v].y - y, from.dot(out))


func _attach(piece: Node3D, kind: String, layers: int, faces: PackedVector3Array) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var body := StaticBody3D.new()
	body.name = kind
	body.collision_layer = layers
	body.collision_mask = 0
	body.set_meta("id", _id)
	body.set_meta("kind", kind)
	body.add_child(holder)
	piece.add_child(body)
