extends RefCounted
## G–I 폭포의 물안개. 낙수가 소를 때리는 줄에서 피어 흰 물줄기의 양옆으로 풀리고, 물길을 따라 물 위를 낮게 흐르다 잦아든다.
## 여기서는 피는 자리와 갈 길만 놓는다. 피고 풀리는 때와 붓, 바람은 vapour.gdshader가 맡는다. 충돌, 판정, 카메라는 갖지 않는다.
##
## 수와 크기는 물이 때리는 힘(유량 x 낙차)에서, 퍼지는 폭은 물줄기와 소의 폭에서, 가는 쪽은 그 폭포가 떨어지며 나가는 쪽과 course.gd가
## 놓은 물길의 줄에서 온다. 세상의 어느 축에도 매이지 않는다.
##
## UV       장의 귀(-1..1).  누운 것은 물길을 가로지른 자리와 흘러온 거리(m)
## UV2      반너비와 반높이(m).  누운 것은 가장자리의 몫과 겹의 번호
## CUSTOM0  한살이 동안 가는 길(m), 피는 자리에서 수면이나 땅까지의 높이.  방울은 튀는 빠르기(m/s)
## CUSTOM1  제비, 한살이(s), 가장 짙을 때의 짙기, 갈래 + 8 x 폭포의 차례
## COLOR    폭포가 나가는 쪽(x, z), 물줄기의 어느 쪽인가와 솟는 높이(_lob), 포말에 가까운 몫

const SHADER := preload("res://art/shared/hydro/vapour.gdshader")
const CUSTOMS := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
const FOAM := 0
const BLOOM := 1
const DRIFT := 2
const SKIM := 3
const DROP := 4
const LOB := 8.0  # 한 값에 적는 솟는 높이의 한계(m). vapour.gdshader에도 있다
const CROWD := 1.9  # 폭포를 바라볼 때 한자리에 겹쳐도 되는 짙기의 합
const CORNERS: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]

## 그물 한 장
class Sheet:
	var points := PackedVector3Array()
	var tex := PackedVector2Array()
	var extra := PackedVector2Array()
	var paths := PackedFloat32Array()
	var notes := PackedFloat32Array()
	var tints := PackedColorArray()
	var indices := PackedInt32Array()

	func point(p: Vector3, uv: Vector2, uv2: Vector2, path: Vector4, note: Vector4, tint: Color) -> void:
		points.append(p)
		tex.append(uv)
		extra.append(uv2)
		paths.append_array(PackedFloat32Array([path.x, path.y, path.z, path.w]))
		notes.append_array(PackedFloat32Array([note.x, note.y, note.z, note.w]))
		tints.append(tint)

	func card(p: Vector3, size: Vector2, path: Vector4, note: Vector4, tint: Color) -> void:
		for corner: Vector2 in CORNERS:
			point(p, corner, size, path, note, tint)
		var n := points.size() - 4
		indices.append_array(PackedInt32Array([n, n + 2, n + 3, n, n + 3, n + 1]))

	func row(bands: int) -> void:
		var first := points.size() - 2 * (bands + 1)
		for a: int in range(first, first + bands):
			var b := a + bands + 1
			indices.append_array(PackedInt32Array([a, b, b + 1, a, b + 1, a + 1]))

	func emit(mesh: ArrayMesh, title: String) -> void:
		if indices.is_empty():
			return
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_TEX_UV] = tex
		arrays[Mesh.ARRAY_TEX_UV2] = extra
		arrays[Mesh.ARRAY_COLOR] = tints
		arrays[Mesh.ARRAY_CUSTOM0] = paths
		arrays[Mesh.ARRAY_CUSTOM1] = notes
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, CUSTOMS)
		mesh.surface_set_name(mesh.get_surface_count() - 1, title)

var _low := Sheet.new()  # 수면에 누운 것
var _air := Sheet.new()  # 선 것. 넓고 엷은 것부터 방울까지 뒤에서 앞으로 칠할 차례대로 놓는다
var _ground: RefCounted
var _rng := RandomNumberGenerator.new()
var _own := -8  # 지금 놓는 폭포의 차례 x 8
var _cards: Array[Array] = []  # 지금 폭포에 놓으려는 장. 자리, 크기, 갈 길, 때와 짙기, 빛깔


func setup(ground: RefCounted) -> void:
	_ground = ground


func emit(mesh: ArrayMesh) -> void:
	_low.emit(mesh, "skim")
	_air.emit(mesh, "spray")


## 폭포 하나. landing은 drop.gd가 준 닿는 줄, rows는 그 물을 받아 내려가는 물길의 줄, flow는 유량(m³/s)이다.
func rise(fall: Dictionary, landing: Dictionary, rows: Array, flow: float) -> void:
	_rng.seed = hash(fall["id"])
	_own += 8
	var drop: float = fall["drop"]
	var force := 0.6 * clampf(log(flow * drop / 1.2) / log(64.0), 0.0, 1.0) + 0.4 * clampf(log(drop / 2.5) / log(42.0), 0.0, 1.0)
	var tall := minf(lerpf(0.9, 11.2, pow(force, 1.3)), 0.30 * drop)  # 가장 높이 피는 것의 마루
	var half: float = landing["half"]
	var tint := Color(landing["out"].x * 0.5 + 0.5, landing["out"].z * 0.5 + 0.5, 0.0, 1.0)
	_lay(rows, force, tint)
	_drift(rows, force, tint)
	_bloom(landing, half, tall, force, tint)
	_foam(landing, half, tall, force, tint)
	_settle(landing)
	_splash(landing, half, force, tint)


## 폭포를 바라보는 눈에 이미 짙은 자리에는 더 놓지 않는다. 옆으로 풀리지 못하는 좁은 협곡에서도 벽처럼 막히지 않고 뒤의 벼랑이 비친다.
## 자리는 포말, 피는 것, 흐르는 것의 차례로 준다.
func _settle(landing: Dictionary) -> void:
	var kept: Array[Array] = []
	_cards.reverse()
	for card: Array in _cards:
		var path: Vector4 = card[2]
		var mid: Vector3 = card[0] + 0.6 * Vector3(path.x, path.y, path.z)
		var at := Vector3(mid.dot(landing["side"]), 0.6 * path.y - path.w + 0.8 * LOB * absf(card[4].b * 2.0 - 1.0), mid.dot(landing["out"]))
		var heap: float = card[3].z
		for other: Array in kept:
			heap += other[3].z * maxf(0.0, 1.0 - ((at - other[5]) / Vector3(other[1].x, other[1].y, 20.0)).length_squared())
		if heap < CROWD:
			kept.append(card + [at])
	kept.reverse()
	for card: Array in kept:
		_air.card(card[0], card[1], card[2], card[3], card[4])
	_cards.clear()


## 흰 물줄기의 양옆. 한가운데는 비워 흰빛을 가리지 않는다. 넓고 엷은 바탕을 먼저 깔고 그 위에 덩이를 피운다.
## 물기가 무거워서 솟은 것은 옆으로 풀리며 도로 내려앉는다.
func _bloom(landing: Dictionary, half: float, tall: float, force: float, tint: Color) -> void:
	var out: Vector3 = landing["out"]
	var base := 2 * roundi(lerpf(1.0, 6.0, force))
	for k: int in base + 2 * roundi(lerpf(3.0, 14.0, force)):
		var hand := 1.0 if k % 2 == 0 else -1.0
		var side: Vector3 = landing["side"] * hand
		var broad := k < base
		var wide := tall * (_rng.randf_range(0.90, 1.25) if broad else _rng.randf_range(0.38, 0.72))
		var size := Vector2(wide, wide * (_rng.randf_range(0.38, 0.50) if broad else _rng.randf_range(0.58, 0.78)))
		var from: Vector3 = landing["foot"] + side * half * _rng.randf_range(0.6, 1.2) + out * _rng.randf_range(0.5, 1.4 + 1.6 * force)
		if broad:
			from += side * 0.45 * wide
		from.y += 0.5 * size.y
		var path := side * _rng.randf_range(0.35, 1.25) * (half + 0.85 * tall) + out * _rng.randf_range(0.15, 1.7) * tall
		tint.b = _lob(hand, tall * (_rng.randf_range(0.05, 0.15) if broad else _rng.randf_range(0.12, 0.55)))
		tint.a = _rng.randf_range(0.30, 0.45) if broad else _rng.randf_range(0.55, 0.95)
		_cards.append([from, size, _over(from, path, landing["foot"].y, size.y),
			Vector4(_rng.randf(), lerpf(3.6, 5.8, force) * _rng.randf_range(0.8, 1.35) * (1.7 if broad else 1.0), 0.34 if broad else 0.48, _own + BLOOM), tint])


## 물줄기의 어느 쪽인가와 솟는 높이(m)를 한 값에 적는다.
static func _lob(hand: float, high: float) -> float:
	return 0.5 + 0.5 * signf(hand) * clampf(high / LOB, 0.01, 1.0)


## 물이 때리는 줄에 낮게 이는 짙은 것. 물안개가 여기에 뿌리를 둔다.
func _foam(landing: Dictionary, half: float, tall: float, force: float, tint: Color) -> void:
	for k: int in roundi(lerpf(5.0, 14.0, force)):
		var s := _rng.randf_range(-1.12, 1.12)
		var out: Vector3 = landing["out"]
		var from: Vector3 = landing["foot"] + landing["side"] * half * s + out * _rng.randf_range(0.15, 0.7 + 0.5 * force)
		var wide := lerpf(0.45, 1.25, force) * _rng.randf_range(0.7, 1.25)
		var size := Vector2(wide, wide * _rng.randf_range(0.5, 0.7))
		from.y += 0.4 * size.y
		var path: Vector3 = landing["side"] * signf(s) * _rng.randf_range(0.1, 0.7) * wide + out * _rng.randf_range(0.2, 0.9) * wide
		tint.b = _lob(s, _rng.randf_range(0.1, 0.4) * wide)
		tint.a = 1.0
		_cards.append([from, size, Vector4(path.x, path.y, path.z, landing["foot"].y - from.y),
			Vector4(_rng.randf(), _rng.randf_range(1.8, 3.0), 0.50, _own + FOAM), tint])


## 물길을 따라 낮게 흐르는 것. 굽이를 돌고 물가의 돌 위로 조금 넘친다.
func _drift(rows: Array, force: float, tint: Color) -> void:
	var from_run: float = rows[1].run
	var reach := minf(lerpf(8.0, 62.0, force), rows[-1].run - from_run - 3.0)
	if reach < 2.0:
		return
	var area := 0.0
	for row in rows.slice(1):
		if row.run < from_run + reach:
			area += 0.5 * row.shore[0].distance_to(row.shore[1])
	var count := mini(roundi(lerpf(4.0, 12.0, force) + 0.065 * area), 54)  # 좁은 개울에 겹겹이 쌓이지 않게 물의 넓이를 따른다
	for k: int in count:
		var life := _rng.randf_range(8.0, 13.0)
		var at := pow((k + _rng.randf()) / count, 1.15) * reach
		var a = _row(rows, from_run + at)
		var b = _row(rows, from_run + at + life * (lerpf(0.16, 0.42, force) + 0.25 * a.speed))
		var u := pow(_rng.randf(), 0.7) * (1.0 if _rng.randf() < 0.5 else -1.0)  # 가운데보다 물가의 돌 곁에 더 머문다
		var over := _rng.randf_range(0.1, 1.5)
		var p := _across(a, u, over)
		var q := _across(b, u * 1.05, over)
		var close := 1.0 - smoothstep(0.0, 0.5 * reach, at)
		var wide := lerpf(1.6, 5.2, force) * _rng.randf_range(0.7, 1.25)
		var size := Vector2(wide, wide * _rng.randf_range(0.22, 0.32) * lerpf(1.0, 2.0, close))
		var from := Vector3(p.x, clampf(_ground.height(p.x, p.y), a.up, a.up + 1.0) + 0.52 * size.y, p.y)
		tint.b = _lob(u, 0.0)
		tint.a = 0.25 + 0.40 * close
		_cards.append([from, size, _over(from, Vector3(q.x - p.x, b.up - a.up, q.y - p.y), a.up, size.y),
			Vector4(_rng.randf(), life, 0.86 - 0.22 * close - 0.40 * smoothstep(0.5 * reach, reach, at), _own + DRIFT), tint])


## 수면에 누운 두 겹. 물길의 줄을 그대로 따라 굽이에서도 결이 물과 함께 돈다.
func _lay(rows: Array, force: float, tint: Color) -> void:
	var from_run: float = rows[1].run
	var reach := minf(lerpf(8.0, 62.0, force), rows[-1].run - from_run - 1.5)
	if reach < 2.0:
		return
	var steps := maxi(3, ceili(reach / 1.5))
	for layer: int in 2:
		var lift := lerpf(0.10, 0.18, force) if layer == 0 else lerpf(0.28, 0.55, force)
		for n: int in steps + 1:
			var row = _row(rows, from_run + reach * n / steps)
			var fade := (1.0 - smoothstep(0.35, 1.0, float(n) / steps)) * smoothstep(0.0, 0.12, float(n) / steps)
			for i: int in 7:
				var u := i / 3.0 - 1.0
				var p := _across(row, u, 0.7)
				var y := maxf(row.up, minf(_ground.height(p.x, p.y), row.up + 0.8)) + lift
				_low.point(Vector3(p.x, y, p.y), Vector2((p - row.mid).length() * signf(u), row.run), Vector2(1.0 - smoothstep(0.55, 1.0, absf(u)), layer),
					Vector4(0.0, 0.0, 0.0, 0.0), Vector4(0.5, 1.0, fade * lerpf(0.30, 0.45, force), _own + SKIM), Color(tint.r, tint.g, 0.5, 0.25))
			if n > 0:
				_low.row(6)


## 튀는 방울. 물이 때리는 줄에서 부챗살로 나되 벼랑 쪽으로는 나지 않는다.
func _splash(landing: Dictionary, half: float, force: float, tint: Color) -> void:
	for k: int in roundi(lerpf(40.0, 190.0, force)):
		var s := _rng.randf_range(-1.1, 1.1)
		var out: Vector3 = landing["out"]
		var from: Vector3 = landing["foot"] + landing["side"] * half * s + out * _rng.randf_range(0.1, 0.4 + 0.7 * force) + Vector3.UP * 0.04
		var flight := _rng.randf_range(0.30, lerpf(0.55, 1.45, force))
		var pace: Vector3 = landing["side"] * (s + _rng.randf_range(-0.3, 0.3)) * lerpf(1.0, 4.2, force) + out * _rng.randf_range(0.0, lerpf(0.8, 2.6, force))
		pace.y = 4.905 * flight
		tint.b = _lob(s, 0.0)
		tint.a = 1.0
		_air.card(from, Vector2.ONE * _rng.randf_range(0.016, lerpf(0.030, 0.062, force)), Vector4(pace.x, pace.y, pace.z, 0.0),
			Vector4(_rng.randf(), flight, 0.70, _own + DROP), tint)


## 가는 길의 끝이 비탈에 묻히면 그 등을 타고 오르게 하고, 너무 가파르면 그 앞에서 멎는다. 넷째 값은 수면까지의 높이다.
func _over(from: Vector3, path: Vector3, floor_y: float, size: float) -> Vector4:
	for _turn: int in 5:
		var end := from + path
		var land: float = _ground.height(end.x, end.z)
		if land <= floor_y + 1.2:
			break
		path.x *= 0.72
		path.z *= 0.72
	var end := from + path
	path.y = maxf(path.y, _ground.height(end.x, end.z) + 0.35 * size - from.y)
	return Vector4(path.x, path.y, path.z, floor_y - from.y)


static func _row(rows: Array, run: float):
	var n := 1
	while n < rows.size() - 1 and rows[n].run < run:
		n += 1
	return rows[n]


## 줄을 가로지른 자리. u는 가운데에서 물가까지이고 over는 물가 밖으로 더 나가는 거리(m)다.
static func _across(row, u: float, over: float) -> Vector2:
	var shore: Vector2 = row.shore[1] if u > 0.0 else row.shore[0]
	var arm: Vector2 = shore - row.mid
	return row.mid + arm.normalized() * (arm.length() + over) * absf(u)
