extends RefCounted
## 물가의 지도 한 장. 그려진 물의 그물에서 수면의 높이와 물가까지의 거리를 재어 땅의 재질에 건넨다.
## 땅은 그 값으로 젖은 흙과 물 밑에 비치는 흙빛을 칠하고, 물은 제 가장자리가 땅에 스미는 폭을 정한다(shoal.gdshaderinc).
## 그래서 물과 땅이 그물의 변에서 갈리지 않는다.
##
## 지형, 충돌, 수심, 물의 그물은 읽기만 한다. 물이 없는 맵에는 부르지 않으며 그때 땅은 한 점도 달라지지 않는다.

const CELL := 1.0  # 한 칸, m
const REACH := 5.0  # 물가 밖으로 적는 거리, m. 그리는 것은 4 m 안에서 끝난다
const NONE := 99.0  # 물에서 먼 칸
const PACE := 0.5  # 한 줄에서 옆으로 옮기는 걸음, m
const GAP := 1.5  # 두 줄의 가운데가 이보다 멀면 다른 물길이다
const PLUNGE := 1.2  # 1 m 나가는 동안 이보다 더 떨어지면 벽을 타는 낙수라 물가가 없다

## 물의 그물 한 줄에서 물가의 두 점과 수면만 추린 것
class Cut:
	var mid: Vector2
	var arm: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]  # 가운데에서 왼쪽, 오른쪽 물가까지
	var up: float

var field: ImageTexture
var frame: Vector4  # 첫 칸의 모서리 x, z, 1 m의 칸 수, 둔치의 너비
var _origin: Vector2
var _size: Vector2i
var _map := PackedFloat32Array()  # 칸마다 [수면의 높이, 물가에서 벗어난 거리, 물에서 멀어지는 쪽 x, z]. 물속은 거리가 음수다
var _wet := PackedInt32Array()  # 적힌 칸


func _init(bounds: Rect2) -> void:
	_origin = bounds.position
	_size = Vector2i((bounds.size / CELL).ceil())
	_map.resize(_size.x * _size.y * 4)
	_map.fill(NONE)


## 물의 면 하나를 읽는다. 한 줄은 가로 -1에서 시작해 1에서 끝난다. margin은 물가의 가로다. 그 밖은 둑에 묻은 자락이다.
func read(points: PackedVector3Array, tex: PackedVector2Array, margin: float) -> void:
	var strip: Array[Cut] = []
	var first := 0
	for n: int in points.size():
		if tex[n].x < 0.999:
			continue
		var cut := _cut(points, tex, first, n, margin)
		first = n + 1
		if not strip.is_empty():
			var last := strip[-1]
			var far := last.mid.distance_to(cut.mid)
			if far > GAP or absf(last.up - cut.up) > PLUNGE * maxf(far, 0.1):
				_lay(strip)
				strip = []
		strip.append(cut)
	_lay(strip)


## 다 읽은 다음 한 번 부른다. skins는 땅과 벽의 재질, room은 물가에 흙이 드러나는 폭의 배율이다. 풀과 눈이 물에 바짝 닿는 골짜기는 좁다.
func dress(skins: Array, room := 1.0) -> void:
	_fill()
	field = ImageTexture.create_from_image(Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_RGBAF, _map.to_byte_array()))
	frame = Vector4(_origin.x, _origin.y, 1.0 / CELL, room)
	for skin: ShaderMaterial in skins:
		if skin == null:
			continue
		skin.set_shader_parameter("shoal_field", field)
		skin.set_shader_parameter("shoal_frame", frame)


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func _cut(points: PackedVector3Array, tex: PackedVector2Array, first: int, last: int, margin: float) -> Cut:
	while first < last and tex[first].x < -margin - 0.001:
		first += 1
	while last > first and tex[last].x > margin + 0.001:
		last -= 1
	var out := Cut.new()
	var core := first
	for n: int in range(first, last + 1):
		if absf(tex[n].x) < absf(tex[core].x):
			core = n
	out.mid = _flat(points[core])
	out.arm[0] = _flat(points[first]) - out.mid
	out.arm[1] = _flat(points[last]) - out.mid
	# 모래턱을 넘는 자리에서는 가운데 점이 들려 있다. 물가의 점과 견주어 낮은 쪽이 수면이다.
	out.up = minf(points[core].y, maxf(points[first].y, points[last].y))
	return out


func _lay(strip: Array[Cut]) -> void:
	if strip.size() < 2:  # 낙수의 끝자락처럼 이어지지 않는 줄
		return
	var last := strip.size() - 1
	for n: int in strip.size():
		var cut := strip[n]
		var a := strip[maxi(n - 1, 0)]
		var b := strip[mini(n + 1, last)]
		var long := a.mid.distance_to(b.mid)
		var way := (b.mid - a.mid) / long if long > 0.01 else Vector2.ZERO
		var slope := (b.up - a.up) / long if long > 0.01 else 0.0
		for side: int in 2:
			var half := cut.arm[side].length()
			var out := cut.arm[side] / half if half > 0.01 else cut.arm[1 - side].normalized() * -1.0
			var s := 0.0
			while s < half + REACH:
				var p := cut.mid + out * s
				var i := Vector2i(((p - _origin) / CELL).floor())
				# 걸음마다 닿은 칸의 가운데로 옮겨 적는다. 수면은 물길의 기울기만큼, 거리는 옆으로 벗어난 만큼 고친다.
				var off := _origin + (Vector2(i) + Vector2(0.5, 0.5)) * CELL - p
				_put(i, cut.up + clampf(slope, -PLUNGE, PLUNGE) * off.dot(way), s - half + off.dot(out), out)
				s += PACE
	_cap(strip[0], strip[1])
	_cap(strip[last], strip[last - 1])


## 물길의 끝. 물가가 가로로 잘리지 않고 끝을 둥글게 돌아 나오게 한다.
func _cap(end: Cut, before: Cut) -> void:
	var way := end.mid - before.mid
	var a := end.mid + end.arm[0]
	var b := end.mid + end.arm[1]
	var span := b - a
	var low := Vector2i(((a.min(b) - _origin) / CELL - Vector2.ONE * REACH).floor())
	var high := Vector2i(((a.max(b) - _origin) / CELL + Vector2.ONE * REACH).ceil())
	for z: int in range(low.y, high.y + 1):
		for x: int in range(low.x, high.x + 1):
			var c := _origin + (Vector2(x, z) + Vector2(0.5, 0.5)) * CELL
			if (c - end.mid).dot(way) < 0.0:
				continue
			var t := clampf((c - a).dot(span) / maxf(span.length_squared(), 1e-4), 0.0, 1.0)
			_put(Vector2i(x, z), end.up, c.distance_to(a + span * t), (a + span * t).direction_to(c))


func _put(i: Vector2i, up: float, away: float, out: Vector2) -> void:
	if i.x < 0 or i.y < 0 or i.x >= _size.x or i.y >= _size.y or away > REACH:
		return
	var k := (i.y * _size.x + i.x) * 4
	if away < _map[k + 1]:
		if _map[k + 1] == NONE:
			_wet.append(k >> 2)
		_map[k] = up
		_map[k + 1] = away
		_map[k + 2] = out.x
		_map[k + 3] = out.y


## 굽이의 바깥에서는 줄과 줄 사이가 벌어져 칸이 빈다. 둘레가 둘 이상 적힌 빈칸을 메운다.
func _fill() -> void:
	var holes := {}  # 빈칸 → 둘레에 적힌 칸들
	for k: int in _wet:
		var x := k % _size.x
		var z := k / _size.x
		if x == 0 or z == 0 or x == _size.x - 1 or z == _size.y - 1:
			continue
		for near: int in [k - 1, k + 1, k - _size.x, k + _size.x]:
			if _map[near * 4 + 1] == NONE:
				holes.get_or_add(near, []).append(k)
	for k: int in holes:
		var ring: Array = holes[k]
		if ring.size() < 2:
			continue
		for n: int in 4:
			var sum := 0.0
			for near: int in ring:
				sum += _map[near * 4 + n]
			_map[k * 4 + n] = sum / ring.size()
