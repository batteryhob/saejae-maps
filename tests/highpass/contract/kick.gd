extends "probe.gd"
## 낙엽더미와 눈더미. 맞는 모양을 따로 적어 셈한 것과 대조하고, 실제 장면에서 플레이어의 발차기 입력으로 찬다.
## 앞 스테이지의 차는 돌과 물웅덩이도 모양이 그대로인지 함께 본다.

const REACH := 7.0
const STUN := 180  # 3 s
const RESET := 480  # 8 s
# 종류 → [더미 자리의 반폭, 1 m 나갈 때마다 느는 반폭, 끝을 높이까지 넣은 곧은 거리로 재는가]
const SHAPES := {"kickrock": [1.2, 0.0, false], "splash": [0.55, 0.4, true], "leaf": [0.9, 0.55, true], "snow": [1.2, 0.3, false]}
const STAGES := {4: ["leaf", "jkl"], 5: ["snow", "mno"]}

var kind := ""
var changes: Array = []  # [틱, id, 상태]


func _test() -> void:
	for title: String in SHAPES:
		_shape(title)
	var stage := option("stage").to_int()
	kind = STAGES[stage][0]
	for map in STAGES[stage][1]:
		var count := arrivals.size()
		change_scene_to_file("res://maps/%s.tscn" % map)
		if not expect(await arrived(count), map + "가 열린다"):
			return
		await _field(map)


## 찬 자리에서 표적까지. x는 옆, y는 위, z는 앞이다.
static func _inside(title: String, spot: Vector3, run: float) -> bool:
	var shape: Array = SHAPES[title]
	var far := spot.length() if shape[2] else spot.z
	return spot.z >= 0.0 and far <= run and absf(spot.x) <= shape[0] + shape[1] * spot.z


## 경계 양쪽을 촘촘히 물어 셈과 같은지 본다. 막혀서 짧게 나간 때도 같다. 넓이는 앞 스테이지의 물보다 좁지 않아야 한다.
func _shape(title: String) -> void:
	var prop: Area3D = load("res://src/props/%s.gd" % title).new()
	var wrong := 0
	var missed := 0
	for run: float in [REACH, 3.0]:
		prop.run = run
		for ix in range(-60, 61):
			for iz in range(-10, 81):
				var spot := Vector3(ix * 0.1 + 0.013, 0.4, iz * 0.1 + 0.017)  # 경계와 꼭 겹치지 않게 비킨다
				var hit: bool = prop._in_lane(Vector3(spot.x, spot.y, -spot.z), Vector3.FORWARD)
				wrong += int(hit != _inside(title, spot, run))
				missed += int(not hit and _inside("splash", spot, run))
	expect(wrong == 0, "%s 맞는 모양이 어긋난 자리 %d" % [title, wrong])
	if title in ["leaf", "snow"]:
		expect(missed == 0, "%s가 물웅덩이로 맞던 자리를 놓친 곳 %d" % [title, missed])
	prop.free()


# 실제 장면 -------------------------------------------------------------------

func _field(map: String) -> void:
	var kicks: Array = world.props_of(kind)
	var arenas: Array = world.data["arenas"]
	expect(kicks.size() == arenas.size() and not kicks.is_empty(), "%s 전투터 %d곳에 %s %d개" % [map, arenas.size(), kind, kicks.size()])
	for prop: Node3D in kicks + world.props_of("dummy"):
		prop.state_changed.connect(func(state: String) -> void: changes.append([Engine.get_physics_frames(), prop.id, state]))
	for n in kicks.size():
		await _arena(kicks[n], n == 0)


func _mates(kick: Node3D) -> Array:
	var out: Array = world.props_of("dummy").filter(func(prop: Node3D) -> bool: return prop.row["arena"] == kick.row["arena"])
	out.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_to(kick.global_position) < b.global_position.distance_to(kick.global_position))
	return out


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _states(props: Array) -> Array:
	return props.map(func(prop: Node3D) -> String: return prop.state())


## 표적의 반대쪽에 서서 way를 보고 찬다. 더미는 늘 발 앞에 있다.
func _aim(kick: Node3D, way: Vector3) -> bool:
	return await stand(kick.global_position - way * 1.25, way)


## 찬 순간의 몸 방향으로 맞아야 할 표적을 셈한다.
func _hits(kick: Node3D, targets: Array) -> Array:
	var ahead: Vector3 = _flat(-world.player.global_transform.basis.z).normalized()
	return targets.filter(func(prop: Node3D) -> bool:
		var to: Vector3 = prop.global_position - kick.global_position
		return prop.row["arena"] == kick.row["arena"] and _inside(kind, Vector3(to.cross(ahead).y, to.y, to.dot(ahead)), kick.run))


func _stunned() -> Array:
	return world.props_of("dummy").filter(func(prop: Node3D) -> bool: return prop.state() == "stunned")


func _arena(kick: Node3D, whole: bool) -> void:
	var id: String = kick.id
	var mates := _mates(kick)
	var target: Node3D = mates[0]
	var way := _flat(target.global_position - kick.global_position)
	var far := way.length()
	way = way.normalized()
	expect(kick.prompt() == "", id + " 줍거나 말 거는 물건이 아니다")
	if not expect(await _aim(kick, way), "%s 뒤에 설 수 있다" % id):
		return
	var before: Dictionary = journey.snapshot()
	changes.clear()
	await tap("kick")
	await ticks(20)
	var hit := _stunned()
	expect(kick.state() == "out" and kick.run >= far, "%s를 차면 %.1f m 나간다. 표적은 %.1f m" % [id, kick.run, far])
	expect(target in hit and hit == world.props_of("dummy").filter(func(prop: Node3D) -> bool: return prop in _hits(kick, world.props_of("dummy"))),
			"%s로 맞은 표적 %s" % [id, hit.map(func(prop: Node3D) -> String: return prop.id)])
	expect((-kick.global_transform.basis.z).dot(way) > 0.95, id + " 몸이 향한 쪽으로 나간다")
	_drawn(kick, false)
	if whole:
		await _cooldown(kick, target)
	else:
		await ticks(RESET + 10)
	expect(kick.state() == "set" and _stunned().is_empty(), id + " 제자리로 돌아온다")
	_drawn(kick, true)

	# 등지고 차면 나가지 않고, 표적을 등지고 차면 나가되 맞지 않는다
	await stand(kick.global_position - way * 1.25, -way)
	await tap("kick")
	await ticks(20)
	expect(kick.state() == "set" and _stunned().is_empty(), id + " 등지고 차면 닿지 않는다")
	if await _aim(kick, -way):
		await tap("kick")
		await ticks(20)
		expect(kick.state() == "out" and not target in _stunned() and _stunned() == world.props_of("dummy").filter(
				func(prop: Node3D) -> bool: return prop in _hits(kick, world.props_of("dummy"))), id + " 표적을 등지고 차면 맞지 않는다")
		await ticks(RESET + 10)
	if whole:
		await _border(kick, target, way)
	expect(journey.snapshot()["marks"] == before["marks"] and journey.snapshot()["stones"] == before["stones"], id + " 차도 진행이 바뀌지 않는다")


## 멈춤은 3초, 재사용은 8초다. 그 사이에 다시 차도 아무 일도 없다.
func _cooldown(kick: Node3D, target: Node3D) -> void:
	var out: int = changes.filter(func(row: Array) -> bool: return row[1] == kick.id and row[2] == "out")[0][0]
	await ticks(out + STUN + 30 - Engine.get_physics_frames())
	expect(target.state() == "idle" and kick.state() == "out", kick.id + " 표적이 먼저 풀린다")
	var count := changes.size()
	await tap("kick")
	await ticks(20)
	expect(changes.size() == count and target.state() == "idle", kick.id + " 돌아오기 전에는 다시 차지지 않는다")
	await ticks(out + RESET + 10 - Engine.get_physics_frames())
	for row: Array in [[target.id, "idle", STUN], [kick.id, "set", RESET]]:
		var at: Array = changes.filter(func(change: Array) -> bool: return change[1] == row[0] and change[2] == row[1])
		expect(at.size() == 1 and absi(at[0][0] - out - row[2]) <= 1, "%s가 %d틱 뒤에 %s: %s" % [row[0], row[2], row[1], at])
	await tap("kick")
	await ticks(20)
	expect(kick.state() == "out" and target.state() == "stunned", kick.id + " 돌아온 뒤에는 다시 찬다")
	await ticks(RESET + 10)


## 줄 안에 있어도 다른 전투터의 표적은 멈추지 않는다.
func _border(kick: Node3D, target: Node3D, way: Vector3) -> void:
	var own: Dictionary = target.row
	target.row = own.merged({"arena": "elsewhere"}, true)
	if await _aim(kick, way):
		await tap("kick")
		await ticks(20)
		expect(kick.state() == "out" and target.state() == "idle", kick.id + " 다른 전투터의 표적은 멈추지 않는다")
		await ticks(RESET + 10)
	target.row = own


## 회색 대역. 더미는 찰 수 있을 때만 보이고, 튄 조각은 맞는 모양 안에만 놓인다.
func _drawn(kick: Node3D, ready: bool) -> void:
	var skin: Node3D = kick.get_node(^"Skin")
	var piles: Array = skin._when.keys().filter(func(part: Node3D) -> bool: return skin._when[part] == ["set"])
	expect(piles.size() >= 2 and piles.all(func(part: Node3D) -> bool: return part.visible == ready), "%s 더미가 %s" % [kick.id, "보인다" if ready else "사라진다"])
	expect(skin.get_children().any(func(part: Node) -> bool: return part.visible and not part in skin._when and part != skin.embers), kick.id + " 자리는 남는다")
	expect(skin.embers.visible != ready, "%s 튄 조각이 %s" % [kick.id, "없다" if ready else "보인다"])
	for chip: Node3D in skin.embers.get_children():
		var spot := Vector3(chip.position.x, 0.0, -chip.position.z)
		if chip.visible and not ready:
			expect(_inside(kind, spot * 0.99, kick.run), "%s 조각이 맞는 모양 밖에 있다: %s" % [kick.id, spot])
	if kind == "snow":
		expect(skin.rolling.visible != ready, kick.id + " 눈덩이는 구르는 동안만 보인다")
