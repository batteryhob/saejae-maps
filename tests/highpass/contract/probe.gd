extends SceneTree
## 검사 스크립트의 공통부. 맞춰 본 것과 어긋난 것을 세고, 실제 장면을 열어 플레이어의 입력을 누른다.
## 게임의 상태는 Journey의 공개 함수와 입력으로만 바꾼다. 멀리 떨어진 자리로 갈 때만 player.place()로 옮긴다.

const DOORS := ["portal", "gate"]

var journey: Node
var world: Node3D
var notes: Array[String] = []  # 화면에 뜬 알림
var travels: Array = []  # [떠난 맵, 갈 맵, 출입구]
var arrivals: Array = []  # [맵, 도착한 곳]
var bosses := 0
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	journey = root.get_node(^"Journey")
	journey.notice.connect(func(text: String) -> void: notes.append(text))
	journey.travel_started.connect(func(from: String, to: String, id: String) -> void: travels.append([from, to, id]))
	journey.map_entered.connect(func(map: String, entry: String) -> void: arrivals.append([map, entry]))
	journey.boss_reached.connect(func() -> void: bosses += 1)
	await _test()
	print("HIGHPASS checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))


func _test() -> void:
	pass


func expect(ok: bool, what: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", what)
	return ok


## 명령줄의 --이름=값
static func option(title: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % title):
			return arg.get_slice("=", 1)
	return ""


static func data_of(map: String) -> Dictionary:
	return load("res://maps/%s_data.gd" % map).get_script_constant_map()["DATA"]


static func props_in(data: Dictionary, kind: String) -> Array:
	return data["props"].filter(func(row: Dictionary) -> bool: return row["kind"] == kind)


# 실제 장면 -------------------------------------------------------------------

func ticks(count: int) -> void:
	for _i in count:
		await physics_frame


## done이 참이 될 때까지 기다린다. 끝내 되지 않으면 false다.
func until(done: Callable, limit: int) -> bool:
	for _i in limit:
		if done.call():
			return true
		await physics_frame
	return done.call()


## 실제 입력처럼 물리 틱 사이에 누른다. physics_frame 도중에 누르면 엔진이 다음 틱에도 막 눌린 것으로 읽어 두 번이 된다.
func tap(action: String) -> void:
	await process_frame
	Input.action_press(action)
	await ticks(2)
	Input.action_release(action)
	await ticks(1)


## 제목 화면을 게임을 켤 때처럼 붙인다. 장면을 갈아 끼워 열면 엔진이 마우스 자리를 다시 묻는데,
## 헤드리스의 마우스는 (0, 0)이라 배치 전에 거기 겹쳐 있는 버튼이 골라진다. 게임에는 제목을 그렇게 여는 길이 없다.
func open_title() -> void:
	var title: Node = load("res://main.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await ticks(2)


## 맵이 열릴 때까지 기다린다. count는 지금까지 도착한 횟수다.
func arrived(count: int) -> bool:
	var ok := await until(func() -> bool: return arrivals.size() > count, 3600)
	world = current_scene as Node3D
	return ok


## 발밑이 될 자리와 바라볼 쪽. 그 자리의 바닥에 세우고 잠깐 둔다.
func stand(spot: Vector3, facing: Vector3) -> bool:
	var floor_hit: Dictionary = world._floor_near(spot, 1.5)
	if floor_hit.is_empty():
		return false
	facing.y = 0.0
	world.player.place(Transform3D(Basis.looking_at(facing), floor_hit["position"]))
	await ticks(12)
	return world.player.is_on_floor()


## 물건에서 far만큼 떨어져 물건을 보고 선다. 둘레에서 바닥이 있고 사이가 트인 쪽을 고른다.
func beside(prop: Node3D, far := 1.2) -> bool:
	var chest := Vector3.UP * 0.9
	for n in 16:
		var out := Vector3.FORWARD.rotated(Vector3.UP, n * TAU / 16.0) * far
		var spot: Dictionary = world._floor_near(prop.global_position + out, 0.6)
		if spot.is_empty() or not world._ray(spot["position"] + chest, prop.global_position + chest).is_empty():
			continue
		if await stand(spot["position"], -out):
			return true
	return false


## 물건 앞에 서서 살피기를 누른다.
func use(id: String) -> bool:
	var prop: Node3D = world.piece(id)
	if not expect(prop != null and await beside(prop), "%s 앞에 설 수 있다" % id):
		return false
	var focus: String = world.player.snapshot()["focus"]
	if not expect(focus == id, "%s에 살피기가 닿는다. 지금은 '%s'" % [id, focus]):
		return false
	await tap("interact")
	return true


## 출입구나 관문의 도착 자리에서 돌아서서 걸어 나간다. 입력은 앞으로 걷기뿐이다.
func walk_out(door: String, done: Callable) -> bool:
	var inside: Transform3D = world._arrival(door)
	if not await stand(inside.origin, inside.basis.z):
		return false
	Input.action_press("move_forward")
	var ok := await until(done, 420)
	Input.action_release("move_forward")
	return ok


## 출입구를 걸어서 지난다. 도착한 뒤 가만히 두어도 되돌아가지 않아야 한다.
func cross(door: String, to: String) -> void:
	var from: String = world.data["map"]
	var began := travels.size()
	var count := arrivals.size()
	var left := await walk_out(door, func() -> bool: return travels.size() > began)
	if not expect(left and travels.back() == [from, to, door], "%s에서 %s로 나간다" % [from, door]):
		return
	if not expect(await arrived(count) and arrivals.back() == [to, door], "%s의 %s에 도착한다" % [to, door]):
		return
	await ticks(120)
	var inward: Vector3 = Basis(Vector3.UP, world.piece(door).rotation.y) * Vector3.BACK
	expect(travels.size() == began + 1 and world.player.is_on_floor(), "%s에서 가만히 서 있으면 그대로다" % to)
	expect((-world.player.global_transform.basis.z).dot(inward) > 0.99, "%s에 들어서면 맵 안쪽을 본다" % to)


func said(part: String) -> bool:
	return notes.any(func(text: String) -> bool: return part in text)


## 화면 아래 알림에 그 글이 떠 있는가
func shown(text: String) -> bool:
	return world.get_node(^"Hud")._talk.get_children().any(
			func(box: Control) -> bool: return box.get_meta(&"said", "") == text and box.is_visible_in_tree())
