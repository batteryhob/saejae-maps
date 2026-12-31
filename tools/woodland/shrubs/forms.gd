extends RefCounted
## 새재 관목의 몸. 있던 나무나 떨기를 줄이거나 베끼지 않고 뿌리목부터 따로 기른다.
## 줄기(Shoot)를 여럿 뻗고 잎, 꽃, 열매, 눈을 낱장(mark)으로 얹은 뒤 한 장의 그물로 묶는다.
##
## 그물의 약속. shrub.gdshader가 그대로 읽는다.
##   NORMAL   낱장: 제가 든 잎 무리가 보는 쪽. 볕이 낱잎이 아니라 덩이로 갈린다. 줄기: 제 둘레
##   UV       낱장: x 가장자리 0 → 가운데 1, y 왼쪽 -1 → 오른쪽 1. 줄기: x 둘레, y 뿌리부터의 길이(m)
##   COLOR    r 트인 정도, g 제 색(난수), b 바람에 휘는 정도, a 부위 / 8
##   CUSTOM0  xyz 붙은 자리(줄기는 심), w 차례. 차례가 앞선 것만 중경과 원경에 남는다. -1은 늘 남고,
##            -2와 -3은 잎 무리의 몸이다. -2는 가까이서는 없다가 멀어질수록 부풀고 -3(회양목)은 늘 있다

enum {WOOD, LEAF, BLOOM, FRUIT, SNOW, DRY}

## 거리마다 남는 낱장의 몫과, 남은 낱장이 자라는 배수. shrub.gdshader의 KEEP, GROW와 같다.
const KEEP: Array[float] = [1.0, 0.42, 0.13]
const GROW: Array[float] = [1.0, 1.5, 2.6]
const GOLDEN := 2.39996323

## 종마다의 수형. ko 이름, seed 난수의 씨, call 기르는 함수. 이름과 크기의 뜻은 README.md에 있다.
const KINDS := {
	"ssari": {"ko": "싸리", "seed": 1103},
	"guksu": {"ko": "국수나무", "seed": 2207},
	"saenggang": {"ko": "생강나무", "seed": 3301},
	"hwasal": {"ko": "화살나무", "seed": 4409},
	"hoeyang": {"ko": "회양목", "seed": 5503},
	"beodeul": {"ko": "갯버들", "seed": 6607},
	"jjille": {"ko": "찔레", "seed": 7703},
	"cheoljjuk": {"ko": "철쭉", "seed": 8807},
	"tan": {"ko": "탄 떨기", "seed": 9901},
}
const VARIANTS := 3


class Shoot:
	var at := PackedVector3Array()
	var r := PackedFloat32Array()
	var level := 0  # 0 뿌리에서 난 줄기, 1 곁가지, 2 잔가지
	var id := -1.0
	var clump := 0
	var flat := 1.0  # 1 둥근 가지. 작을수록 납작하다. 화살나무의 날개
	var bare := false  # 잎 무리에 묻히지 않는 가지. 잎철에도 멀리까지 남는다

	func _part(t: float) -> Vector2:
		var f := clampf(t, 0.0, 1.0) * (at.size() - 1)
		var i := mini(int(f), at.size() - 2)
		return Vector2(i, f - i)

	func spot(t: float) -> Vector3:
		var k := _part(t)
		return at[int(k.x)].lerp(at[int(k.x) + 1], k.y)

	func way(t: float) -> Vector3:
		var i := int(_part(t).x)
		return (at[i + 1] - at[i]).normalized()

	func girth(t: float) -> float:
		var k := _part(t)
		return lerpf(r[int(k.x)], r[int(k.x) + 1], k.y)

	func length() -> float:
		var sum := 0.0
		for i in range(1, at.size()):
			sum += at[i].distance_to(at[i - 1])
		return sum


class Mark:
	var part := 1
	var shape := "oval"
	var at := Vector3.ZERO
	var way := Vector3.UP  # 붙은 자리에서 끝으로
	var face := Vector3.UP  # 앞면
	var long := 0.08
	var wide := 0.05  # 반 폭이 아니라 온 폭
	var clump := 0
	var id := 0.0
	var own := 0.5
	var open := 1.0
	var mass := Vector3.UP
	var deep := false  # 잎 무리의 속을 채우는 넓은 붓자리. 늘 어둡다
	var half := Vector3.ZERO  # 잎 무리의 몸(mass)만 쓴다. 세 쪽의 반지름


var kind := ""
var variant := 0
var dress := "leaf"  # leaf 잎철(D–L과 봄이 온 C), snow 잎 진 철(A–C, M–O)
var rng := RandomNumberGenerator.new()
var shoots: Array[Shoot] = []
var marks: Array[Mark] = []
var tall := 1.0  # 그물의 키(m)


func _init(kind_: String, variant_: int, dress_: String) -> void:
	kind = kind_
	variant = variant_
	dress = dress_
	rng.seed = KINDS[kind].seed + 97 * variant
	call("_" + kind)
	if dress == "snow":
		_snowfall()
	_settle()


# 자라기 --------------------------------------------------------------------

func _near(a: float, b: float) -> float:
	return rng.randf_range(a, b)


func _ball() -> Vector3:
	return Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.577


## from에서 way로 long만큼 뻗는다. arch 끝으로 갈수록 처지는 힘, rise 밑에서 일어서는 힘, stray 흔들림, zig 마디마다 꺾임.
func _shoot(from: Vector3, way: Vector3, long: float, r0: float, r1: float, level: int, opt := {}) -> Shoot:
	var s := Shoot.new()
	s.level = level
	s.clump = opt.get("clump", 0)
	s.flat = opt.get("flat", 1.0)
	if level > 0:
		s.id = rng.randf()
	var n: int = opt.get("knots", [7, 4, 2][level])
	var d := way.normalized()
	var p := from
	var step := long / n
	var side := d.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.001 else Vector3.RIGHT
	for i in n + 1:
		var t := float(i) / n
		s.at.append(p)
		s.r.append(lerpf(r0, r1, pow(t, 0.75)))
		d += Vector3.DOWN * (opt.get("arch", 0.0) * t * step) + Vector3.UP * (opt.get("rise", 0.0) * (1.0 - t) * step)
		d += _ball() * (opt.get("stray", 0.0) * sqrt(step))
		d += side * ((1.0 if i % 2 else -1.0) * opt.get("zig", 0.0))
		d = d.normalized()
		var low: float = opt.get("floor", 0.05)
		if i > 0 and p.y + d.y * step < low:
			d = Vector3(d.x, maxf(d.y, (low - p.y) / step), d.z).normalized()
		p += d * step
	shoots.append(s)
	return s


## 뿌리목에서 난 줄기 n개. 안쪽은 서고 바깥은 눕는다. lop은 한쪽으로 쏠린 정도라 포기마다 빈 쪽이 생긴다.
func _crown(n: int, root: float, lean: Vector2, long: Vector2, r0: float, r1: float, lop: Vector2, opt := {}) -> Array[Shoot]:
	var out: Array[Shoot] = []
	var turn := rng.randf() * TAU
	for i in n:
		var u := sqrt((i + 0.5) / n)
		var a := turn + GOLDEN * i + _near(-0.38, 0.38)
		var flat := Vector2(cos(a), sin(a))
		var tilt := lerpf(lean.x, lean.y, u) + _near(-0.09, 0.09)
		var way := Vector3(flat.x * sin(tilt) + lop.x, cos(tilt), flat.y * sin(tilt) + lop.y)
		var size := lerpf(long.y, long.x, u * _near(0.45, 1.0)) * (1.0 + 0.7 * flat.dot(lop))
		var more := opt.duplicate()
		more["clump"] = int(fposmod(a + 0.4, TAU) / TAU * opt.get("sides", 5))
		out.append(_shoot(Vector3(flat.x * root * u, -0.10, flat.y * root * u), way, size, r0 * _near(0.8, 1.15), r1, 0, more))
	return out


func _mark(part: int, shape: String, at: Vector3, way: Vector3, face: Vector3, long: float, wide: float, clump: int) -> Mark:
	var m := Mark.new()
	m.part = part
	m.shape = shape
	m.at = at
	m.way = way.normalized()
	# 앞면은 잎이 뻗은 쪽과 직각이다.
	var f := face - m.way * face.dot(m.way)
	m.face = f.normalized() if f.length_squared() > 0.0004 else m.way.cross(Vector3.RIGHT).normalized()
	m.long = long
	m.wide = wide
	m.clump = clump
	marks.append(m)
	return m


## 뿌리에서 바깥으로 향하는 수평 방향
func _outward(p: Vector3) -> Vector3:
	var flat := Vector3(p.x, 0.0, p.z)
	return flat.normalized() if flat.length_squared() > 0.0004 else Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, rng.randf() * TAU)


## 가지를 따라 좌우로 번갈아 단 잎. gap 마디 사이(m), from 잎이 달리기 시작하는 곳, splay 가지에서 벌어진 정도.
## 잎의 앞면은 가지의 등과 바깥을 함께 본다. 똑바로 위만 보면 걷는 눈높이에서 실금으로 보인다.
func _ranks(s: Shoot, from: float, gap: float, shape: String, long: float, wide: float, splay := 0.85, hang := 0.15, tip := true) -> void:
	var span := s.length() * (1.0 - from)
	var n := maxi(1, roundi(span / gap))
	var flip := 1.0 if rng.randf() < 0.5 else -1.0
	for i in n:
		var t := from + (1.0 - from) * (i + _near(0.3, 0.7)) / n
		var way := s.way(t)
		var side := way.cross(Vector3.UP)
		side = side.normalized() if side.length_squared() > 0.02 else Vector3(cos(i * GOLDEN), 0.0, sin(i * GOLDEN))
		flip = -flip
		var small := _near(0.80, 1.16) * lerpf(1.06, 0.84, t)
		var back := (Vector3.UP - way * way.y).normalized() if absf(way.y) < 0.98 else _outward(s.spot(t))
		var out := way * (1.0 - 0.55 * splay) + side * (flip * splay) + Vector3.DOWN * hang + _ball() * 0.24
		_mark(LEAF, shape, s.spot(t), out, back * 0.62 + _outward(s.spot(t)) * 0.52 + side * (flip * 0.22) + _ball() * 0.52, long * small, wide * small, s.clump)
	if tip:
		_mark(LEAF, shape, s.spot(1.0), s.way(1.0) + Vector3.DOWN * hang, _outward(s.spot(1.0)) * 0.6 + Vector3.UP * 0.6 + _ball() * 0.4, long * 0.92, wide * 0.92, s.clump)


## 잎 사이로 비치는 속. 넓은 붓자리 몇이 가지 둘레의 틈을 막아 잎이 덩이로 읽힌다.
func _fill(s: Shoot, from: float, n: int, size: float) -> void:
	for i in n:
		var t := lerpf(from, 0.94, (i + rng.randf()) / n)
		var at := s.spot(t)
		var way := (s.way(t) + _ball() * 0.8).normalized()
		var bulk := size * _near(0.78, 1.18)
		var m := _mark(LEAF, "dab", at - way * bulk * 0.45 - _outward(at) * 0.035, way, _outward(at) * 0.8 + Vector3.UP * 0.4 + _ball() * 0.45, bulk, bulk * _near(0.62, 0.86), s.clump)
		m.deep = true


## 가지 끝에 둘러난 잎 n장. 우산살처럼 벌어진다.
func _whorl(s: Shoot, n: int, shape: String, long: float, wide: float, spread := 0.95, lift := 0.35) -> void:
	var tip := s.spot(1.0)
	var way := s.way(1.0)
	var a := way.cross(Vector3.UP)
	a = a.normalized() if a.length_squared() > 0.02 else Vector3.RIGHT
	var b := way.cross(a)
	var turn := rng.randf() * TAU
	for i in n:
		var q := turn + TAU * (i + _near(-0.18, 0.18)) / n
		var out := a * cos(q) + b * sin(q)
		var size := _near(0.80, 1.14)
		_mark(LEAF, shape, tip + out * 0.006, out * spread + (way * 0.6 + Vector3.UP * 0.4) * lift * _near(0.5, 1.5), way * 0.7 + Vector3.UP * 0.6 - out * lift * 0.5 + _outward(tip) * 0.35 + _ball() * 0.35, long * size, wide * size, s.clump)


# 아홉 수형 ------------------------------------------------------------------

## 싸리. 가는 회초리가 분수처럼 솟아 끝이 바깥으로 휘고, 작은 세 쪽 잎이 밑동 가까이까지 성기게 붙는다.
func _ssari() -> void:
	var lop: Vector2 = Vector2.from_angle(rng.randf() * TAU) * [0.05, 0.24, 0.12][variant]
	var stems := _crown([18, 15, 21][variant], 0.13, Vector2(0.08, [0.66, 0.74, 0.90][variant]), Vector2(0.92, [1.95, 2.05, 1.62][variant]),
		0.0092, 0.0030, lop, {"arch": [1.00, 1.20, 1.30][variant], "rise": 0.30, "stray": 0.06})
	for s in stems:
		var n := rng.randi_range(4, 6)
		for i in n:
			var t := lerpf(0.24, 0.90, (i + _near(0.2, 0.8)) / n)
			var way := s.way(t)
			var side := way.cross(_ball()).normalized()
			var twig := _shoot(s.spot(t), way * 0.70 + side * 0.60 + _outward(s.spot(t)) * 0.28, _near(0.20, 0.42) * (1.15 - 0.45 * t), 0.0040, 0.0021, 1, {"arch": 1.2, "knots": 3, "clump": s.clump})
			if dress == "leaf":
				_ranks(twig, 0.10, 0.074, "three", 0.098, 0.062, 0.80, 0.12)
				_fill(twig, 0.3, 1, 0.170)
				if rng.randf() < 0.85:
					_raceme(twig, 4)
		if dress == "leaf":
			_ranks(s, 0.20, 0.098, "three", 0.104, 0.066, 0.85, 0.14)
			_fill(s, 0.24, 4, 0.200)
			_raceme(s, 5)
		else:
			_wither(s, 0.45, 1, 0.060)


## 총상꽃차례. 가지 끝에 작은 꽃이 줄지어 선다.
func _raceme(s: Shoot, n: int) -> void:
	for i in n:
		var t := lerpf(0.70, 1.0, (i + 0.5) / n)
		_mark(BLOOM, "drop", s.spot(t) + _ball() * 0.010, s.way(t) * 0.55 + _ball() + Vector3.UP * 0.25, _ball(), 0.042, 0.032, s.clump)


## 국수나무. 붉은 갈색 가지가 활처럼 휘어 땅에 닿고, 잎이 가지 양옆에 깃처럼 나란하다.
func _guksu() -> void:
	var lop: Vector2 = Vector2.from_angle(rng.randf() * TAU) * [0.08, 0.30, 0.16][variant]
	var stems := _crown([12, 10, 14][variant], 0.16, Vector2(0.16, [0.90, 0.84, 1.06][variant]), Vector2(0.90, [1.75, 1.95, 1.50][variant]),
		0.0098, 0.0030, lop, {"arch": [2.7, 2.4, 2.8][variant], "rise": 0.72, "stray": 0.07, "zig": 0.045, "knots": 8, "floor": 0.10})
	for s in stems:
		var n := rng.randi_range(5, 7)
		var flip := 1.0
		for i in n:
			var t := lerpf(0.22, 0.92, (i + _near(0.25, 0.75)) / n)
			var way := s.way(t)
			var side := way.cross(Vector3.UP).normalized()
			flip = -flip
			var twig := _shoot(s.spot(t), way * 0.62 + side * (flip * 0.80) + Vector3.UP * 0.22, _near(0.32, 0.54) * (1.12 - 0.40 * t), 0.0045, 0.0021, 1,
				{"arch": 2.6, "zig": 0.06, "clump": s.clump, "floor": 0.06})
			if dress == "leaf":
				_ranks(twig, 0.06, 0.060, "tooth", 0.122, 0.082, 0.86, 0.22)
				_fill(twig, 0.2, 2, 0.190)
				if rng.randf() < 0.62:
					_panicle(twig, 6)
			else:
				_wither(twig, 0.5, 1, 0.065)
		if dress == "leaf":
			_ranks(s, 0.22, 0.082, "tooth", 0.128, 0.086, 0.88, 0.20)
			_fill(s, 0.24, 3, 0.220)


## 원추꽃차례. 끝에 자잘한 흰 꽃이 모인다.
func _panicle(s: Shoot, n: int) -> void:
	var tip := s.spot(1.0)
	for i in n:
		_mark(BLOOM, "star", tip + _ball() * 0.032 + Vector3.UP * 0.022, _ball() + Vector3.UP, _ball() * 0.7 + Vector3.UP, 0.030, 0.030, s.clump)


## 생강나무. 굵은 줄기 몇이 화병처럼 벌어지고 넓은 세 갈래 잎이 층층이 뜬다. 잎보다 노란 꽃이 먼저 핀다.
## 밑동에서 해마다 새 줄기가 올라와 아래쪽까지 잎이 찬다. 맨줄기 위에 관을 얹은 작은 나무로 보이면 안 된다.
func _saenggang() -> void:
	var lop: Vector2 = Vector2.from_angle(rng.randf() * TAU) * [0.10, 0.24, 0.16][variant]
	var stems := _crown([6, 5, 7][variant], 0.16, Vector2(0.10, [0.56, 0.62, 0.72][variant]), Vector2(1.20, [2.10, 2.30, 1.80][variant]),
		0.0180, 0.0066, lop, {"arch": 0.36, "rise": 0.42, "stray": 0.12, "sides": 6})
	# 밑동에서 돋은 어린 줄기
	var turn := rng.randf() * TAU
	for i: int in [5, 4, 6][variant]:
		var a := turn + GOLDEN * i
		var out := Vector3(cos(a), 0.0, sin(a))
		var sprout := _shoot(out * _near(0.08, 0.22) + Vector3.DOWN * 0.05, Vector3.UP + out * _near(0.35, 0.95), _near(0.50, 0.95), 0.0092, 0.0046, 1, {"arch": 0.6, "knots": 5, "clump": 12 + i % 4})
		_tier(sprout)
		if dress == "leaf":
			_ranks(sprout, 0.24, 0.13, "lobe", 0.140, 0.126, 0.90, 0.10, false)
	for s in stems:
		var n := rng.randi_range(6, 7)
		for i in n:
			var t := lerpf(0.13, 0.95, (i + _near(0.2, 0.8)) / n)
			var way := s.way(t)
			var a := i * GOLDEN + _near(-0.5, 0.5)
			var side := (Vector3(cos(a), 0.0, sin(a)) + Vector3(s.at[-1].x, 0.0, s.at[-1].z).normalized() * 0.55).normalized()
			var bough := _shoot(s.spot(t), way * 0.45 + side * 0.95, _near(0.36, 0.70) * (1.12 - 0.45 * t), 0.0098, 0.0046, 1,
				{"rise": 0.95, "arch": -0.2, "stray": 0.08, "clump": s.clump * 2 + (1 if t > 0.5 else 0)})
			_tier(bough)
			var twig := _shoot(bough.spot(_near(0.45, 0.75)), bough.way(0.6) + side.rotated(Vector3.UP, 1.1 if i % 2 else -1.1) * 0.9 + Vector3.UP * 0.15, _near(0.14, 0.27), 0.0052, 0.0034, 2, {"clump": bough.clump})
			_tier(twig)
		_tier(s)


func _tier(s: Shoot) -> void:
	if dress == "leaf":
		_whorl(s, 5 if s.level < 2 else 4, "lobe", 0.172, 0.158, 1.0, 0.34)
		if s.level == 1:
			_ranks(s, 0.28, 0.17, "lobe", 0.156, 0.142, 0.90, 0.10, false)
			_fill(s, 0.45, 2, 0.260)
		return
	# 잎이 나기 전 마디마다 핀 노란 꽃송이
	var n := 4 if s.level < 2 else 2
	for i in n:
		var t := lerpf(0.42, 0.98, (i + _near(0.1, 0.9)) / n)
		var out := (_ball() + Vector3.UP * 0.4).normalized()
		_mark(BLOOM, "pom", s.spot(t) + out * 0.014, out, s.way(t), 0.052, 0.058, s.clump)


## 화살나무. 뻣뻣한 가지가 마주나고 옆으로 층을 이룬다. 가지마다 납작한 날개가 있다.
func _hwasal() -> void:
	var lop: Vector2 = Vector2.from_angle(rng.randf() * TAU) * [0.06, 0.26, 0.14][variant]
	var stems := _crown([7, 6, 8][variant], 0.14, Vector2(0.14, [0.66, 0.72, 0.90][variant]), Vector2(1.05, [1.65, 1.80, 1.42][variant]),
		0.0150, 0.0068, lop, {"rise": 0.45, "stray": 0.05, "sides": 6})
	for s in stems:
		var tiers := rng.randi_range(4, 5)
		for i in tiers:
			var t := lerpf(0.26, 0.95, (i + _near(0.35, 0.65)) / tiers)
			var way := s.way(t)
			var side := way.cross(Vector3.UP).normalized().rotated(Vector3.UP, _near(-0.45, 0.45))
			for flip: float in [-1.0, 1.0]:
				if rng.randf() < 0.12:
					continue
				var bough := _shoot(s.spot(t), way * 0.28 + side * flip, _near(0.34, 0.62) * (1.18 - 0.55 * t), 0.0085, 0.0052, 1,
					{"rise": 0.55, "stray": 0.05, "clump": s.clump * 2 + i % 2, "flat": 0.42})
				for j in 2:
					var u := 0.42 + 0.30 * j
					var along := bough.way(u)
					var across := along.cross(Vector3.UP).normalized()
					var twig := _shoot(bough.spot(u), along * 0.7 + across * (0.8 if j else -0.8) + Vector3.UP * 0.16, _near(0.13, 0.25), 0.0058, 0.0040, 2, {"clump": bough.clump, "flat": 0.42})
					_pairs(twig, 0.10)
				_pairs(bough, 0.24)
		_pairs(s, 0.62)


## 마주난 잎. 열매는 잎겨드랑이에 붉게 달린다.
func _pairs(s: Shoot, from: float) -> void:
	if dress == "leaf" and s.level == 1:
		_fill(s, 0.30, 3, 0.200)
	var n := maxi(1, roundi(s.length() * (1.0 - from) / 0.088))
	for i in n:
		var t := from + (1.0 - from) * (i + 0.75) / n
		var way := s.way(t)
		var side := way.cross(Vector3.UP).normalized()
		if dress == "leaf":
			for flip: float in [-1.0, 1.0]:
				var size := _near(0.80, 1.12)
				_mark(LEAF, "oval", s.spot(t), way * 0.55 + side * (flip * 0.90) + _ball() * 0.22, Vector3.UP * 0.7 + _outward(s.spot(t)) * 0.5 + side * (flip * 0.3) + _ball() * 0.42, 0.116 * size, 0.066 * size, s.clump)
		if rng.randf() < (0.34 if dress == "leaf" else 0.40):
			_mark(FRUIT, "bead", s.spot(t) + Vector3.DOWN * 0.022, Vector3.DOWN, side, 0.026, 0.024, s.clump)
	if dress == "leaf":
		_mark(LEAF, "oval", s.spot(1.0), s.way(1.0) + Vector3.UP * 0.1, Vector3.UP * 0.7 + _outward(s.spot(1.0)) * 0.5 + _ball() * 0.3, 0.114, 0.062, s.clump)


## 회양목. 늘푸르다. 밑동부터 갈라진 뒤틀린 줄기마다 잔잎이 구름처럼 뭉쳐 땅 가까이까지 덮는다.
## 뭉치를 높이 올리면 분재나 작은 나무로 보인다. 낮은 뭉치가 줄기를 가려야 떨기다.
func _hoeyang() -> void:
	var lop: Vector2 = Vector2.from_angle(rng.randf() * TAU) * [0.10, 0.34, 0.20][variant]
	var stems := _crown([7, 6, 8][variant], 0.16, Vector2(0.14, [0.92, 0.84, 1.08][variant]), Vector2(0.46, [0.98, 1.16, 0.78][variant]),
		0.0220, 0.0100, lop, {"stray": 0.42, "rise": 0.75, "sides": 4})
	var puff := 0
	for s in stems:
		puff = _cloud(s.spot(1.0) + Vector3.UP * 0.03, _near(0.21, 0.29), puff)
		for i in 3:
			var t: float = [_near(0.62, 0.88), _near(0.42, 0.62), _near(0.20, 0.38)][i]
			var a := rng.randf() * TAU
			var reach: float = [1.0, 0.8, 0.6][i]
			var away: float = [0.5, 0.7, 0.9][i]
			var out := Vector3(cos(a), 0.12, sin(a)) * reach + Vector3(s.at[-1].x, 0.0, s.at[-1].z).normalized() * away
			var bough := _shoot(s.spot(t), out + s.way(t) * 0.3, _near(0.16, 0.32), 0.0120, 0.0066, 1, {"stray": 0.30, "rise": 0.7, "floor": 0.10})
			puff = _cloud(bough.spot(1.0) + Vector3.UP * 0.02, _near(0.15, 0.23), puff)


## 잎 뭉치 하나. 속은 어두운 덩이로 막고 겉에 잔잎을 얹는다. 아래는 비워 줄기가 보인다.
func _cloud(heart: Vector3, size: float, clump: int) -> int:
	var shape := Vector3(size * _near(0.95, 1.25), size * _near(0.62, 0.78), size * _near(0.95, 1.25))
	var core := _mark(LEAF, "core", heart, Vector3.UP, Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU), shape.y * 1.24, shape.x * 1.16, clump)
	core.own = 0.0
	var n := int(250.0 * size)
	for i in n:
		# 아랫면은 성기게 둔다
		var y := 1.0 - 1.62 * (i + 0.5) / n
		var a := i * GOLDEN + _near(-0.3, 0.3)
		var ring := sqrt(maxf(0.0, 1.0 - y * y))
		var out := Vector3(cos(a) * ring, y, sin(a) * ring)
		var lump := 1.0 + 0.11 * sin(3.0 * a + clump) + 0.08 * sin(5.0 * y + 2.0 * a)
		var at := heart + out * shape * lump * _near(0.86, 1.02)
		var way := (out * 0.55 + Vector3.UP * 0.30 + _ball() * 0.75).normalized()
		var bit := _near(0.80, 1.15)
		_mark(LEAF, "oval", at, way, out + _ball() * 0.45, 0.086 * bit, 0.054 * bit, clump)
	return clump + 1


## 갯버들. 물가에 낮게 엎드린 굵은 밑동에서 곧은 회초리가 여럿 일어선다. 잎은 좁고 길며 뒤가 희다.
func _beodeul() -> void:
	var lop: Vector2 = Vector2.from_angle(rng.randf() * TAU) * [0.10, 0.34, 0.20][variant]
	var boughs := _crown([4, 3, 5][variant], 0.12, Vector2(0.70, 1.22), Vector2(0.42, [0.72, 0.92, 0.80][variant]),
		0.0290, 0.0170, lop, {"rise": 1.3, "stray": 0.20, "knots": 4, "floor": 0.03})
	var wands: Array[Shoot] = []
	var turn := rng.randf() * TAU
	for s in boughs:
		var n := rng.randi_range(5, 7)
		for i in n:
			var t := lerpf(0.22, 1.0, (i + 0.5) / n)
			var a := turn + GOLDEN * wands.size()
			var out := Vector3(cos(a), 0.0, sin(a)) * _near(0.18, 0.52) + Vector3(s.at[-1].x, 0.0, s.at[-1].z).normalized() * 0.26
			wands.append(_shoot(s.spot(t), Vector3.UP + out, _near(0.72, 1.0) * [1.45, 1.62, 1.18][variant], 0.0102, 0.0036, 1,
				{"arch": 0.55, "rise": 0.20, "stray": 0.06, "knots": 6, "clump": int(fposmod(a, TAU) / TAU * 5.0)}))
			wands[-1].id *= 0.42  # 중경까지는 회초리를 다 남긴다
			wands[-1].bare = true
	for s in wands:
		if dress == "leaf":
			_ranks(s, 0.12, 0.052, "lance", 0.178, 0.040, 0.66, 0.04)
			_fill(s, 0.25, 3, 0.190)
		else:
			# 버들강아지. 가지에 바짝 붙어 어긋나게 달린다.
			var n := rng.randi_range(5, 8)
			for i in n:
				var t := lerpf(0.36, 0.97, (i + _near(0.3, 0.7)) / n)
				var way := s.way(t)
				var side := way.cross(_ball()).normalized()
				_mark(FRUIT, "catkin", s.spot(t) + side * 0.007, way * 0.85 + side * 0.45, side, 0.052, 0.022, s.clump)


## 찔레. 긴 덩굴 줄기가 서로 얽혀 넘어가고 휜 등에서 짧은 가지가 곧게 선다. 끝에 흰 꽃, 겨울에는 붉은 열매.
func _jjille() -> void:
	var lop: Vector2 = Vector2.from_angle(rng.randf() * TAU) * [0.10, 0.34, 0.18][variant]
	var canes := _crown([12, 10, 14][variant], 0.17, Vector2(0.24, [1.00, 0.92, 1.12][variant]), Vector2(1.15, [2.05, 2.35, 1.75][variant]),
		0.0098, 0.0036, lop, {"arch": [2.6, 2.3, 2.7][variant], "rise": 0.70, "stray": 0.12, "knots": 9, "floor": 0.08})
	for s in canes:
		var n := rng.randi_range(4, 6)
		for i in n:
			var t := lerpf(0.24, 0.93, (i + _near(0.2, 0.8)) / n)
			var side := s.way(t).cross(Vector3.UP).normalized() * (1.0 if rng.randf() < 0.5 else -1.0)
			var spur := _shoot(s.spot(t), Vector3.UP * 0.85 + side * _near(0.25, 0.85) + s.way(t) * 0.25, _near(0.16, 0.36), 0.0056, 0.0030, 1, {"arch": 1.2, "clump": s.clump, "knots": 3})
			if dress == "leaf":
				_ranks(spur, 0.05, 0.078, "pinnate", 0.170, 0.116, 0.88, 0.14)
				_fill(spur, 0.3, 1, 0.200)
			if rng.randf() < 0.66:
				_corymb(spur)
		if dress == "leaf":
			_ranks(s, 0.20, 0.100, "pinnate", 0.176, 0.120, 0.88, 0.16)
			_fill(s, 0.26, 4, 0.220)


func _corymb(s: Shoot) -> void:
	var tip := s.spot(1.0)
	for i in rng.randi_range(3, 5):
		var out := (_ball() * 0.8 + Vector3.UP * 0.75).normalized()
		if dress == "leaf":
			_mark(BLOOM, "five", tip + out * _near(0.03, 0.065), out, out.cross(Vector3.RIGHT), 0.056, 0.056, s.clump)
		_mark(FRUIT, "bead", tip + _ball() * 0.036 + Vector3.UP * 0.03, Vector3.UP, Vector3.RIGHT, 0.030, 0.027, s.clump)


## 철쭉. 넓은 각으로 거듭 갈라져 우산을 겹친 듯하고, 가지 끝에 잎 다섯 장이 돌려난다. 그 위에 꽃이 모여 핀다.
func _cheoljjuk() -> void:
	var lop: Vector2 = Vector2.from_angle(rng.randf() * TAU) * [0.06, 0.28, 0.16][variant]
	var stems := _crown([9, 8, 11][variant], 0.17, Vector2(0.14, [0.80, 0.84, 1.02][variant]), Vector2(0.50, [1.08, 1.22, 0.90][variant]),
		0.0128, 0.0082, lop, {"rise": 0.40, "stray": 0.22, "knots": 4, "sides": 6})
	for s in stems:
		for i in 4:
			var a := i * TAU / 4.0 + _near(-0.5, 0.5)
			var lean := Vector3(s.at[-1].x, 0.0, s.at[-1].z).normalized() * 0.45
			var t := 1.0 if i < 2 else _near(0.55, 0.85)
			var fork := _shoot(s.spot(t), s.way(t) * 0.55 + Vector3(cos(a), 0.05, sin(a)) * 0.85 + lean, _near(0.24, 0.42), 0.0092, 0.0056, 1,
				{"rise": 0.8, "stray": 0.16, "knots": 3, "clump": s.clump * 2 + i % 2})
			_parasol(fork)
			for j in 2:
				var b := a + (0.9 if j else -0.9) + _near(-0.3, 0.3)
				_parasol(_shoot(fork.spot(_near(0.5, 0.92)), fork.way(0.8) * 0.5 + Vector3(cos(b), 0.25, sin(b)) * 0.7, _near(0.11, 0.22), 0.0058, 0.0040, 2, {"clump": fork.clump}))


func _parasol(s: Shoot) -> void:
	if dress == "leaf":
		_whorl(s, 5, "spoon", 0.134, 0.076, 1.0, 0.62)
		if s.level == 1:
			_fill(s, 0.4, 3, 0.200)
	# 눈철의 꽃은 잎보다 먼저 피는 이른 봄의 몫이다.
	for i in rng.randi_range(3, 5):
		var out := (_ball() * 0.85 + s.way(1.0) * 0.8 + Vector3.UP * 0.5).normalized()
		_mark(BLOOM, "five", s.spot(1.0) + out * 0.050, out, out.cross(Vector3.RIGHT), 0.090, 0.090, s.clump)


## 탄 떨기. 불이 지난 관목이다. 검게 탄 줄기는 부러져 있고, 뿌리에서 새 움이 돋는다. 그을린 잎은 한쪽에만 남았다.
func _tan() -> void:
	var lop: Vector2 = Vector2.from_angle(rng.randf() * TAU) * [0.10, 0.32, 0.18][variant]
	var stems := _crown([8, 6, 10][variant], 0.15, Vector2(0.12, [0.62, 0.74, 0.86][variant]), Vector2(0.55, [1.70, 1.45, 1.15][variant]),
		0.0185, 0.0100, lop, {"rise": 0.30, "stray": 0.20})
	var burnt := Vector3(lop.x, 0.0, lop.y).normalized()
	for s in stems:
		var n := rng.randi_range(1, 3)
		for i in n:
			var t := lerpf(0.42, 0.90, (i + rng.randf()) / n)
			var side := s.way(t).cross(_ball()).normalized()
			var twig := _shoot(s.spot(t), s.way(t) * 0.6 + side * 0.8, _near(0.14, 0.40), 0.0082, 0.0046, 1, {"rise": 0.3, "stray": 0.22, "knots": 3, "clump": s.clump})
			if twig.spot(1.0).dot(burnt) > 0.10:
				_wither(twig, 0.2, 3, 0.095)
	var turn := rng.randf() * TAU
	for i: int in [11, 9, 13][variant]:
		var a: float = turn + GOLDEN * i
		var out := Vector3(cos(a), 0.0, sin(a))
		var bud := _shoot(out * _near(0.06, 0.20) + Vector3.DOWN * 0.04, Vector3.UP + out * _near(0.25, 0.75), _near(0.24, 0.52), 0.0055, 0.0030, 1, {"arch": 0.7, "knots": 3, "clump": 5 + i % 3})
		bud.id *= 0.42
		bud.bare = true
		_ranks(bud, 0.22, 0.070, "oval", 0.098, 0.056, 0.80, 0.08)


## 떨어지지 않고 말라붙은 잎
func _wither(s: Shoot, chance: float, n: int, size: float) -> void:
	for i in n:
		if rng.randf() < chance:
			var t := _near(0.45, 1.0)
			_mark(DRY, "oval", s.spot(t), Vector3.DOWN + _ball() * 0.8, _ball(), size * _near(0.8, 1.2), size * 0.42, s.clump)


# 눈 ------------------------------------------------------------------------

## 눈은 누운 가지의 등, 갈라진 자리, 가지 끝에 얹힌다. 회양목은 잎 뭉치마다 이불처럼 덮인다.
func _snowfall() -> void:
	var clouds := marks.filter(func(m: Mark) -> bool: return m.shape == "core")
	for m: Mark in clouds:
		var cap := _mark(SNOW, "quilt", m.at + Vector3.UP * m.long * 0.20, Vector3.UP, m.face, m.long * 0.44, m.wide * 0.94, m.clump)
		cap.own = _near(0.0, 0.62)
	if clouds.is_empty():
		for s in shoots:
			if s.level == 2 and rng.randf() < 0.30:
				continue
			var size: float = [0.062, 0.052, 0.041][s.level]
			var n := maxi(1, roundi(s.length() / [0.36, 0.27, 0.24][s.level]))
			for i in n:
				var t := lerpf(0.36, 0.95, (i + _near(0.45, 0.95)) / n)
				var way := s.way(t)
				var lies := 1.0 - absf(way.y)
				if rng.randf() > 0.30 + 1.05 * lies and t < 0.88:
					continue
				var bulk := size * _near(0.72, 1.24)
				var pad := _mark(SNOW, "pad", s.spot(t) + Vector3.UP * (s.girth(t) * 0.4), Vector3.UP, Vector3.RIGHT, bulk * 0.64, bulk, s.clump)
				# 동그랗게 맺히지 않는다. 가지의 하늘 쪽 등에 가지를 따라 길게 눕고, 누운 가지일수록 길다
				var back := Vector3.UP - way * way.y
				back = back.normalized() if back.length_squared() > 0.004 else _outward(s.spot(t))
				pad.way = (back + Vector3.UP * 0.45).normalized()
				pad.face = (way - pad.way * way.dot(pad.way)).normalized()
				pad.open = lerpf(1.7, 3.3, lies)
	# 밑동을 묻은 눈
	for i in 3:
		var a := rng.randf() * TAU
		var heap := _mark(SNOW, "heap", Vector3(cos(a), 0.0, sin(a)) * _near(0.03, 0.20) + Vector3.DOWN * 0.03, Vector3.UP, Vector3(cos(a), 0.0, sin(a)), _near(0.09, 0.15), _near(0.46, 0.80), 20 + i)
		heap.own = _near(0.0, 0.5)


# 정돈 -----------------------------------------------------------------------

## 무리마다의 볕 방향, 트인 정도, 남는 차례를 정한다.
func _settle() -> void:
	var heart := Vector3.ZERO
	var groups := {}
	for m in marks:
		heart += m.at
		groups.get_or_add([m.clump, m.part], []).append(m)
	heart = heart / maxi(marks.size(), 1) if not marks.is_empty() else Vector3.UP * 0.5
	heart.y *= 0.72
	tall = 0.0
	for s in shoots:
		for p in s.at:
			tall = maxf(tall, p.y)
	for m in marks:
		tall = maxf(tall, m.at.y)
	var middles := {}
	for key: Array in groups:
		var middle := Vector3.ZERO
		for m: Mark in groups[key]:
			middle += m.at / groups[key].size()
		var size := 0.02
		for m: Mark in groups[key]:
			size += m.at.distance_to(middle) / groups[key].size()
		middles[key] = [middle, size]
		# 무리마다 고르게 솎이도록 차례를 섞어 준다
		var order := range(groups[key].size())
		for i in range(order.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var keep: int = order[i]
			order[i] = order[j]
			order[j] = keep
		# 철쭉은 멀리서도 꽃 무리로 읽히도록 꽃을 덜 솎는다
		var last := 0.6 if kind == "cheoljjuk" and key[1] == BLOOM else 1.0
		for i in order.size():
			groups[key][i].id = last * (order[i] + 0.5) / order.size()
	for m in marks:
		var home: Array = middles[[m.clump, m.part]]
		var out: Vector3 = (m.at - home[0]) / home[1]
		var whole := (m.at - heart) / maxf(tall * 0.5, 0.2)
		m.mass = (out * 0.52 + whole * Vector3(1.0, 0.8, 1.0) * 0.62 + Vector3.UP * 0.42 + _ball() * 0.05).normalized()
		if m.shape in ["heap", "quilt"]:
			m.id = -1.0
		elif m.shape == "core":
			m.id = -3.0
		if m.deep:
			m.own = _near(0.0, 0.35)
		elif not (m.shape == "core" or m.part == SNOW):
			m.own = rng.randf()
		elif m.shape == "pad":
			m.own = rng.randf()
	_shade()
	_bulk()


## 위를 가린 잎의 양을 재어 차례를 매긴다. 속과 밑은 0, 겉은 1.
func _shade() -> void:
	var leaves := marks.filter(func(m: Mark) -> bool: return m.part != SNOW)
	if leaves.is_empty():
		return
	var picks := []
	var skip := maxi(1, leaves.size() / 240)
	for i in range(0, leaves.size(), skip):
		picks.append(leaves[i])
	var rows := []
	for m: Mark in leaves:
		var dark := 0.0
		for q: Mark in picks:
			var v := q.at - m.at
			if v.y > 0.015:
				var d2 := v.length_squared()
				if d2 < 1.2:
					dark += v.y * v.y / d2 * q.long * q.wide / (d2 + 0.02)
		rows.append([dark + 0.35 * dark * rng.randf(), m])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for i in rows.size():
		var m: Mark = rows[i][1]
		m.open = 0.62 * (i + 0.5) / rows.size() + 0.38 * clampf(m.at.y / maxf(tall, 0.1), 0.0, 1.0)
		if m.deep:
			m.open *= 0.55


## 잎 무리마다의 몸. 무리가 퍼진 만큼의 알이고 낱잎보다 한 겹 안에 든다. 회양목은 제 뭉치의 속이 그 몫을 한다.
func _bulk() -> void:
	var groups := {}
	for m in marks:
		if m.part == LEAF and kind not in ["hoeyang", "tan"]:  # 회양목은 제 뭉치가 있고, 탄 떨기의 움은 덩이가 지지 않는다
			groups.get_or_add(m.clump, []).append(m)
	for clump: int in groups:
		var list: Array = groups[clump]
		if list.size() < 14:
			continue
		var middle := Vector3.ZERO
		var open := 0.0
		for m: Mark in list:
			middle += (m.at + m.way * m.long * 0.4) / list.size()
			open += m.open / list.size()
		var spread := Vector3.ZERO
		for m: Mark in list:
			var v := m.at + m.way * m.long * 0.4 - middle
			spread += v * v / list.size()
		var body := _mark(LEAF, "mass", middle, Vector3.UP, Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU), 0.1, 0.1, clump)
		body.half = Vector3(sqrt(spread.x), sqrt(spread.y), sqrt(spread.z)) * 1.10
		body.half.y = minf(body.half.y, middle.y - 0.06)
		body.open = open
		body.own = 0.0
		body.id = -2.0


# 그물로 묶기 -----------------------------------------------------------------

var _v: PackedVector3Array
var _n: PackedVector3Array
var _uv: PackedVector2Array
var _c: PackedColorArray
var _k: PackedFloat32Array
var _i: PackedInt32Array


## tier 0 가까이, 1 중경, 2 원경. 중경과 원경은 차례가 앞선 낱장만 남기고 그만큼 크게 그린다.
func mesh(tier: int) -> ArrayMesh:
	_v = PackedVector3Array()
	_n = PackedVector3Array()
	_uv = PackedVector2Array()
	_c = PackedColorArray()
	_k = PackedFloat32Array()
	_i = PackedInt32Array()
	for s in shoots:
		_tube(s, tier)
	for m in marks:
		if m.id >= KEEP[tier]:
			continue
		_leaf(m, tier, GROW[tier] if m.id >= 0.0 else 1.0)
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _v
	data[Mesh.ARRAY_NORMAL] = _n
	data[Mesh.ARRAY_TEX_UV] = _uv
	data[Mesh.ARRAY_COLOR] = _c
	data[Mesh.ARRAY_CUSTOM0] = _k
	data[Mesh.ARRAY_INDEX] = _i
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return out


func _dot(p: Vector3, n: Vector3, uv: Vector2, c: Color, anchor: Vector3, id: float) -> int:
	_v.append(p)
	_n.append(n)
	_uv.append(uv)
	_c.append(c)
	_k.append_array([anchor.x, anchor.y, anchor.z, id])
	return _v.size() - 1


func _sway(p: Vector3) -> float:
	return clampf(0.10 + 0.90 * pow(clampf(p.y / maxf(tall, 0.1), 0.0, 1.0), 1.6), 0.0, 1.0)


## 잎철의 잔가지는 중경부터 잎 무리에 묻힌다. 잎 진 철에는 멀리서도 더 많이 남아야 떨기로 보인다.
func _twig_rank(s: Shoot) -> float:
	if s.level == 0:
		return -1.0
	if dress == "leaf":
		return s.id if s.bare or kind == "tan" else lerpf(KEEP[1], 1.0, s.id)
	return s.id / 0.30 * KEEP[2] if s.id < 0.30 else (remap(s.id, 0.30, 0.70, KEEP[2], KEEP[1]) if s.id < 0.70 else remap(s.id, 0.70, 1.0, KEEP[1], 1.0))


## 잎 무리 속에서 끝나는 큰 줄기. 뿌리에서부터 남기는 몫이다.
const CUT := {"ssari": 0.52, "guksu": 0.50, "saenggang": 0.66, "hwasal": 0.62, "jjille": 0.50, "cheoljjuk": 0.80}


func _tube(s: Shoot, tier: int) -> void:
	var id := _twig_rank(s)
	if id >= KEEP[tier]:
		return
	var sides: int = [[5, 3, 3], [4, 3, 3], [3, 3, 3]][tier][s.level]
	var knots := s.at.size() - 1
	# 큰 줄기의 위쪽은 중경부터 잎 무리 속에서 끝난다. 가까이의 그물에서는 넘어가기 전에 오므라든다.
	var cut := knots
	if dress == "leaf" and s.level == 0 and CUT.has(kind):
		cut = maxi(2, roundi(knots * float(CUT[kind])))
		if tier > 0:
			knots = cut
	var every: int = [1, 2, 3][tier]
	var stops: Array[int] = []
	for i in range(0, knots, every):
		stops.append(i)
	stops.append(knots)
	var way := (s.at[1] - s.at[0]).normalized()
	var a := way.cross(Vector3.UP)
	a = a.normalized() if a.length_squared() > 0.001 else Vector3.RIGHT
	var before := -1
	var run := 0.0
	for k in stops.size():
		var i: int = stops[k]
		var next: Vector3 = s.at[mini(i + every, knots)] - s.at[maxi(i - every, 0)]
		next = next.normalized() if next.length_squared() > 0.000001 else way
		a = (a - next * a.dot(next)).normalized()
		way = next
		var b := way.cross(a)
		if k:
			run += s.at[i].distance_to(s.at[stops[k - 1]])
		var first := _v.size()
		var c := Color(clampf(0.30 + 0.70 * s.at[i].y / maxf(tall, 0.1), 0.0, 1.0), absf(s.id) if s.level else fposmod(s.at[-1].x * 7.3 + s.at[-1].z * 3.1, 1.0), _sway(s.at[i]), WOOD / 8.0)
		for j in sides:
			var q := TAU * j / sides
			var n := a * cos(q) + b * sin(q)
			var wide := s.r[i] * (1.0 if s.flat >= 1.0 else (1.55 if j % 2 == 0 else s.flat)) * (0.4 if tier > 0 and i == cut else 1.0)
			_dot(s.at[i] + n * wide, n, Vector2(float(j) / sides, run), c, s.at[i], id if i <= cut else 0.995)
		if before >= 0:
			for j in sides:
				var j1 := (j + 1) % sides
				_i.append_array([before + j, first + j, before + j1, before + j1, first + j, first + j1])
		before = first


# 낱장의 윤곽. [왼쪽 폭의 몫, 길이의 몫]을 밑에서 끝까지 적는다. 오른쪽은 대칭이다.
const EDGE := {
	"oval": [[1.0, 0.44]],
	"lance": [[1.0, 0.36]],
	"tooth": [[1.0, 0.26], [0.56, 0.62]],
	"spoon": [[0.62, 0.34], [1.0, 0.70]],
	"lobe": [[0.74, 0.16], [1.0, 0.62], [0.40, 0.60]],
	"drop": [[1.0, 0.58]],
	"dab": [[0.82, 0.22], [1.0, 0.60]],
}


func _leaf(m: Mark, tier: int, grow: float) -> void:
	var c := Color(m.open, m.own, _sway(m.at), m.part / 8.0)
	match m.shape:
		"core":
			_core(m, tier, c)
		"mass":
			_mass(m, tier, c)
		"pad", "heap", "quilt":
			_heap(m, tier, grow, c)
		"pom", "bead", "catkin":
			_bead(m, tier, grow, c)
		"five", "star":
			_flower(m, tier, grow, c)
		"three":
			if tier == 0:
				for turn: float in [-0.95, 0.0, 0.95]:
					_blade(m, m.way.rotated(m.face, turn), m.long * (1.0 if turn == 0.0 else 0.86), m.wide * 0.72, "flat", c, tier, 1.0)
			else:
				_blade(m, m.way, m.long, m.wide * 1.30, "flat", c, tier, grow)
		"pinnate":
			if tier == 0:
				var side := m.way.cross(m.face)
				for j in 5:
					var t: float = [0.30, 0.30, 0.62, 0.62, 0.66][j]
					var out: Vector3 = m.way * 0.55 + side * [-0.9, 0.9, -0.8, 0.8, 0.0][j]
					_blade(m, out.normalized(), m.long * (0.46 if j < 4 else 0.44), m.wide * 0.36, "flat", c, tier, 1.0, m.way * m.long * t)
			else:
				_blade(m, m.way, m.long, m.wide * 0.94, "oval", c, tier, grow)
		_:
			_blade(m, m.way, m.long, m.wide, m.shape, c, tier, grow)


## 잎 한 장. 가까이서는 가운데 맥을 따라 접히고 둘레의 거리를 UV에 싣는다. 멀리서는 붓질 한 번이다.
func _blade(m: Mark, way: Vector3, long: float, wide: float, shape: String, c: Color, tier: int, grow: float, offset := Vector3.ZERO) -> void:
	var side := way.cross(m.face).normalized()
	var face := side.cross(way)
	var root := m.at + offset
	long *= grow
	wide *= grow * 0.5
	if tier > 0 or shape == "flat":
		var a := _dot(root, m.mass, Vector2(0.6, 0.0), c, m.at, m.id)
		_dot(root + way * long * 0.46 - side * wide, m.mass, Vector2(0.6, -1.0), c, m.at, m.id)
		_dot(root + way * long - face * long * 0.10, m.mass, Vector2(0.6, 0.0), c, m.at, m.id)
		_dot(root + way * long * 0.46 + side * wide, m.mass, Vector2(0.6, 1.0), c, m.at, m.id)
		_i.append_array([a, a + 1, a + 2, a, a + 2, a + 3])
		return
	var rim: Array = EDGE[shape]
	# 속을 채우는 붓자리(dab)에는 둘레와 맥을 긋지 않는다. 그으면 큰 잎으로 보인다
	var on := func(x: float, y: float) -> Vector2: return Vector2(0.6, 1.0) if shape == "dab" else Vector2(x, y)
	var middle := _dot(root + way * long * 0.48 - face * wide * 0.34, m.mass, on.call(1.0, 0.0), c, m.at, m.id)
	var first := _dot(root, m.mass, on.call(0.0, 0.0), c, m.at, m.id)
	for q: Array in rim:
		_dot(root + way * long * q[1] - side * wide * q[0], m.mass, on.call(0.0, -1.0), c, m.at, m.id)
	_dot(root + way * long - face * long * 0.10, m.mass, on.call(0.0, 0.0), c, m.at, m.id)
	for j in range(rim.size() - 1, -1, -1):
		_dot(root + way * long * rim[j][1] + side * wide * rim[j][0], m.mass, on.call(0.0, 1.0), c, m.at, m.id)
	var n := _v.size() - first
	for j in n:
		_i.append_array([middle, first + j, first + (j + 1) % n])


## 꽃 한 송이. 다섯 갈래이고 가운데가 우묵하다. star는 자잘한 꽃이라 네모 두 장으로 줄인다.
func _flower(m: Mark, tier: int, grow: float, c: Color) -> void:
	var up := m.way
	var a := up.cross(m.face).normalized()
	var b := up.cross(a)
	var r := m.long * 0.5 * grow
	if tier > 0 or m.shape == "star":
		var first := _v.size()
		for j in 4:
			var q := TAU * j / 4.0 + m.own * 3.0
			_dot(m.at + (a * cos(q) + b * sin(q)) * r * 1.12, m.mass, Vector2(0.55, 0.0), c, m.at, m.id)
		_i.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
		return
	var middle := _dot(m.at - up * r * 0.42, m.mass, Vector2(1.0, 0.0), c, m.at, m.id)
	for j in 10:
		var q := TAU * j / 10.0 + m.own * 3.0
		var far := 1.0 if j % 2 == 0 else 0.60
		_dot(m.at + (a * cos(q) + b * sin(q)) * r * far + up * r * (0.10 if j % 2 == 0 else -0.06), m.mass, Vector2(0.0, 1.0 if j % 2 == 0 else -1.0), c, m.at, m.id)
	for j in 10:
		_i.append_array([middle, middle + 1 + j, middle + 1 + (j + 1) % 10])


## 꽃송이, 열매, 버들강아지. 여덟 면의 알이다.
func _bead(m: Mark, tier: int, grow: float, c: Color) -> void:
	var up := m.way
	var a := up.cross(m.face)
	a = a.normalized() if a.length_squared() > 0.001 else up.cross(Vector3.RIGHT).normalized()
	var b := up.cross(a)
	var long := m.long * grow
	var r := m.wide * 0.5 * grow
	var middle := m.at + up * long * 0.45
	if tier > 0:
		var first := _dot(m.at, m.mass, Vector2(0.5, 0.0), c, m.at, m.id)
		_dot(middle + a * r, m.mass, Vector2(0.5, 1.0), c, m.at, m.id)
		_dot(m.at + up * long, m.mass, Vector2(0.5, 0.0), c, m.at, m.id)
		_dot(middle - a * r, m.mass, Vector2(0.5, -1.0), c, m.at, m.id)
		_i.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
		return
	var low := _dot(m.at, -up, Vector2(0.5, 0.0), c, m.at, m.id)
	var high := _dot(m.at + up * long, up, Vector2(0.5, 0.0), c, m.at, m.id)
	var ring := _v.size()
	for j in 4:
		var q := TAU * j / 4.0
		var n := a * cos(q) + b * sin(q)
		_dot(middle + n * r, (n + up * 0.2).normalized(), Vector2(0.5, 0.0), c, m.at, m.id)
	for j in 4:
		_i.append_array([low, ring + j, ring + (j + 1) % 4, high, ring + (j + 1) % 4, ring + j])


## 잎 뭉치의 속. 몸(mass)과 같은 붓점으로 칠한다.
func _core(m: Mark, tier: int, c: Color) -> void:
	var sides: int = [7, 5, 4][tier]
	c.r = 0.34
	var a := m.face
	var b := Vector3.UP.cross(a)
	var top := _dot(m.at + Vector3.UP * m.long * 0.5, Vector3.UP, Vector2(0.5, 0.0), c, m.at, m.id)
	var low := _dot(m.at - Vector3.UP * m.long * 0.40, Vector3.DOWN, Vector2(0.5, 0.0), c, m.at, m.id)
	var ring := _v.size()
	for y: float in [0.26, -0.22]:
		for j in sides:
			var q := TAU * (j + (0.5 if y < 0.0 else 0.0)) / sides
			var n := a * cos(q) + b * sin(q)
			var r := m.wide * 0.5 * (0.84 + 0.13 * sin(q * 3.0 + m.clump))
			_dot(m.at + n * r + Vector3.UP * m.long * y, (n + Vector3.UP * y).normalized(), Vector2(0.5, 0.0), c, m.at, m.id)
	for j in sides:
		var j1 := (j + 1) % sides
		_i.append_array([top, ring + j, ring + j1, low, ring + sides + j1, ring + sides + j])
		_i.append_array([ring + j, ring + sides + j, ring + j1, ring + j1, ring + sides + j, ring + sides + j1])


## 잎 무리의 몸. 울퉁불퉁한 알이고 위는 트이고 밑은 그늘진다.
func _mass(m: Mark, tier: int, c: Color) -> void:
	var sides: int = [7, 7, 5][tier]
	var rows: Array = [[0.86, 0.50], [0.18, 0.98], [-0.52, 0.80]] if tier < 2 else [[0.70, 0.68], [-0.30, 0.92]]
	var top := _bump(m, Vector3.UP, 0.94, c)
	var ring := _v.size()
	for k in rows.size():
		for j in sides:
			var q := TAU * (j + 0.5 * (k % 2)) / sides
			var n := Vector3(cos(q) * rows[k][1], rows[k][0], sin(q) * rows[k][1]).normalized()
			_bump(m, n, 1.0 + 0.20 * sin(3.0 * q + 1.7 * m.clump + k) + 0.09 * sin(7.0 * q + m.clump), c)
	var low := _bump(m, Vector3.DOWN, 0.80, c)
	for j in sides:
		var j1 := (j + 1) % sides
		_i.append_array([top, ring + j, ring + j1])
		for k in rows.size() - 1:
			var a := ring + k * sides
			var b := a + sides
			var turn := 1 if k % 2 else 0  # 어긋난 두 줄을 잇는다
			_i.append_array([a + j, b + (j + turn) % sides, a + j1, a + j1, b + (j + turn) % sides, b + (j1 + turn) % sides])
		var last := ring + (rows.size() - 1) * sides
		_i.append_array([low, last + j1, last + j])


func _bump(m: Mark, n: Vector3, lump: float, c: Color) -> int:
	c.r = clampf(m.open + 0.34 * n.y, 0.06, 0.90)
	var out := (n / m.half.max(Vector3.ONE * 0.05) * m.half.y + Vector3.UP * 0.25).normalized()
	return _dot(m.at + n * m.half * lump, out, Vector2(0.5, 1.0), c, m.at, m.id)


## 눈. 밑은 가지를 감싸고 위는 둥글다. 가장자리는 고르지 않다.
func _heap(m: Mark, tier: int, grow: float, c: Color) -> void:
	var up := m.way
	var a := m.face
	var b := up.cross(a).normalized()
	var stretch := m.open if m.shape == "pad" else 1.0
	var r := m.wide * 0.5 * grow
	var high := m.long * grow
	var sides: int = [[7, 5, 4], [12, 8, 6], [11, 7, 5]][["pad", "heap", "quilt"].find(m.shape)][tier]
	c.r = 1.0
	c.a = SNOW / 8.0
	if m.shape == "heap":
		c.b = 0.0
	var top := _dot(m.at + up * high * (0.80 if m.shape == "pad" else 1.0), up, Vector2(1.0, 0.0), c, m.at, m.id)
	# 단면. [가운데에서 나온 몫, 높이의 몫]을 위에서 아래로 적는다. 가까이서는 어깨가 둥글고 밑은 가지를 감아 든다
	var profile: Array = {
		"pad": [[0.60, 0.62], [1.0, 0.20], [0.80, -0.24]],
		"heap": [[0.70, 0.70], [1.0, 0.0]],
		"quilt": [[0.58, 0.80], [0.90, 0.36], [1.0, -0.62]],
	}[m.shape]
	if tier > 0:
		profile = [profile[-1]] if m.shape != "pad" else [[1.0, -0.10]]
	var before := -1
	for k in profile.size():
		var first := _v.size()
		var rim := k == profile.size() - 1
		for j in sides:
			var q := TAU * j / sides
			var n := a * cos(q) + b * sin(q)
			var ragged := 1.0 + (0.17 * sin(q * 3.0 + 11.0 * m.own) + 0.09 * sin(q * 5.0 + 5.0 * m.own)) * (1.0 if rim else 0.45)
			var y: float = profile[k][1]
			if m.shape == "quilt" and rim:
				y += 0.30 * sin(q * 4.0 + 7.0 * m.own)  # 이불자락은 잎 뭉치의 옆구리까지 고르지 않게 흘러내린다
			var p := m.at + (a * cos(q) * stretch + b * sin(q)) * r * float(profile[k][0]) * ragged + up * high * y
			_dot(p, (n * float(profile[k][0]) + up * (y + 0.42)).normalized(), Vector2(0.0 if rim else 0.6, 0.0), c, m.at, m.id)
		for j in sides:
			var j1 := (j + 1) % sides
			if before < 0:
				_i.append_array([top, first + j, first + j1])
			else:
				_i.append_array([before + j, first + j, before + j1, before + j1, first + j, first + j1])
		before = first
