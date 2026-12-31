extends RefCounted
## 산불이 지나간 자리. J는 타지 않았다. K는 재 너머 L에서 넘어온 불이 위에서부터 혀처럼 내려오다 골 중턱에서 멎었고,
## 그 아래 두 군데는 바람에 날린 불티가 먼저 떨어져 작게 탔다. L은 어귀에서 응달길 오른쪽을 따라 바깥 사면 하나가
## 발치부터 능선까지 한 덩어리로 싹 탔고(ZONE), 길 건너 안쪽 산과 양달 쪽에는 가을이 그대로 남았다.
## 땅의 물감, 풀, 나무가 모두 이 한 장을 읽으므로 셋이 어긋나지 않는다.
## 길은 불을 끊는다. 길섶 몇 걸음에는 마른 풀이 남아, 잿빛 비탈에서도 갈 길과 퇴로가 금빛 띠로 이어진다.
## 지형, 충돌, 심은 자리의 표는 읽기만 한다. 탄 나무는 줄이거나 옮기지 않고 제 자리에 제 크기의 줄기와 가지로 선다.

const Grid := preload("res://art/shared/stream_grid.gd")
const Thicket := preload("res://art/shared/shrubs/thicket.gd")
const SNAG := preload("res://art/shared/season/dusk/snag.gdshader")
const Coals := preload("res://art/shared/season/dusk/coals.gd")
# 불의 큰 꼴. 높이 x 아래에서는 z까지, y 위에서는 w까지 탄다. 맵 밖은 light.gdshaderinc의 dusk_blaze()가 같은 식으로 잇는다.
# x가 y보다 크면 불의 꼴을 ZONE이 정한다. 그때 맵 밖은 맵의 끝을 그대로 잇는다.
const BLAZE := {"k": Vector4(24.0, 230.0, -0.80, 0.62), "l": Vector4(1.0, 0.0, 0.0, 0.0)}
# 남김없이 탄 구역의 테두리 [x, z]. L의 어귀를 태우고 l_f1의 동쪽, 결투터 l_p1의 북쪽, l_dark의 북쪽을 지나 서쪽 끝까지 간다.
# 나머지 두 변은 능선 너머 맵의 끝이다. 땅의 먹(ink_l.res)도 같은 테두리 안에 그었다(tools/woodland/scroll.py).
const ZONE := {"l": [[340, 160], [312, 150], [302, 140], [293, 133], [282, 126], [271, 119], [259, 112], [254, 102], [258, 92], [270, 86], [279, 80],
	[290, 58], [281, 34], [263, 16], [258, -8], [269, -30], [275, -54], [278, -78], [268, -100], [258, -120], [242, -130], [228, -132], [221, -139], [211, -147], [190, -151], [174, -144], [160, -143], [146, -140],
	[128, -132], [104, -148], [80, -160], [54, -158], [30, -146], [6, -142], [-18, -152], [-44, -158], [-70, -151], [-94, -140], [-118, -134], [-140, -128],
	[-156, -116], [-166, -99], [-170, -88], [-190, -92], [-214, -78], [-244, -84], [-284, -90], [-320, -84], [-370, -84], [-370, -266], [340, -266]]}
# 불티가 먼저 떨어져 탄 자리. [x, z, 반지름(m)]. K의 서쪽 오름길에서 첫 조짐이 되고, 그 위 선반에서 한 번 더 크게 보인다
const SPARKS := {"k": [Vector3(-103, 192, 17), Vector3(-101, 88, 27), Vector3(-137, 137, 13)]}
const EDGE := 0.16 # 불길이 잦아드는 폭. light.gdshaderinc와 같은 값이다
const VERGE := Vector2(1.8, 4.4) # 길 가운데에서 이만큼(m)까지는 타지 않고, 그 밖에서 다 탄다
const LEFT := {"k": 0.20, "l": 0.05} # 탄 자리에 그루터기로 남는 풀의 몫
# 탄 나무의 갈래. 앞의 몫은 가지째 서 있고, 다음은 허리가 부러졌고, 나머지는 밑동과 쓰러진 통나무다.
const STAND := {"k": Vector2(0.62, 0.84), "l": Vector2(0.50, 0.78)}
const REEDS := {"k": 0.50, "l": 0.0} # 탄 자리에 보충해 심은 억새 가운데 살아남은 몫
const LITTER := {"k": 0.20, "l": 0.16} # 나무가 없던 탄 비탈 한 칸에 옛 그루터기나 통나무가 남은 몫
const PLOT := 9.0
# 산이 타기 전의 숲. 재만 남은 비탈 한 칸(GROVE m)에 제 크기로 선 채 탄 나무가 남은 몫과, 그 나무의 갈래.
# 고르게 흩지 않는다. 몇 그루씩 모여 검은 뼈대로 서고, 무리 사이는 재만 남은 빈 비탈이다.
const GROVE := 10.5
const GHOSTS := {"k": 0.26, "l": 0.90}
const KINDS := ["oak", "pine", "oak", "hornbeam", "maple", "pine", "zelkova"]
const BLOCK := 38.0 # 잔해를 묶는 칸. grove의 돌과 같다
const SLIM := ["hornbeam", "zelkova", "willow"] # 뿌리 맞춤을 weathered.gdshader에서 받는 나무
const FIRM := {"snag": 1.2, "rest": 0.9} # 새로 놓는 고사목과 잔해가 설 수 있는 가장 가파른 땅(m/m)
const CLING := 1.5 # 남김없이 탄 구역은 발치부터 벼랑처럼 선다. 거기서는 이만큼 가파른 데까지 고사목이 매달려 선다
const TRIES := 24 # 첫 자리가 벼랑, 돌, 관목에 걸리면 조금씩 넓혀 가며 찾아보는 횟수. 끝내 없으면 놓지 않는다

var map: String
var blaze: Vector4
var zone := PackedVector2Array() # 남김없이 탄 구역. L에만 있다
var frame: Rect2
var size: Vector2i
var bytes: PackedByteArray # 탄 정도. 2 m 칸
var texture: ImageTexture
var snags := {} # 칸 → {나무 열쇠: [자세]}. grove의 tree_rows와 같은 꼴이지만 잎이 없다
var broken := {} # 묶음 칸 → {잔해 열쇠: [자세]}
var counts := {"snag": 0, "broken": 0, "stump": 0, "log": 0}
var coals # 아직 꺼지지 않은 잔불. coals.gd의 HEAT에 적힌 맵에만 있다

var _host
var _fixed: Array[Vector2] = []
var _fallen := [] # 밑동만 남은 나무의 [자리, 쓰러진 쪽]. 나무의 표가 다 갈린 다음에 눕힌다
var _spots: Array[Vector2] = [] # 잔해가 이미 놓인 자리
var _blocks := {} # 칸 → [[자리, 반지름]]. 돌과 관목
var _bends := {} # 통나무마다 끝이 휜 만큼 [위로, 옆으로]
var _tips := {} # 나무 열쇠 → 산비탈에 먼저 닿을 가지 끝
var _near := Grid.new()
var _far := {}
var _focus := Vector2i.MAX
var _bark := {}
var _meshes := {}


func _init(index: String, host) -> void:
	map = index
	blaze = BLAZE[index]
	for p: Array in ZONE.get(index, []):
		zone.append(Vector2(p[0], p[1]))
	_host = host
	frame = host.bounds
	_measure(host.stage.data.floors, host.ground)
	for row: Dictionary in host.stage.data.solids:
		if row.kind == "pine":
			for spot: Array in row.at:
				_fixed.append(Vector2(spot[0], spot[2]))
	_survey()
	if map in Coals.HEAT:
		coals = Coals.new(map, frame)


# ---- 불의 지도 ------------------------------------------------------------------

## 불길의 세기 0..1. K에서는 비탈을 타고 오르내린 혀 모양의 얼룩이고, L에서는 구역 안이 남김없이 1이다.
func heat(p: Vector2, y: float) -> float:
	if not zone.is_empty(): # 길을 따르지 않는 데서도 자로 그은 금이 되지 않게 테두리를 흔든다
		var sway := Vector2(sin(0.21 * p.y + 0.6) + 0.7 * sin(0.47 * p.y + 0.13 * p.x + 2.2), sin(0.19 * p.x + 1.4) + 0.7 * sin(0.43 * p.x - 0.11 * p.y + 0.4))
		var share := 0.0
		for z in range(-1, 2):
			for x in range(-1, 2):
				share += float(Geometry2D.is_point_in_polygon(p + 1.9 * sway + 3.4 * Vector2(x, z), zone)) / 9.0
		return share
	var tongue := (sin(0.043 * p.x + 0.021 * p.y + 0.6) + 0.80 * sin(0.037 * p.y - 0.029 * p.x + 2.1)
		+ 0.55 * sin(0.093 * p.x + 0.071 * p.y) + 0.35 * sin(0.19 * p.y - 0.15 * p.x + 0.9)) / 2.7
	return smoothstep(-EDGE, EDGE, lerpf(blaze.z, blaze.w, smoothstep(blaze.x, blaze.y, y)) - tongue)


## 큰 꼴은 4 m로 재어 2 m로 펴고, 길섶만 2 m로 끊는다. 재가 모이는 오목한 데도 같은 높이에서 함께 잰다.
func _measure(floors: Array, ground) -> void:
	var half := Vector2i((frame.size / 4.0).ceil())
	size = half * 2
	var step := frame.size / Vector2(size)
	var land := PackedFloat32Array()
	land.resize(half.x * half.y)
	var hot := PackedFloat32Array()
	hot.resize(half.x * half.y)
	for z in half.y:
		for x in half.x:
			var p := frame.position + (Vector2(x, z) * 2.0 + Vector2.ONE) * step
			var y: float = ground.height(p.x, p.y)
			land[z * half.x + x] = y
			hot[z * half.x + x] = heat(p, y)
			for spark: Vector3 in SPARKS.get(map, []):
				var off := p.distance_to(Vector2(spark.x, spark.y)) / spark.z
				if off < 1.5:
					off += 0.16 * sin(0.31 * p.x + 0.11 * p.y) + 0.12 * sin(0.37 * p.y - 0.23 * p.x)
					hot[z * half.x + x] = maxf(hot[z * half.x + x], 1.0 - smoothstep(0.78, 1.10, off))
	var coarse := PackedByteArray()
	coarse.resize(half.x * half.y * 2)
	for z in half.y:
		for x in half.x:
			var k := z * half.x + x
			var round_ := (land[z * half.x + maxi(x - 2, 0)] + land[z * half.x + mini(x + 2, half.x - 1)]
				+ land[maxi(z - 2, 0) * half.x + x] + land[mini(z + 2, half.y - 1) * half.x + x]) * 0.25
			coarse[k * 2] = int(255.0 * hot[k])
			coarse[k * 2 + 1] = int(255.0 * clampf(0.5 + 0.28 * (round_ - land[k]), 0.0, 1.0))
	var image := Image.create_from_data(half.x, half.y, false, Image.FORMAT_RG8, coarse)
	image.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
	var both := image.get_data()
	bytes.resize(size.x * size.y)
	for k in bytes.size():
		bytes[k] = both[k * 2]

	var gap := PackedFloat32Array()
	gap.resize(bytes.size())
	gap.fill(99.0)
	var reach := VERGE.y + 3.0
	for row: Dictionary in floors:
		if not row.has("pts"):
			continue
		var aside := 0.0 if row.kind == "trail" else 1.2 # 칠한 길이 아닌 골과 선반에는 풀섶이 조금 좁게 남는다
		for i in range(1, row.pts.size()):
			var a := Vector2(row.pts[i - 1][0], row.pts[i - 1][2])
			var b := Vector2(row.pts[i][0], row.pts[i][2])
			var lo := Vector2i(((a.min(b) - frame.position - Vector2.ONE * reach) / step).floor()).max(Vector2i.ZERO)
			var hi := Vector2i(((a.max(b) - frame.position + Vector2.ONE * reach) / step).ceil()).min(size)
			for z in range(lo.y, hi.y):
				for x in range(lo.x, hi.x):
					var p := frame.position + (Vector2(x, z) + Vector2(0.5, 0.5)) * step
					var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) + aside
					var k := z * size.x + x
					if d < gap[k]:
						gap[k] = d
	for k in gap.size():
		if gap[k] < reach:
			var p := frame.position + (Vector2(k % size.x, k / size.x) + Vector2(0.5, 0.5)) * step
			var ragged := 1.5 * (sin(0.61 * p.x + 0.37 * p.y) + 0.8 * sin(0.53 * p.y - 0.44 * p.x + 1.3))
			bytes[k] = int(bytes[k] * smoothstep(VERGE.x, VERGE.y, gap[k] + ragged))
			both[k * 2] = bytes[k]
	texture = ImageTexture.create_from_image(Image.create_from_data(size.x, size.y, false, Image.FORMAT_RG8, both))


func at(p: Vector2) -> float:
	var c := Vector2i(((p - frame.position) / frame.size * Vector2(size)).floor()).clamp(Vector2i.ZERO, size - Vector2i.ONE)
	return bytes[c.y * size.x + c.x] / 255.0


static func _luck(p: Vector2, salt: int) -> float:
	return float(hash(Vector3i(roundi(p.x * 64.0), roundi(p.y * 64.0), salt)) & 0xffff) / 65536.0


# ---- 풀 ------------------------------------------------------------------------

## 이 포기의 키에 곱하는 값. 탄 자리의 풀은 거의 사라지고 짧은 그루터기만 남는다. 0이면 세우지 않는다.
func crop(p: Vector2, f: float) -> float:
	var b := at(p)
	if b < 0.18:
		return 1.0
	# 남은 그루터기도 고르게 점을 찍지 않고 몇 포기씩 모인다
	var clump := clampf(0.55 + 0.9 * sin(0.57 * p.x + 0.31 * p.y) + 0.8 * sin(0.49 * p.y - 0.38 * p.x + 1.9), 0.12, 2.1)
	if fposmod(61.7 * f, 1.0) > lerpf(1.0, LEFT[map] * clump, smoothstep(0.24, 0.62, b)):
		return 0.0
	return lerpf(1.0, 0.62, smoothstep(0.24, 0.62, b))


## 보충해 심은 포기(art/shared/edge)에서 탄 자리의 것을 솎는다. 억새는 몇 무리가 살아남아 금빛으로 서고,
## 나머지는 crop()과 같은 몫만 남는다. 자리로만 정하므로 가까운 칸과 먼 칸에서 같은 포기가 남는다.
func graze(tables: Dictionary, report: Dictionary = {}, live: Dictionary = {}) -> void:
	for key: String in tables.keys():
		var kind := key.get_slice("_", 0)
		var kept := []
		for t: Transform3D in tables[key]:
			var p := Vector2(t.origin.x, t.origin.z)
			var b := at(p)
			var share := 1.0
			if b > 0.18:
				var herd := 0.55 + 0.9 * sin(0.23 * p.x + 0.13 * p.y) + 0.8 * sin(0.19 * p.y - 0.16 * p.x + 1.9)
				share = lerpf(1.0, (REEDS[map] if kind == "silver" else LEFT[map]) * clampf(herd, 0.1, 2.0), smoothstep(0.24, 0.62, b))
			if _luck(p, 31) < share:
				kept.append(t)
		var gone: int = tables[key].size() - kept.size()
		if gone == 0:
			continue
		if kept.is_empty():
			tables.erase(key)
		else:
			tables[key] = kept
		for sheet: Dictionary in [report, live]:
			if sheet.has(kind):
				sheet[kind] -= gone


# ---- 나무 -----------------------------------------------------------------------

## 이 나무가 탔으면 맡고 true를 돌려준다. 충돌이 있는 소나무는 산 나무로 남고 셰이더가 그을린 자국만 입힌다. L의 구역 안에는 그런 나무가 없다.
func take(key: String, tree: Transform3D) -> bool:
	var foot := Vector2(tree.origin.x, tree.origin.z)
	if at(foot) < 0.42 + 0.30 * _luck(foot, 1):
		return false
	if _fixed.any(func(spot: Vector2) -> bool: return spot.distance_squared_to(foot) < 0.1):
		return false
	var luck := _luck(foot, 2)
	var share: Vector2 = STAND[map]
	var kind := "snag" if luck < share.x else ("trunk" if luck < share.y else "stump")
	# 낮은 밑동은 벼랑 끝에서 바위 조각으로 보인다. 그런 자리와 앉힐 수 없는 자리의 나무는 서 있던 그대로 탄다
	if kind == "snag" or kind == "stump" and not _firm(foot, FIRM.rest) or not _leave(kind, foot, TAU * _luck(foot, 3)):
		snags.get_or_add(Vector2i((foot / Grid.SIZE).floor()), {}).get_or_add(key, []).append(tree)
		counts.snag += 1
	elif kind == "stump":
		_fallen.append([foot, TAU * _luck(foot, 4)])
	return true


# ---- 땅에 앉히기 -----------------------------------------------------------------
# 높이는 모두 충돌 삼각형(ground.height)에서 읽는다. 산 나무의 자세는 뿌리를 맞추려고 땅에 깊이 묻은 것이라 잔해에 쓰면 통째로 묻힌다.

const STUMPS := [0.42, 0.62, 0.86] # 밑동의 키(m)
const TRUNKS := [2.5, 3.5, 4.9] # 부러진 줄기의 키(m)
const LOGS := [4.4, 5.8, 7.2] # 통나무의 길이(m)

static func _girth(kind: String, own: int) -> float:
	return {"stump": 0.33 - 0.02 * own, "trunk": 0.27 + 0.03 * own, "log": 0.20 + 0.03 * own}[kind]


## 밑동이나 부러진 줄기를 앉힌다. 비탈에서 잘린 면이 묻히면 한 단계 큰 것으로 바꾸고, 그래도 묻히면 놓지 않는다.
func _leave(kind: String, foot: Vector2, turn: float) -> bool:
	for own in range(int(3.0 * _luck(foot, 5)), 3):
		var y := _seat(foot, STUMPS[own] - 0.20 if kind == "stump" else TRUNKS[own] - 0.62, _girth(kind, own))
		if is_nan(y):
			continue
		broken.get_or_add(Vector2i((foot / BLOCK).floor()), {}).get_or_add("%s_%d" % [kind, own], []).append(
			Transform3D(Basis(Vector3.UP, turn), Vector3(foot.x, y, foot.y)))
		_spots.append(foot)
		counts["stump" if kind == "stump" else "broken"] += 1
		return true
	return false


## 앉을 높이. 낮은 쪽은 벌어진 뿌리가 땅에 박히고(그물의 밑은 0.45 m 아래다) 높은 쪽은 rim이 땅 위로 나와야 한다. 못 앉으면 NAN이다.
func _seat(foot: Vector2, rim: float, thick: float) -> float:
	var here: float = _host.ground.height(foot.x, foot.y)
	var low := here
	var high := here
	for i in 12:
		var way := Vector2.from_angle(TAU * i / 12.0) * thick
		low = minf(low, _host.ground.height(foot.x + 2.0 * way.x, foot.y + 2.0 * way.y))
		high = maxf(high, _host.ground.height(foot.x + way.x, foot.y + way.y))
	var y := minf(here - 0.06, low + 0.26)
	return y if y + rim > high + 0.12 else NAN


## 쓰러진 통나무. foot에서 가까운 끝까지 away만큼 떨어진다. 길, 터, 벽 앞, 돌, 관목에 걸치거나 땅에서 뜨면 눕히지 않는다.
func _lay(foot: Vector2, turn: float, away: float) -> bool:
	var own := int(3.0 * _luck(foot, 5))
	var way := Vector2.from_angle(turn)
	var from := foot + way * away
	var to := from + way * float(LOGS[own])
	if not _clear(from, to, _girth("log", own) + 0.05):
		return false
	for i in 9:
		var p := from.lerp(to, i / 8.0)
		if not frame.grow(-3.0).has_point(p) or _host._reserve_cell(p).g > 0.0 or _crowded(p, 1.3) or _walled(p):
			return false
		if away < 1.0 and _taken(p, 2.0) or _taken(p, 1.0):
			return false
	var pose = _bed(from, way, own)
	if pose == null or range(9).any(func(i: int) -> bool: return _brink(from.lerp(to, i / 8.0))):
		return false
	broken.get_or_add(Vector2i((Vector2(pose.origin.x, pose.origin.z) / BLOCK).floor()), {}).get_or_add("log_%d" % own, []).append(pose)
	for i in 4:
		_spots.append(from.lerp(to, i / 3.0))
	counts.log += 1
	return true


## from에서 way로 누운 통나무의 자세. 몸통의 아랫면을 25 cm마다 가운데와 양옆 세 줄로 땅에 대어 본다.
## 두 끝과 허리 어디서도 뜨지 않게 내려놓는다. 그러다 어느 마디라도 반 가까이 묻히거나 비탈이 급하면 null이다.
func _bed(from: Vector2, way: Vector2, own: int):
	var long: float = LOGS[own]
	var thick := _girth("log", own)
	_remain("log_%d" % own)
	var bend: Vector2 = _bends[own]
	var side := Vector2(-way.y, way.x)
	var n := ceili(long / 0.25)
	var rests := PackedFloat32Array() # 마디마다, 몸통이 땅에 닿는 높이
	rests.resize(n + 1)
	var tilt := 0.0 # 1 m 갈 때 오르는 높이
	var mean := 0.0
	var step := 0.0
	for round_ in 3: # 기운 만큼 땅 위의 길이가 짧아지므로 고쳐 가며 다시 잰다
		step = long / n / sqrt(1.0 + tilt * tilt)
		mean = 0.0
		for i in n + 1:
			var k := float(i) / n
			var radius := thick * lerpf(1.0, 0.66, k)
			var under := thick * 0.86 + bend.x * k * k - radius
			var p := from + way * step * i - side * bend.y * k * k
			var left: float = _host.ground.height(p.x - 0.7 * radius * side.x, p.y - 0.7 * radius * side.y)
			var right: float = _host.ground.height(p.x + 0.7 * radius * side.x, p.y + 0.7 * radius * side.y)
			if absf(left - right) > 0.9 * radius: # 가로로 33도를 넘으면 굴러 내린다
				return null
			rests[i] = maxf(_host.ground.height(p.x, p.y), maxf(left, right) - 0.29 * radius) - under
			mean += rests[i] / (n + 1)
		if round_ == 2:
			break
		var rise := 0.0
		var spread := 0.0
		for i in n + 1:
			var x := (i - 0.5 * n) * step
			rise += x * (rests[i] - mean)
			spread += x * x
		tilt = rise / spread
		if absf(tilt) > 0.5:
			return null
	var low := INF
	for i in n + 1:
		rests[i] -= mean + (i - 0.5 * n) * step * tilt
		low = minf(low, rests[i])
	for i in n + 1:
		if rests[i] - low + 0.04 > 0.9 * thick * lerpf(1.0, 0.66, float(i) / n):
			return null
	var run := Vector3(way.x, tilt, way.y).normalized()
	var across := run.cross(Vector3.UP).normalized()
	var heart := from + way * step * 0.5 * n
	return Transform3D(Basis(run, across.cross(run), across), Vector3(heart.x, mean + low - 0.04, heart.y))


## 벼랑 끝을 가리는 자리인가. 낙차와 거리는 src/geo/land.gd의 brink와 같다.
func _brink(p: Vector2) -> bool:
	for i in 8:
		var way := Vector2.from_angle(TAU * i / 8.0)
		for far: float in [0.0, 1.5]:
			var here := p + way * far
			var there := here + way * 2.5
			if _host.ground.height(here.x, here.y) - _host.ground.height(there.x, there.y) >= 3.0:
				return true
	return false


## 돌과 관목은 잔해보다 나중에 선다. 그 자리를 배치표에서 먼저 읽는다. 자갈은 발밑에 깔리는 그림이라 뺀다.
func _survey() -> void:
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/%s/siting.json" % map))
	for row: Array in plan.stones:
		if not row[0].begins_with("gravel") and _host.clearance.keep(Vector2(row[1], row[2])):
			_block(Vector2(row[1], row[2]), 0.5 * row[3])
	var beds: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/shared/shrubs/plant/%s.json" % map))
	for row: Array in beds.rows: # 탄 자리의 관목은 탄 떨기로 바뀐다(thicket.gd). 둘 가운데 넓은 쪽으로 잡는다
		var own := int(row[1])
		_block(Vector2(row[2], row[3]), maxf(row[4] * Thicket.measure(map, row[0], own).wide, 1.25 * Thicket.measure(map, "tan", own).wide))


func _block(p: Vector2, radius: float) -> void:
	_blocks.get_or_add(Vector2i((p / Grid.SIZE).floor()), []).append([p, radius])


## 몸통의 가운데 줄(from–to)에서 room 안에 돌이나 관목이 들지 않는가.
func _clear(from: Vector2, to: Vector2, room: float) -> bool:
	var low := Vector2i(((from.min(to) - Vector2.ONE * 3.0) / Grid.SIZE).floor())
	var high := Vector2i(((from.max(to) + Vector2.ONE * 3.0) / Grid.SIZE).floor())
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			for row: Array in _blocks.get(Vector2i(x, z), []):
				if Geometry2D.get_closest_point_to_segment(row[0], from, to).distance_to(row[0]) < row[1] + room:
					return false
	return true


## 발밑이 벼랑이거나 벼랑 끝이 아닌가. 뿌리 둘레는 most까지, 한 걸음 밖은 그보다 조금 더 가파른 데까지 본다.
func _firm(p: Vector2, most: float) -> bool:
	var here: float = _host.ground.height(p.x, p.y)
	for i in 12:
		var way := Vector2.from_angle(TAU * i / 12.0)
		var near := p + 0.6 * way
		var step := p + 1.5 * way
		if absf(_host.ground.height(near.x, near.y) - here) > 0.6 * most or absf(_host.ground.height(step.x, step.y) - here) > 1.5 * (most + 0.1):
			return false
	return true


func _taken(p: Vector2, room: float) -> bool:
	return _spots.any(func(spot: Vector2) -> bool: return spot.distance_squared_to(p) < room * room)


## 심은 나무가 없던 비탈에도 옛 그루터기와 통나무가 드문드문 남는다. 길과 터와 벽 앞(mask.g)은 비운다.
func _strew() -> void:
	for row: Array in _fallen:
		for n in 8: # 본디 쓰러진 쪽부터 돌아가며, 땅에 온몸이 닿는 쪽을 찾는다
			if _lay(row[0], row[1] + TAU / 8.0 * n, 1.4):
				break
	for z in int(frame.size.y / PLOT):
		for x in int(frame.size.x / PLOT):
			var root := frame.position + (Vector2(x, z) + Vector2(0.5, 0.5)) * PLOT
			if _luck(root, 11) > LITTER[map]:
				continue
			var luck := _luck(root, 15)
			for n in TRIES:
				var p := root + PLOT * 0.42 * (1.0 + n / 12.0) * _toss(root, 12, n)
				if not _open(p, 6.0, 0.62, 2.0) or _taken(p, 3.0) or n == 0 and _host._slope(p).length() > 1.05:
					if n == 0: # 칸 전체가 잔해가 남을 자리가 아니다
						break
					continue
				if not _firm(p, FIRM.rest) or not _clear(p, p, 0.45) or _walled(p):
					continue
				if luck < 0.36: # 통나무는 등고선을 따라 걸린다
					if _lay(p, _host._slope(p).angle() + PI * 0.5 + 0.9 * (_luck(root, 16) - 0.5), 0.0):
						break
				elif _leave("stump" if luck < 0.68 else "trunk", p, TAU * _luck(root, 14)):
					break


## 산 나무의 표에는 없던, 타기 전 숲의 나무. 산 나무와 같은 그물과 키로 서고 길, 터, 단서 둘레(mask.g)는 비운다.
func _haunt() -> void:
	for z in int(frame.size.y / GROVE):
		for x in int(frame.size.x / GROVE):
			var root := frame.position + (Vector2(x, z) + Vector2(0.5, 0.5)) * GROVE
			var herd := sin(0.071 * root.x + 0.043 * root.y + 1.1) + 0.8 * sin(0.053 * root.y - 0.067 * root.x + 0.4)
			var spark := _sparked(root)
			if _luck(root, 21) > (0.9 if spark else GHOSTS[map] * clampf(0.5 + 1.1 * herd, 0.12, 2.2)):
				continue
			for n in TRIES:
				var p := root + GROVE * 0.40 * (1.0 + n / 12.0) * _toss(root, 22, n)
				if not _open(p, 8.0, 0.66, 6.5) or n == 0 and _host._slope(p).length() > (1.65 if spark or zone else 1.30):
					if n == 0:
						break
					continue
				var tall := lerpf(0.84, 1.08, _luck(root, 24))
				if not _firm(p, CLING if zone else FIRM.snag) or not _clear(p, p, 0.6 * tall) or _walled(p):
					continue
				var key := "%s_0_%d" % [KINDS[int(KINDS.size() * _luck(root, 26 + 40 * n))], int(3.0 * _luck(root, 27 + 40 * n))]
				var foot := Vector3(p.x, _host.ground.height(p.x, p.y) - 0.10 - minf(0.72, _host._slope(p).length() * 0.53), p.y)
				var turn := _face(key, foot, tall, TAU * _luck(root, 25))
				if is_nan(turn):
					continue
				var tree := Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * tall), foot)
				snags.get_or_add(Vector2i((p / Grid.SIZE).floor()), {}).get_or_add(key, []).append(tree)
				counts.snag += 1
				break


## 가지가 산비탈에 박히지 않고 길과 터 위로 낮게 넘어가지도 않는 쪽. 본디 방향부터 여섯 번 돌려 본다. 어느 쪽도 안 되면 NAN이다.
func _face(key: String, foot: Vector3, tall: float, turn: float) -> float:
	if not _tips.has(key): # 열여섯 방위마다 가장 낮고 멀리 뻗은 가지 끝 하나
		var tips := PackedVector3Array()
		var most := PackedFloat32Array()
		tips.resize(16)
		most.resize(16)
		most.fill(-INF)
		var points: PackedVector3Array = load("res://art/shared/plants/%s.res" % key).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0, points.size(), 3): # 가지 한 마디를 두른 점이 셋이 넘으므로 마디를 빠뜨리지 않는다
			var v := points[i]
			var k := posmod(floori(atan2(v.z, v.x) / TAU * 16.0), 16)
			var low: float = FIRM.snag * Vector2(v.x, v.z).length() - v.y
			if v.y > 1.2 and low > most[k]:
				most[k] = low
				tips[k] = v
		for k in range(15, -1, -1): # 가지가 없는 쪽은 볼 것이 없다
			if most[k] == -INF:
				tips.remove_at(k)
		_tips[key] = tips
	for n in 6:
		var pose := Transform3D(Basis(Vector3.UP, turn + TAU / 6.0 * n).scaled(Vector3.ONE * tall), foot)
		var free := true
		for tip: Vector3 in pose * _tips[key]:
			var up: float = tip.y - _host.ground.height(tip.x, tip.z)
			free = free and up > 0.1 and (up > 2.8 or _host._reserve_cell(Vector2(tip.x, tip.z)).g == 0.0)
		if free:
			return turn + TAU / 6.0 * n
	return NAN


## n번째로 찾아볼 자리. -1..1
static func _toss(root: Vector2, salt: int, n: int) -> Vector2:
	return Vector2(2.0 * _luck(root, salt + 40 * n) - 1.0, 2.0 * _luck(root, salt + 1 + 40 * n) - 1.0)


## 탄 땅이고, 길과 터와 벽 앞이 아니며, 선 나무에서 room만큼 떨어졌는가.
func _open(p: Vector2, edge: float, burnt: float, room: float) -> bool:
	return frame.grow(-edge).has_point(p) and _host._reserve_cell(p).g == 0.0 and at(p) >= burnt and not _crowded(p, room)


## 오르내리는 벽의 앞 11 m와 뒤 3 m. src/geo/land.gd가 산 나무에게 비우게 하는 거리에 가지의 폭을 더했다.
func _walled(p: Vector2) -> bool:
	for row: Dictionary in _host.stage.data.walls:
		for i in range(1, row.line.size()):
			var a := Vector2(row.line[i - 1][0], row.line[i - 1][1])
			var b := Vector2(row.line[i][0], row.line[i][1])
			var off := p - Geometry2D.get_closest_point_to_segment(p, a, b)
			if off.length() < 2.6 + (3.0 if off.cross(b - a) > 0.0 else 11.0):
				return true
	return false


func _sparked(p: Vector2) -> bool:
	return SPARKS.get(map, []).any(func(spark: Vector3) -> bool: return p.distance_to(Vector2(spark.x, spark.y)) < spark.z + 5.0)


func _crowded(p: Vector2, room: float) -> bool:
	var cell := Vector2i((p / Grid.SIZE).floor())
	for z in range(-1, 2):
		for x in range(-1, 2):
			for rows: Dictionary in [_host.tree_rows.get(cell + Vector2i(x, z), {}), snags.get(cell + Vector2i(x, z), {})]:
				for group: Array in rows.values():
					for tree: Transform3D in group:
						if Vector2(tree.origin.x, tree.origin.z).distance_squared_to(p) < room * room:
							return true
	return false


## 표가 다 갈린 다음 한 번. 먼 덩이와 잔해를 세운다.
func plant() -> void:
	_haunt()
	_strew()
	var blocks := {}
	for cell: Vector2i in snags:
		var into: Dictionary = blocks.get_or_add(Grid.tree_block(cell), {})
		for key: String in snags[cell]:
			into.get_or_add("%s_2_%s" % [key.get_slice("_", 0), key.get_slice("_", 2)], []).append_array(snags[cell][key])
	for block: Vector2i in blocks:
		var batch := Node3D.new()
		_far[block] = batch
		_host.add_child(batch)
		_stand(batch, blocks[block])
	for cell: Vector2i in broken:
		for key: String in broken[cell]:
			var view := _draw(_remain(key), broken[cell][key], [])
			view.set_meta(&"catalog", key)
			view.visibility_range_end = 170.0
			view.visibility_range_end_margin = 8.0
			_host.add_child(view)
	if coals:
		coals.kindle(self, _host)


func follow(point: Vector2, center: Vector2i) -> void:
	_near.stream_trees(point, center, snags, _host, _stand)
	if center == _focus:
		return
	_focus = center
	for block: Vector2i in _far:
		_far[block].visible = Grid.show_block(block, center)


## 탄 나무 한 묶음. 산 나무와 같은 그물에서 잎만 빼고, 뿌리는 산 나무와 같은 값으로 비탈에 맞춘다.
func _stand(parent: Node, tables: Dictionary) -> void:
	for key: String in tables:
		var shape := key.get_slice("_", 0) + "_" + key.get_slice("_", 2)
		var near := key.get_slice("_", 1) != "2"
		var data: Array[Color] = []
		for t: Transform3D in tables[key]:
			var fit := Color(0, 0, 0, 0)
			if near and _host.root_fitter.ROOT_ENDS.has(shape):
				fit = _host.root_fitter.fit(shape, t, _host.ground)
			fit.a = float(posmod(hash(_host.layout.source(t.origin)), 3)) * 0.31
			data.append(fit)
		var view := _draw(_snag(key), tables[key], data)
		view.set_meta(&"catalog", "snag_" + key.get_slice("_", 1) + "_" + shape)
		view.extra_cull_margin = 2.0
		if key.get_slice("_", 1) != "0":
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(view)


func _draw(mesh: Mesh, poses: Array, data: Array[Color]) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = poses.size()
	for i in poses.size():
		many.set_instance_transform(i, poses[i])
		many.set_instance_color(i, Color.WHITE)
		many.set_instance_custom_data(i, data[i] if not data.is_empty() else Color(0, 0, 0, 0))
	var view := MultiMeshInstance3D.new()
	view.multimesh = many
	return view


# ---- 재질과 그물 -----------------------------------------------------------------

# 부러진 줄기, 밑동, 통나무. 재질을 저마다 둔다. 먹선의 몸(ink.gd의 stand)은 재질에 적히므로 함께 쓰면 선 줄기의 키와
# 누운 통나무의 길이가 한 몸으로 섞인다.
const REMAINS := ["trunk", "stump", "log"]

func _paint(kind: String) -> ShaderMaterial:
	if _bark.has(kind):
		return _bark[kind]
	var mat := ShaderMaterial.new()
	mat.shader = SNAG
	mat.set_shader_parameter("paper", _host.PAPER)
	mat.set_shader_parameter("waist", 0.86 if kind == "slim" else 0.78)
	mat.set_shader_parameter("snapped", kind in REMAINS)
	_host.dusk.brand(mat)
	_host.Vale.dress(mat, _host.vale)
	_bark[kind] = mat
	_host.paints["burnt " + kind] = mat
	var line: ShaderMaterial = _host.ink.back(mat)
	if line:
		_host.paints[line] = line
	return mat


func _snag(key: String) -> Mesh:
	if not _meshes.has(key):
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, load("res://art/shared/plants/%s.res" % key).surface_get_arrays(0))
		mesh.surface_set_material(0, _paint("slim" if key.get_slice("_", 0) in SLIM else "stout"))
		_host.ink.stand(mesh)
		_meshes[key] = mesh
	return _meshes[key]


## 부러진 줄기, 밑동, 통나무. 어느 것도 산 나무를 줄인 그물이 아니다.
func _remain(key: String) -> Mesh:
	if _meshes.has(key):
		return _meshes[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("saejae-burn:" + key)
	var own := int(key.get_slice("_", 1))
	var out := {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
	match key.get_slice("_", 0):
		"trunk":
			var tall: float = TRUNKS[own]
			var thick := _girth("trunk", own)
			var bend := Vector2.from_angle(rng.randf() * TAU) * tall * rng.randf_range(0.03, 0.10)
			_bole(out, rng, Transform3D.IDENTITY, tall, thick, 0.62, 0.85, bend, 0.62)
			for n in 2 + own:
				var y := tall * rng.randf_range(0.45, 0.88)
				var out_way := Vector3.UP.rotated(Vector3.RIGHT, rng.randf_range(0.75, 1.20)).rotated(Vector3.UP, 2.4 * n + rng.randf_range(-0.5, 0.5))
				var k := y / tall
				_stub(out, rng, Vector3(bend.x * k * k, y, bend.y * k * k), out_way, rng.randf_range(0.45, 1.25), thick * rng.randf_range(0.26, 0.40))
		"stump":
			_bole(out, rng, Transform3D.IDENTITY, STUMPS[own], _girth("stump", own), 0.86, 1.10, Vector2.ZERO, 0.20)
		"log":
			var long: float = LOGS[own]
			var thick := _girth("log", own)
			# 그물의 세로를 몸통의 가로(+x)로 눕힌다. 아랫면이 0에 닿는다
			var lay := Transform3D(Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)), Vector3(-0.5 * long, thick * 0.86, 0))
			_bends[own] = Vector2(rng.randf_range(-0.05, 0.10), rng.randf_range(-0.22, 0.22))
			_bole(out, rng, lay, long, thick, 0.66, 0.0, _bends[own], 0.45)
			for n in 3:
				var x := long * rng.randf_range(0.30, 0.86)
				var way := Vector3(rng.randf_range(0.15, 0.6), rng.randf_range(0.35, 1.0), [-1.0, 1.0, 0.4][n]).normalized()
				_stub(out, rng, Vector3(x - 0.5 * long, thick * 0.9, 0), way, rng.randf_range(0.35, 0.95), thick * 0.34)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out.v
	arrays[Mesh.ARRAY_NORMAL] = out.n
	arrays[Mesh.ARRAY_TEX_UV] = out.uv
	arrays[Mesh.ARRAY_COLOR] = out.c
	arrays[Mesh.ARRAY_INDEX] = out.i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _paint(key.get_slice("_", 0)))
	_host.ink.stand(mesh)
	_meshes[key] = mesh
	return mesh


# COLOR는 심은 나무의 줄기와 같은 뜻이다. R 나무의 갈래, G 굵기(1이 30 cm), B 볼록한 정도. A만 다르다: 1은 부러진 속살이다.
const SIDES := 11

## 부러진 몸통. 밑은 뿌리로 벌어지고(flare) 끝은 결을 따라 쪼개진다(jag, m).
func _bole(out: Dictionary, rng: RandomNumberGenerator, pose: Transform3D, tall: float, thick: float, slim: float, flare: float, bend: Vector2, jag: float) -> void:
	var levels := [-0.45, 0.0, 0.16, 0.40, 0.85]
	var y := 1.6
	while y < tall - 0.3:
		levels.append(y)
		y += 0.85
	levels = levels.filter(func(v: float) -> bool: return v < tall - 0.12)
	if flare == 0.0: # 누운 통나무는 땅에 박히지 않는다
		levels = levels.filter(func(v: float) -> bool: return v >= 0.0)
	levels.append(tall)
	var turn := rng.randf() * TAU
	var lobes := []
	var spikes := []
	for s in SIDES:
		lobes.append(rng.randf_range(-1.0, 1.0))
		spikes.append(pow(rng.randf(), 1.6) if s % 2 == 0 else rng.randf() * 0.35)
	var first: int = out.v.size()
	for r in levels.size():
		var h: float = levels[r]
		var k := clampf(h / tall, 0.0, 1.0)
		var foot := flare * exp(-maxf(h, 0.0) / 0.24)
		for s in SIDES + 1:
			var e := s % SIDES
			var a := TAU * e / SIDES
			var bulge := 0.05 * float(lobes[e]) + foot * (0.55 + 0.45 * sin(5.0 * a + turn))
			var radius := thick * lerpf(1.0, slim, k) * (1.0 + bulge)
			var up := h
			if r == levels.size() - 1:
				up = tall - jag * (1.0 - float(spikes[e]))
				radius *= 0.94
			elif h > tall - jag:
				up = minf(h, tall - jag * (1.0 - float(spikes[e])) - 0.05)
			var p := Vector3(bend.x * k * k + cos(a) * radius, up, bend.y * k * k + sin(a) * radius)
			var n := Vector3(cos(a), 0.35 * foot + 0.05, sin(a)).normalized()
			_dot(out, pose, p, n, Vector2(float(s) / SIDES, up), Color(0.26, clampf(radius / 0.30, 0.0, 1.0), 0.5 + 0.22 * float(lobes[e]), 0.0))
	for r in levels.size() - 1:
		_belt(out, first + r * (SIDES + 1), first + (r + 1) * (SIDES + 1))
	# 부러진 속. 바깥 결보다 낮게 꺼져 있다
	var brim: int = first + (levels.size() - 1) * (SIDES + 1)
	_heart(out, rng, pose, brim, Vector3(bend.x, tall - jag * 1.05, bend.y), thick * slim, true)
	if flare == 0.0:
		_heart(out, rng, pose, first, Vector3(0.0, 0.10, 0.0), thick, false)


func _dot(out: Dictionary, pose: Transform3D, p: Vector3, n: Vector3, uv: Vector2, c: Color) -> void:
	out.v.append(pose * p)
	out.n.append((pose.basis * n).normalized())
	out.uv.append(uv)
	out.c.append(c)


func _belt(out: Dictionary, low: int, high: int) -> void:
	for s in SIDES:
		out.i.append_array([low + s, low + s + 1, high + s, low + s + 1, high + s + 1, high + s])


## 끝을 메우는 속살. brim은 겉의 마지막 고리다.
func _heart(out: Dictionary, rng: RandomNumberGenerator, pose: Transform3D, brim: int, heart: Vector3, radius: float, top: bool) -> void:
	var back := pose.affine_inverse()
	var first: int = out.v.size()
	var face := Vector3.UP if top else Vector3.DOWN
	for s in SIDES + 1:
		var p: Vector3 = back * out.v[brim + s]
		_dot(out, pose, p, (face + 0.5 * (heart - p).normalized()).normalized(), Vector2(float(s) / SIDES, 0.0), Color(0.26, 0.9, 0.5, 1.0))
	var mid: int = out.v.size()
	for s in SIDES + 1:
		var a := TAU * (s % SIDES) / SIDES
		var p := heart + Vector3(cos(a) * radius * 0.45, 0.10 * sin(3.0 * a + radius * 40.0) * (1.0 if top else 0.3), sin(a) * radius * 0.45)
		_dot(out, pose, p, face, Vector2(float(s) / SIDES, 0.5), Color(0.26, 0.9, 0.5, 1.0))
	var core: int = out.v.size()
	_dot(out, pose, heart - face * 0.05, face, Vector2(0.5, 1.0), Color(0.26, 0.9, 0.5, 1.0))
	for s in SIDES:
		if top:
			out.i.append_array([first + s, first + s + 1, mid + s, first + s + 1, mid + s + 1, mid + s, mid + s, mid + s + 1, core])
		else:
			out.i.append_array([first + s, mid + s, first + s + 1, first + s + 1, mid + s, mid + s + 1, mid + s, core, mid + s + 1])


## 부러져 남은 가지. 다섯 모의 짧은 토막이다.
func _stub(out: Dictionary, rng: RandomNumberGenerator, root: Vector3, way: Vector3, long: float, thick: float) -> void:
	var u := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := way.cross(u)
	var first: int = out.v.size()
	for r in 3:
		var k: float = [0.0, 0.55, 1.0][r]
		var at := root + way * (long * k) + Vector3.UP * (0.12 * long * k * k)
		for s in 6:
			var a := TAU * (s % 5) / 5.0
			var n := u * cos(a) + w * sin(a)
			var ragged := way * (0.10 * long * (0.5 + 0.5 * sin(7.0 * a + long * 9.0)) if r == 2 else 0.0)
			_dot(out, Transform3D.IDENTITY, at + ragged + n * thick * lerpf(1.0, 0.55, k), n, Vector2(s / 5.0, long * k), Color(0.26, clampf(thick / 0.30, 0.0, 1.0), 0.5, 0.0))
	for r in 2:
		for s in 5:
			var a := first + r * 6 + s
			out.i.append_array([a, a + 6, a + 1, a + 1, a + 6, a + 7])
	var tip: int = out.v.size()
	_dot(out, Transform3D.IDENTITY, root + way * long * 1.02 + Vector3.UP * (0.12 * long), way, Vector2(0.5, 0.5), Color(0.26, 0.9, 0.5, 1.0))
	for s in 5:
		out.i.append_array([first + 12 + s, tip, first + 13 + s])
