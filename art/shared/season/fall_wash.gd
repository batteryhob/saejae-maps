extends RefCounted
## 폭포가 적신 바위의 먹. 물줄기가 지나는 자리를 지면 재질에 적어 두면 fall_wash.gdshaderinc가 그 둘레의 바위만 적신다.
## 땅과 벽은 재질 하나를 나눠 쓰므로 grove.gd가 벽 재질을 복제하기 전에 한 번 부른다. 물이 없는 맵이면 아무것도 하지 않는다.
##
## maps/<맵>_water.gd의 낙차, 물길의 끝점, 벽과 지면을 읽기만 한다. 지형, 충돌, 물의 그물은 만들거나 고치지 않는다.
## 단면까지 푸는 Water.of()는 맵을 열 때마다 몇 초가 든다. 번짐에는 물가의 센티미터가 필요 없어 같은 자료에서 줄기만 따로 잰다.

const FALLS := 4  # 한 맵의 낙차 수. 아래 둘은 fall_wash.gdshaderinc와 같다
const KNOTS := 12  # 낙차 하나를 높이로 고르게 나눈 마디

const BLEED := Vector2(1.7, 2.0)  # 물가에서 먹이 풀리는 거리 = x * sqrt(낙차) + y
const ROUND := 1.5  # 벽의 잔 요철을 고르게 하려고 마디의 위아래로 함께 읽는 거리
const BRINK := 0.12  # 벽 없는 낙차에서 머리와 발치의 평평한 물길을 빼는 몫


static func apply_to(land: ShaderMaterial, stage) -> void:
	var courses := PackedVector4Array()
	var gauges := PackedVector4Array()
	var ways := PackedVector4Array()
	var falls := read(stage)
	if falls.size() > FALLS:
		push_error("fall_wash: 낙차가 %d개라 %d개까지만 적신다" % [falls.size(), FALLS])
		falls.resize(FALLS)
	for fall: Dictionary in falls:
		courses.append_array(fall["course"])
		gauges.append(Vector4(fall["top"], fall["foot"], fall["half"], fall["salt"]))
		ways.append(Vector4(fall["side"].x, fall["side"].y, fall["out"].x, fall["out"].y))
	courses.resize(FALLS * KNOTS)
	gauges.resize(FALLS)
	ways.resize(FALLS)
	land.set_shader_parameter("fall_count", falls.size())
	land.set_shader_parameter("fall_course", courses)
	land.set_shader_parameter("fall_gauge", gauges)
	land.set_shader_parameter("fall_way", ways)


## 맵의 낙차마다 [id, top, foot(높이 m), half(물의 반폭), out(물이 나가는 쪽), side(그 왼쪽), course, salt].
## course의 마디는 (x, z, 오른쪽, 왼쪽)이고 뒤의 둘은 물줄기의 가운데에서 먹이 다 풀리는 데까지의 거리다.
static func read(stage) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var path := "res://maps/%s_water.gd" % stage.data["map"]
	if not ResourceLoader.exists(path):
		return out
	var floors := {}
	for row: Dictionary in stage.data["floors"]:
		floors[row["id"]] = row
	var walls := {}
	for row: Dictionary in stage.data["walls"]:
		walls[row["id"]] = row
	for plan: Dictionary in load(path).PLAN["falls"]:
		var from: Array = floors[plan["from"]]["pts"][-1]
		var to: Array = floors[plan["to"]]["pts"][0]
		var fall := {"id": plan["id"], "top": float(from[1]), "foot": float(to[1]), "salt": float(hash(plan["id"]) % 97) / 97.0,
			"half": (from[3] + from[4]) * 0.5}
		var way := Vector2(to[0] - from[0], to[2] - from[2]).normalized()
		if plan["wall"] == "":
			_over_ground(fall, stage.ground, from, to, way)
		else:
			_down_wall(fall, stage.walls[plan["wall"]], walls[plan["wall"]], from, to, way)
		out.append(fall)
	return out


static func _reach(fall: Dictionary) -> float:
	return BLEED.x * sqrt(maxf(fall["top"] - fall["foot"], 0.0)) + BLEED.y


## 벽을 타는 물. 벽 선과 만나는 자리에서 곧게 떨어진다. 데이터가 젖은 면으로 적은 폭만큼은 먹이 더 멀리 간다.
static func _down_wall(fall: Dictionary, wall: RefCounted, row: Dictionary, from: Array, to: Array, way: Vector2) -> void:
	var line: Array = row["line"]
	var u := 0.0
	var axis := 0.0
	var along := way.orthogonal()
	for n: int in line.size() - 1:
		var a := Vector2(line[n][0], line[n][1])
		var b := Vector2(line[n + 1][0], line[n + 1][1])
		var hit: Variant = Geometry2D.segment_intersects_segment(Vector2(from[0], from[2]), Vector2(to[0], to[2]), a, b)
		if hit != null:
			axis = u + a.distance_to(hit)
			along = a.direction_to(b)
			break
		u += a.distance_to(b)
	# 벽은 u가 느는 쪽을 along으로 적는다. 셰이더의 side는 늘 물이 나가는 쪽의 왼쪽이다.
	var face := along.orthogonal()
	if face.dot(way) < 0.0:
		face = -face
	fall["out"] = face
	fall["side"] = Vector2(face.y, -face.x)
	var left_is_up: bool = along.dot(fall["side"]) > 0.0
	var reach := _reach(fall)
	var course := PackedVector4Array()
	for k: int in KNOTS:
		var y: float = lerpf(fall["top"], fall["foot"], float(k) / (KNOTS - 1))
		var at := Vector3.ZERO
		for step: float in [-ROUND, 0.0, ROUND]:
			at += wall.point(axis, clampf(y + step, fall["foot"], fall["top"])) / 3.0
		var wet := _wet(row["slick"], y, axis)
		var low: float = maxf(axis - wet.x, fall["half"]) + reach
		var high: float = maxf(wet.y - axis, fall["half"]) + reach
		course.append(Vector4(at.x, at.z, low if left_is_up else high, high if left_is_up else low))
	fall["course"] = course


## 벽 없이 바위틈을 미끄러지는 물. 지면이 꺾이기 시작하는 데와 끝나는 데를 찾아 그 사이를 곧게 잇는다.
## 단마다 따라가면 마디 사이에서 자리가 튀어, 곁의 바위에 가로로 금이 간다.
static func _over_ground(fall: Dictionary, ground: RefCounted, from: Array, to: Array, way: Vector2) -> void:
	fall["out"] = way
	fall["side"] = Vector2(way.y, -way.x)
	var a := Vector2(from[0], from[2])
	var b := Vector2(to[0], to[2])
	var count := maxi(2, ceili(a.distance_to(b) / 0.25))
	var ends: Array[Vector2] = []
	for part: float in [BRINK, 1.0 - BRINK]:
		var y: float = lerpf(fall["top"], fall["foot"], part)
		var p := a
		for n: int in count + 1:
			p = a.lerp(b, float(n) / count)
			if ground.height(p.x, p.y) <= y:
				break
		ends.append(p)
	var reach := _reach(fall)
	var course := PackedVector4Array()
	for k: int in KNOTS:
		var t := float(k) / (KNOTS - 1)
		var p := ends[0].lerp(ends[1], t)
		var half := lerpf(fall["half"], (to[3] + to[4]) * 0.5, t) + reach
		course.append(Vector4(p.x, p.y, half, half))
	fall["course"] = course


## 높이 y에서 축이 지나는 젖은 면의 두 끝. 마른 띠면 축의 양옆이 같다.
static func _wet(slicks: Array, y: float, axis: float) -> Vector2:
	for slick: Dictionary in slicks:
		var poly: Array = slick["poly"]
		var cuts: Array[float] = []
		for n: int in poly.size():
			var a: Vector2 = poly[n - 1]
			var b: Vector2 = poly[n]
			if (a.y > y) != (b.y > y):
				cuts.append(lerpf(a.x, b.x, (y - a.y) / (b.y - a.y)))
		cuts.sort()
		for n: int in range(0, cuts.size() - 1, 2):
			if cuts[n] <= axis and axis <= cuts[n + 1]:
				return Vector2(cuts[n], cuts[n + 1])
	return Vector2(axis, axis)
