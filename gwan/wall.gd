extends Node3D
## pieces/의 관문 석축. 그림은 BOSS의 gate.gd가 맡고 여기서는 몸과 카메라를 막는 면만 세운다.
## 홍예는 끝까지 뚫려 있고 문짝에는 충돌이 없다. 잠긴 관문은 전처럼 문 뒤의 진입 판정이 맡는다.
const MapData = preload("res://src/map_data.gd")
const Solids = preload("res://src/geo/solids.gd")
# 맵별 배율(x/18)과 높이·앞뒤 이동(y, z). 그림(gate.gd)도 여기서 읽는다.
# l의 1.1배는 판정(폭 13 m)이 홍예를 다 덮는 가장 큰 배율이다.
const FIT := {
	"f": Vector3(13.5, -0.26, 0.0),
	"i": Vector3(17.8, -0.26, 0.0),
	"l": Vector3(19.8, -0.26, 0.0),
	"o": Vector3(15.75, -0.21, 0.0),
}
# 맵의 solids에서 이 석축이 맡은 줄. l_gate는 이미 관문으로 오르는 길의 이름이라 L만 다르게 부른다.
const ROW := {"f": "f_gate", "i": "i_gate", "l": "l_gwan", "o": "o_gate"}
# 채색한 석축에서 잰 값(모델 단위). x는 반폭, y는 앞뒤 반깊이다.
const FOOT := Vector2(15.66, 8.41)
const HEAD := Vector2(15.17, 8.20)
const CAP := 12.34
const RADIUS := 6.17
const SPRING := 4.38
const RISE := 5.80
const SUNK := -2.0  # 고르지 않은 땅에서 밑이 뜨지 않게 묻는 깊이
const ARC := 14

@export var map_source: GDScript:
	set(value):
		map_source = value
		if value == null or has_node(^"solid"):
			return
		var data := MapData.read(value)
		for row: Dictionary in data.props:
			if row.id == "BOSS":
				_gate = Transform3D(Basis(Vector3.UP, deg_to_rad(row.yaw)), row.pos)
				Solids._attach(self, "solid", 1, ROW[data.map], "boulder", _gate * tower_transform(data.map) * _stone())

var _gate: Transform3D


# 관문은 데이터의 높이가 아니라 발밑의 바닥에 놓인다. 그림과 같은 만큼 내린다.
func _ready() -> void:
	var stage := get_parent().get_parent() if get_parent() else null
	if stage and "ground" in stage and stage.ground:
		var at := _gate.origin
		$solid.position.y = stage.ground.height(at.x, at.z) - at.y


static func tower_transform(key: String) -> Transform3D:
	var fit: Vector3 = FIT[key]
	return Transform3D(Basis.from_scale(Vector3.ONE * (fit.x / 18.0)), Vector3(0, fit.y, fit.z))


## 앞뒤 면, 양 끝, 마루, 홍예 안쪽. 위로 갈수록 좁아지는 석축을 그대로 따른다.
static func _stone() -> PackedVector3Array:
	var rim := PackedVector2Array([Vector2(-RADIUS, SUNK)])
	for i in ARC + 1:
		var turn := PI * (1.0 - float(i) / ARC)
		rim.append(Vector2(RADIUS * cos(turn), SPRING + RISE * sin(turn)))
	rim.append(Vector2(RADIUS, SUNK))
	var faces := PackedVector3Array()
	for z: float in [1.0, -1.0]:
		var out := Vector3(0, 0, z)
		for side: float in [-1.0, 1.0]:  # 문설주 옆의 날개
			_quad(faces, _skin(side, SUNK, z), _skin(side, CAP, z), _on(Vector2(side * RADIUS, CAP), z), _on(Vector2(side * RADIUS, SUNK), z), out)
		for i in range(1, ARC + 1):  # 홍예 위
			var a := rim[i]
			var b := rim[i + 1]
			_quad(faces, _on(a, z), _on(Vector2(a.x, CAP), z), _on(Vector2(b.x, CAP), z), _on(b, z), out)
	for i in rim.size() - 1:  # 홍예 안쪽은 통로를 본다
		var mid := (rim[i] + rim[i + 1]) * 0.5
		_quad(faces, _on(rim[i], 1), _on(rim[i + 1], 1), _on(rim[i + 1], -1), _on(rim[i], -1), Vector3(-mid.x, SPRING - mid.y, 0))
	for side: float in [-1.0, 1.0]:
		_quad(faces, _skin(side, SUNK, 1), _skin(side, CAP, 1), _skin(side, CAP, -1), _skin(side, SUNK, -1), Vector3(side, 0, 0))
	_quad(faces, _skin(-1, CAP, 1), _skin(1, CAP, 1), _skin(1, CAP, -1), _skin(-1, CAP, -1), Vector3.UP)
	return faces


static func _skin(side: float, y: float, z: float) -> Vector3:
	var half := FOOT.lerp(HEAD, y / CAP)
	return Vector3(side * half.x, y, z * half.y)


static func _on(p: Vector2, z: float) -> Vector3:
	return Vector3(p.x, p.y, z * lerpf(FOOT.y, HEAD.y, p.y / CAP))


# 몸이 닿는 쪽(out)을 보게 감는다.
static func _quad(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
	if Plane(a, b, c).normal.dot(out) < 0.0:
		var swap := b
		b = d
		d = swap
	faces.append_array(PackedVector3Array([a, b, c, a, c, d]))
