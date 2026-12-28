extends Control
## 지도 한 장. 작은 지도와 펼친 지도가 같은 그림, 안개, 표시를 쓰고 틀의 크기와 배율만 다르다.
##
## 그림은 ground의 높이에서 뽑는다. 밝은 띠는 걸을 수 있는 땅, 어두운 띠는 비탈과 벼랑이고 20 m마다 등고선이 지난다.
## 무엇이 밝혀졌고 무엇을 찍을지는 Journey.revealed()와 map_root.pins()가 정한다. 여기서는 그리기만 한다.
## 안개를 땅에 덮은 뒤 그 위에 표시를 그린다. 여우가 알려 준 자리는 안개 속에 떠 있고 둘레의 땅은 드러나지 않는다.
## 솟은 바위는 찍지 않는다. 오를 길은 벽 앞에서 올려다보고 고른다.

const MINI := 188.0  # 작은 지도의 한 변
const MARGIN := 24.0
const MINI_SPAN := 130.0  # 작은 지도에 담는 거리, m [가설]
const LEGEND := 260.0  # 펼친 지도 오른쪽의 범례 폭
const CONTOUR := 20.0
const FOG_CELL := 10.0  # 안개 한 칸. 번호는 ix + iz * Journey.FOG_STRIDE다
const MARK := 10.5  # 표시 원판의 반지름
const SELF_MARK := 9.0  # 플레이어 원판의 반지름

const INK := Color(0.08, 0.08, 0.08)
const FOG := Color(0.16, 0.16, 0.16)
const RIM := Color(0.46, 0.46, 0.46)  # 표시 원판의 테. 안개에 원판이 묻히지 않을 만큼만 밝고 그 안의 그림보다 어둡다
const GREY := Color(0.62, 0.62, 0.62)
const CHALK := Color(0.96, 0.96, 0.96)
const NAMES := {"portal": "이웃 맵으로 가는 길", "gate": "보스전 입구", "prayer": "기도굴", "plinth": "돌을 쌓는 기단",
	"wall": "등반벽", "lever": "레버", "npc": "장인", "midboss": "필드 중간보스 자리", "stone": "소원성취돌",
	"loot": "숨은 물건"}
const GATES := {"c": "산군전 입구", "f": "성황신전 입구", "i": "2관 · 왕꾸구리전 입구"}  # 관문이 있는 맵 → NAMES의 gate 대신 부르는 이름

var full := false

var _map: Node3D
var _journey: Node
var _bounds: Rect2
var _sheet: ImageTexture
var _sheet_part: Rect2  # 그림에서 bounds가 차지하는 화소
var _fog := ImageTexture.new()
var _fog_box: Rect2
var _streams: Array[PackedVector2Array] = []
var _walls: Array[PackedVector2Array] = []
var _teeth := PackedVector2Array()  # 벼랑 아래쪽을 가리키는 짧은 금. 두 점씩 하나다
var _pins: Array = []
var _stale := true  # _pins가 바뀌어 표시의 자리를 다시 잡아야 한다
var _zoom := 0.0  # 자리를 잡은 배율. 0이면 처음부터 잡는다
var _goal: Dictionary = {}  # 표시 id → 겹치지 않으려고 제자리에서 비켜설 화소
var _aside: Dictionary = {}  # 표시 id → 지금 비켜선 화소. _goal까지 미끄러진다
var _beyond: Dictionary = {}  # 출입구 id → 건너편 맵의 이름


## 트리에 붙은 뒤 한 번 부른다.
func setup(map: Node3D) -> void:
	_map = map
	_journey = get_node(^"/root/Journey")
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var data: Dictionary = map.data
	_bounds = data["bounds"]
	_survey(map.ground)
	for row: Dictionary in data["floors"]:
		if row["kind"] == "stream":
			_streams.append(_curve(row["pts"]))
	for row: Dictionary in data["walls"]:
		_add_wall(row["line"])
	for row: Dictionary in data["props"]:
		if row["kind"] == "portal":
			_beyond[row["id"]] = _title_of(row["to"])
	spread(false)
	_clear_fog()
	_journey.changed.connect(_on_changed, CONNECT_DEFERRED)  # 물건들이 제 상태를 먼저 맞춘 뒤에 읽는다


func spread(open: bool) -> void:
	full = open
	set_anchors_preset(Control.PRESET_FULL_RECT if open else Control.PRESET_TOP_RIGHT)
	offset_left = 36.0 if open else -MARGIN - MINI
	offset_top = 36.0 if open else MARGIN
	offset_right = -36.0 if open else -MARGIN
	offset_bottom = -36.0 if open else MARGIN + MINI
	_zoom = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	for id: String in _goal:  # 곁에 새 표시가 떠도 튀지 않는다
		var now: Vector2 = _aside[id]
		_aside[id] = now.lerp(_goal[id], 1.0 - exp(-12.0 * delta))
	queue_redraw()


# 그림 ---------------------------------------------------------------------

## 격자점 하나를 화소 하나로 옮긴다. 왼쪽 위에서 비춘 음영이라 솟은 곳이 솟아 보인다.
func _survey(ground: RefCounted) -> void:
	var heights: PackedFloat32Array = ground.heights
	var cells: Vector2i = ground.size
	var cell: float = ground.cell
	var origin: Vector2 = ground.origin
	var bytes := PackedByteArray()
	bytes.resize(cells.x * cells.y)
	for iz: int in cells.y:
		for ix: int in cells.x:
			var at := iz * cells.x + ix
			var here := heights[at]
			var east := heights[at + 1] if ix + 1 < cells.x else here
			var south := heights[at + cells.x] if iz + 1 < cells.y else here
			var dx := (east - here) / cell
			var dz := (south - here) / cell
			var steep := sqrt(dx * dx + dz * dz)
			var shade := clampf((dx + dz + 1.2) / (1.855 * sqrt(1.0 + steep * steep)), 0.0, 1.0)
			var value := lerpf(0.85, 0.4, smoothstep(0.7, 1.0, steep)) * lerpf(0.68, 1.14, shade)
			var level := floori(here / CONTOUR)
			if level != floori(east / CONTOUR) or level != floori(south / CONTOUR):
				value *= 0.74
			bytes[at] = clampi(roundi(value * 255.0), 0, 255)
	_sheet = ImageTexture.create_from_image(
			Image.create_from_data(cells.x, cells.y, false, Image.FORMAT_L8, bytes))
	# 격자점은 화소의 가운데라 반 칸을 더한다. bounds 안쪽만 그려야 안개 밖으로 땅이 새어 보이지 않는다
	_sheet_part = Rect2((_bounds.position - origin) / cell + Vector2(0.5, 0.5), _bounds.size / cell)


## 점을 지나는 곡선. 지도에서 물길의 자리를 알아볼 만큼만 맞춘다.
static func _curve(pts: Array) -> PackedVector2Array:
	var knots := PackedVector2Array()
	for point: Array in pts:
		knots.append(Vector2(point[0], point[2]))
	var out := PackedVector2Array()
	for i: int in knots.size() - 1:
		var pre := knots[maxi(i - 1, 0)]
		var post := knots[mini(i + 2, knots.size() - 1)]
		for k: int in 6:
			out.append(knots[i].cubic_interpolate(knots[i + 1], pre, post, k / 6.0))
	out.append(knots[-1])
	return out


## line은 벽을 마주 보고 왼쪽에서 오른쪽이므로 벼랑 아래는 진행 방향의 오른쪽이다.
func _add_wall(line: Array) -> void:
	var edge := PackedVector2Array()
	for point: Array in line:
		edge.append(Vector2(point[0], point[1]))
	_walls.append(edge)
	for i: int in edge.size() - 1:
		var along := edge[i].direction_to(edge[i + 1])
		var down := Vector2(-along.y, along.x) * 3.5
		var length := edge[i].distance_to(edge[i + 1])
		var count := maxi(roundi(length / 5.0), 1)
		for n: int in count:
			var root := edge[i] + along * length * (n + 0.5) / count
			_teeth.append(root)
			_teeth.append(root + down)


## 이웃 맵의 이름. 장면은 열지 않고 데이터만 읽는다.
static func _title_of(map_id: String) -> String:
	var path := "res://maps/%s_data.gd" % map_id
	var script: GDScript = null
	if ResourceLoader.exists(path):
		script = load(path) as GDScript
	if script == null:
		return ""
	var data: Dictionary = script.get_script_constant_map().get("DATA", {})
	return data.get("title", "")


func _on_changed(key: String, id: String) -> void:
	if key != "fog":
		_read_pins()
	elif id == _map.data["map"]:
		_clear_fog()


func _read_pins() -> void:
	_pins = _map.pins()
	_stale = true


## 안개 한 칸이 화소 하나다. 늘려 그리면 칸의 경계가 부드럽게 번진다.
func _clear_fog() -> void:
	var cells := Vector2i((_bounds.size / FOG_CELL).ceil())
	var stride: int = _journey.FOG_STRIDE
	var bytes := PackedByteArray()
	bytes.resize(cells.x * cells.y * 4)
	bytes.fill(FOG.r8)
	for n: int in cells.x * cells.y:
		bytes[n * 4 + 3] = 255
	for cell: int in _journey.revealed(_map.data["map"]):
		var ix := cell % stride
		var iz := floori(float(cell) / stride)
		if ix < cells.x and iz < cells.y:
			bytes[(iz * cells.x + ix) * 4 + 3] = 0
	_fog.set_image(Image.create_from_data(cells.x, cells.y, false, Image.FORMAT_RGBA8, bytes))
	_fog_box = Rect2(_bounds.position, Vector2(cells) * FOG_CELL)
	_read_pins()


## 겹치는 표시를 서로 반씩 밀어 나란히 세운다. 한 쌍이면 반지름보다 멀리 비켜서지 않아 제자리가 제 원판 밑에 남는다.
## 지도에 뜬 표시끼리만 셈한다. 못 찾은 물건까지 피하면 벌어진 틈이 그 자리를 알려 준다.
## 펼친 지도는 놀이가 멈춘 그림이라 플레이어도 피한다. 작은 지도에서 피하면 걸을 때마다 표시가 밀려다닌다.
func _make_room(zoom: float, here: Vector2) -> void:
	var homes := PackedVector2Array()
	for pin: Dictionary in _pins:
		homes.append(_flat(pin["pos"]) * zoom)
	var spots := homes.duplicate()
	for _pass: int in 40:
		var apart := true
		for a: int in spots.size():
			if full:
				var clear := _shove(here * zoom, spots[a], SELF_MARK + MARK, a)
				spots[a] += clear
				apart = apart and clear == Vector2.ZERO
			for b: int in range(a + 1, spots.size()):
				var half := _shove(spots[a], spots[b], MARK * 2.0, b) * 0.5
				spots[a] -= half
				spots[b] += half
				apart = apart and half == Vector2.ZERO
		if apart:
			break
	var was: Dictionary = _aside if zoom == _zoom else {}  # 펼치거나 접은 순간에는 미끄러지지 않고 바로 선다
	_goal = {}
	_aside = {}
	for n: int in _pins.size():
		var id: String = _pins[n]["id"]
		_goal[id] = spots[n] - homes[n]
		_aside[id] = was.get(id, _goal[id])
	_zoom = zoom
	_stale = false


## to가 from에서 far만큼 떨어지도록 더할 걸음. 이미 떨어졌으면 0이다.
static func _shove(from: Vector2, to: Vector2, far: float, n: int) -> Vector2:
	var gap := to - from
	var near := gap.length()
	if near > far - 0.05:
		return Vector2.ZERO
	var way := gap / near if near > 0.01 else Vector2.from_angle(n * 2.4)  # 한 점에 겹쳤으면 차례마다 다른 쪽으로 보낸다
	return way * (far - near)


# 그리기 -------------------------------------------------------------------

func _draw() -> void:
	if _map == null or _map.player == null:
		return
	var player: Node3D = _map.player
	var here := _flat(player.global_position)
	var frame := Rect2(Vector2.ZERO, size)
	var zoom := frame.size.x / MINI_SPAN
	var center := here
	if full:
		frame.size.x -= LEGEND
		zoom = minf(frame.size.x / _bounds.size.x, frame.size.y / _bounds.size.y)
		center = _bounds.get_center()
	else:
		draw_rect(frame, FOG)
	var shift := frame.get_center() - center * zoom
	if _stale or zoom != _zoom:
		_make_room(zoom, here)

	draw_set_transform(shift, 0.0, Vector2(zoom, zoom))
	draw_texture_rect_region(_sheet, _bounds, _sheet_part)
	for stream: PackedVector2Array in _streams:
		draw_polyline(stream, Color(INK, 0.55), 2.0 / zoom, true)
	for edge: PackedVector2Array in _walls:
		draw_polyline(edge, INK, 2.5 / zoom, true)
	if not _teeth.is_empty():
		draw_multiline(_teeth, INK, 1.5 / zoom, true)
	for link: Dictionary in _map.data["links"]:
		if _map.piece(link["id"]).visible:
			draw_line(_flat(link["from"]), _flat(link["to"]), CHALK, 3.0 / zoom, true)
	draw_texture_rect(_fog, _fog_box, false)
	draw_set_transform(Vector2.ZERO)

	var at := shift + here * zoom
	_draw_sight(at)
	for pin: Dictionary in _pins:
		var spot: Vector2 = shift + _flat(pin["pos"]) * zoom + _aside[pin["id"]]
		var node: Node3D = _map.piece(pin["id"])
		if node == null or not frame.grow(12.0).has_point(spot):
			continue
		_draw_mark(pin["kind"], spot, node.global_rotation.y)
		if full and _beyond.has(pin["id"]):
			_name_exit(_beyond[pin["id"]], spot, at)
	_draw_player(at, player)
	if full:
		_draw_legend(frame, zoom)
	else:
		draw_rect(frame.grow(-1.0), Color(CHALK, 0.7), false, 2.0)
	_write("북", Vector2(frame.get_center().x - 7.0, frame.position.y + 18.0), 14, CHALK)


## 부채는 카메라가 보는 쪽이다. 원판과 함께 표시 밑에 깔아 곁의 표시를 덮지 않는다.
func _draw_sight(at: Vector2) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var sight := _flat(-camera.global_basis.z).angle()
		var fan := PackedVector2Array([at])
		for step: int in range(-3, 4):
			fan.append(at + Vector2.from_angle(sight + step * 0.18) * 34.0)
		draw_colored_polygon(fan, Color(CHALK, 0.3))
	draw_circle(at, SELF_MARK, INK)


## 삼각형은 몸이 향한 쪽이다. 벽에서 뒤를 돌아보면 부채와 갈린다. 표시 위에 겹쳐도 읽히도록 어두운 테를 두른다.
func _draw_player(at: Vector2, player: Node3D) -> void:
	var body: Transform3D = player.carry_point()
	var ahead := _flat(-body.basis.z).normalized()
	var beside := ahead.orthogonal()
	var arrow := PackedVector2Array([
			at + ahead * 8.0, at - ahead * 5.0 + beside * 5.5, at - ahead * 2.0, at - ahead * 5.0 - beside * 5.5])
	for n: int in arrow.size():
		draw_line(arrow[n], arrow[(n + 1) % arrow.size()], INK, 4.0, true)
	draw_colored_polygon(arrow, CHALK)


## turn은 물건의 yaw다. 북쪽이 위인 지도에서 양수는 왼쪽으로 돈다. 방향이 뜻을 갖는 것은 출입구뿐이다.
func _draw_mark(kind: String, at: Vector2, turn: float) -> void:
	draw_circle(at, MARK, INK)
	draw_arc(at, MARK - 0.5, 0.0, TAU, 32, RIM, 1.2, true)
	match kind:
		"wall":
			for y: float in [-3.0, 2.5]:
				draw_polyline(PackedVector2Array([at + Vector2(-5.5, y + 3.0), at + Vector2(0.0, y - 2.5),
						at + Vector2(5.5, y + 3.0)]), CHALK, 2.0, true)
		"portal":
			var arrow := PackedVector2Array()
			for corner: Vector2 in [Vector2(0.0, -8.0), Vector2(6.0, 5.0), Vector2(0.0, 2.0), Vector2(-6.0, 5.0)]:
				arrow.append(at + corner.rotated(-turn))
			draw_colored_polygon(arrow, CHALK)
		"gate":
			draw_line(at + Vector2(-8.0, -4.5), at + Vector2(8.0, -4.5), CHALK, 2.5, true)
			for x: float in [-5.0, 5.0]:
				draw_line(at + Vector2(x, -4.5), at + Vector2(x, 6.5), CHALK, 2.5, true)
		"prayer":
			draw_circle(at, 3.0, CHALK)
			draw_arc(at, 6.5, 0.0, TAU, 24, CHALK, 1.8, true)
		"plinth":
			for n: int in 3:
				draw_rect(Rect2(at + Vector2(-3.0 - n * 1.6, -5.5 + n * 4.0), Vector2(6.0 + n * 3.2, 3.0)), CHALK)
		"npc":
			draw_circle(at + Vector2(0.0, -4.0), 3.0, CHALK)
			draw_colored_polygon(PackedVector2Array([at + Vector2(-5.0, 6.5), at + Vector2(0.0, -2.0),
					at + Vector2(5.0, 6.5)]), CHALK)
		"midboss":  # 설 자리만 짚는 X. 상대가 정해지기 전이라 생김새를 암시하지 않는다
			for side: float in [-5.2, 5.2]:
				draw_line(at + Vector2(-side, -5.2), at + Vector2(side, 5.2), CHALK, 3.0, true)
		"lever":
			draw_line(at + Vector2(-5.0, 5.5), at + Vector2(5.0, 5.5), CHALK, 2.5, true)
			draw_line(at + Vector2(0.0, 5.5), at + Vector2(3.5, -4.0), CHALK, 2.0, true)
			draw_circle(at + Vector2(3.5, -4.5), 2.4, CHALK)
		"stone":
			draw_circle(at, 5.5, CHALK)
		_:
			draw_colored_polygon(PackedVector2Array([at + Vector2(0.0, -6.5), at + Vector2(6.5, 0.0),
					at + Vector2(0.0, 6.5), at + Vector2(-6.5, 0.0)]), CHALK)


## 건너편 맵의 이름은 출입구의 오른쪽에 적는다. 플레이어(at)가 그 자리에 있으면 왼쪽에 적는다.
func _name_exit(title: String, spot: Vector2, at: Vector2) -> void:
	var wide := get_theme_default_font().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16).x
	var right := Rect2(spot + Vector2(16.0, -8.0), Vector2(wide, 16.0))
	var start := -16.0 - wide if right.grow(SELF_MARK).has_point(at) else 16.0
	_write(title, spot + Vector2(start, 6.0), 16, CHALK)


## 지금 지도에 찍힌 종류만 풀어 적는다. 아직 못 본 것이 있다는 사실은 알리지 않는다.
func _draw_legend(frame: Rect2, zoom: float) -> void:
	var left := frame.end.x + 28.0
	_write(_map.data["title"], Vector2(left, 34.0), 26, CHALK)
	_write("소원성취돌 %d / 4" % _journey.stacked(), Vector2(left, 66.0), 18, GREY)
	var y := 112.0
	for kind: String in NAMES:
		if _pins.any(func(pin: Dictionary) -> bool: return pin["kind"] == kind):
			var title: String = NAMES[kind]
			if kind == "gate":
				title = GATES.get(_map.data["map"], title)
			_draw_mark(kind, Vector2(left + 10.0, y), 0.0)
			_write(title, Vector2(left + 32.0, y + 6.0), 18, CHALK)
			y += 34.0
	var end := Vector2(left + 100.0 * zoom, size.y - 12.0)
	draw_line(Vector2(left, end.y), end, GREY, 2.0)
	_write("100 m", Vector2(left, end.y - 8.0), 16, GREY)


## 밝은 띠와 어두운 띠 어느 쪽 위에서도 읽히도록 어두운 테를 두른다.
func _write(text: String, at: Vector2, font_size: int, color: Color) -> void:
	var font := get_theme_default_font()
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, 5, INK)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)


static func _flat(spot: Vector3) -> Vector2:
	return Vector2(spot.x, spot.z)
