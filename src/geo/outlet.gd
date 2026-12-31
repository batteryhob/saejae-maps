extends Node3D
## 하류 어귀에서 물살 위로 양쪽 산자락이 좁혀지는 구간. 물 위는 덮지 않는다.
## at은 하류의 턱 위 수면, flow는 흐르는 방향. banks는 흐름을 기준으로 한 양안의 조각이다.
## 한 조각에 두 바위가 속하는 감투바위재도 같은 방식으로 빚는다.
const Solids = preload("res://src/geo/solids.gd")
const SITES := {
	"d": {"at": Vector3(96.16, 5.1, 272.62), "flow": Vector3.BACK, "banks": ["d_boulder11", "d_boulder28"],
			"toe": 0.32, "rise": 1.62},  # 깊은 여울 폭을 비우고 어깨는 높은 양쪽 벼랑에 잇는다.
	"f": {"at": Vector3(-222.2, 114.81, -337.76), "flow": Vector3.LEFT, "banks": ["f_rock8", "f_rock8"]},
	"g": {"at": Vector3(-33.04, 5.3, 292.7), "flow": Vector3.BACK, "banks": ["g_mouth", "g_mouth_e"]},
	"i": {"at": Vector3(56.8, 6.0, 236.99), "flow": Vector3.BACK, "banks": ["i_rock4", "i_rock3"],
			"sweep": 0.62, "spur": 1.32},  # 골이 휘는 곳이라 바깥 끝을 상류로 당겨 급사면에 묻는다.
	"j": {"at": Vector3(-208.2, 4.9, 299.63), "flow": Vector3.LEFT, "banks": ["j_mouth", "j_mouth_e"]},
}
# 수면 위 높이, 중심에서 안쪽 끝까지 거리, 비탈에 묻히는 거리, 흐르는 방향으로의 반폭
const LEFT := [
	Vector4(-1.85, 4.12, 6.06, 1.15), Vector4(0.12, 2.64, 6.12, 1.30),
	Vector4(0.52, 1.53, 6.6, 1.32), Vector4(0.78, 0.60, 7.3, 1.48),
	Vector4(1.09, 0.15, 7.7, 1.65), Vector4(2.40, 0.17, 7.8, 1.76),
	Vector4(3.35, 0.65, 7.5, 1.88), Vector4(4.42, 2.42, 6.7, 1.39),
	Vector4(5.33, 3.78, 5.4, 0.68),
]
const RIGHT := [
	Vector4(-1.63, 3.98, 5.37, 1.06), Vector4(0.10, 2.51, 5.55, 1.20),
	Vector4(0.47, 1.37, 5.65, 1.25), Vector4(0.67, 0.44, 6.0, 1.57),
	Vector4(1.04, 0.16, 6.52, 1.82), Vector4(2.31, 0.14, 6.7, 1.94),
	Vector4(3.22, 1.16, 6.77, 1.79), Vector4(3.87, 2.31, 6.48, 1.52),
	Vector4(4.60, 3.00, 5.67, 0.83),
]

@export var key: String:
	set(value):
		key = value
		if key.is_empty() or has_node(^"solid"):
			return
		var site: Dictionary = SITES[key.left(1)]
		assert(key in site.banks)
		var faces := PackedVector3Array()
		for bank in site.banks.size():
			if key == site.banks[bank]:
				faces.append_array(_rock(site, bank == 0))
		Solids._attach(self, "solid", 1, key, "boulder", faces)


static func _rock(site: Dictionary, left: bool) -> PackedVector3Array:
	var at: Vector3 = site.at
	var flow: Vector3 = site.flow
	var rise: float = site.get("rise", 0.0)
	var sweep: float = site.get("sweep", 0.0)
	var spur: float = 0.0 if left else site.get("spur", 0.0)
	var points := PackedVector3Array()
	var across := Vector3.UP.cross(flow)
	var side := -1.0 if left else 1.0
	var profile := LEFT if left else RIGHT
	for i in profile.size():
		var level: Vector4 = profile[i]
		var h := level.x
		var near := level.y
		var far := level.z
		var half := level.w
		var ridge := 0.15 * sin(h * 1.65)
		var drift := 0.15 * cos(h * 1.85 + side) + side * 0.16
		# 물이 닿는 발치와 어깨 윗부분만 늘린다. 몸이 닿는 높이의 틈은 유지한다.
		var lift: float = site.get("toe", 0.0) if i == 1 else clampf((h - 1.1) * 1.32, 0.0, rise)
		var ring := PackedVector3Array()
		for q: Vector3 in [
			Vector3(near, 0, -.22), Vector3(near + .28, .04, -.48),
			Vector3(lerpf(near, far, .44), .15, -.86), Vector3(far - .51, .10, -1.0),
			Vector3(far, .0, .51), Vector3(lerpf(near, far, .65), -.1, 1.16),
			Vector3(lerpf(near, far, .24), -.12, .94), Vector3(near + .27, .08, .53),
			Vector3(near, .03, .17),
		]:
			# 바깥 능선으로 넘어가는 비탈이 있으면 그쪽 끝만 지릉까지 올려 잇는다.
			var extension := maxf(q.x - 2.85, 0.0) * spur
			var x := side * (q.x + extension) + ridge
			var y := h + q.y + lift + extension * smoothstep(-1.6, 3.8, h) * 0.84
			var z := q.z * half + drift - maxf(q.x - 0.75, 0.0) * sweep
			ring.append(at + across * x + Vector3.UP * y + flow * z)
		if left:
			ring.reverse()
		# 밑면과 윗면을 부채꼴로 닫을 때 바깥 모서리를 기준으로 잡아 면이 뒤집히지 않게 한다.
		points.append_array(ring.slice(4))
		points.append_array(ring.slice(0, 4))
	return Solids._loft(points, 9)
