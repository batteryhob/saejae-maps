extends CanvasLayer
## Exploration HUD: minimap, full map, prompts and lessons. Reads `state`, never writes it.

signal modal(open: bool)

const Ink := preload("res://ui/ink.gd")
const Chart := preload("res://ui/chart.gd")
const Lessons := preload("res://ui/lessons.gd")
const MapView := preload("res://ui/map_view.gd")
const MapScroll := preload("res://ui/scroll.gd")
const PausePage := preload("res://ui/pause.gd")
const Strip := preload("res://ui/strip.gd")
const WASH: Shader = preload("res://ui/wash.gdshader")

const DESIGN: Vector2 = Vector2(1280, 720)  # every size below is in these pixels
const LENS: float = 160.0
const LENS_ACROSS: float = 132.0  # metres across the minimap
const EDGE: float = 32.0
const SETTLE: float = 0.8  # seconds inside a map before its name shows
const AFTERGLOW: float = 5.0  # seconds the cairn stays up once a stone is placed

var _state: Dictionary = {}
var _font: Font
var _chart: Chart
var _lessons: Lessons
var _device: String = "keys"
var _screen: String = ""  # "", map or pause
var _seen: Vector2  # viewport size the layout was made for
var _mouse: Input.MouseMode = Input.MOUSE_MODE_VISIBLE

var _root: Control
var _play: Control  # everything that hides behind a screen
var _minimap: MapView
var _caption: Control
var _burden: Control
var _prompt: Strip
var _hint: Strip
var _banner: Strip
var _scroll: MapScroll
var _pause: PausePage

var _told: String = ""  # hint from outside; it outranks the lessons
var _queue: Array = []  # {texts, time} for the banner, one at a time
var _banner_left: float = 0.0
var _place: String = ""  # last map announced
var _settled: float = 0.0
var _height: int = 0
var _stale: float = 1.0  # seconds since the minimap was redrawn
var _load: Array = []  # [carrying, placed] as last drawn
var _burden_left: float = 0.0


func _init() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS


func setup(data: Dictionary, terrain: Node3D, state: Dictionary) -> void:
	if _root != null:
		_root.queue_free()
	_state = state
	_font = Ink.load_font()
	_chart = Chart.new(data, terrain, state)
	_lessons = Lessons.new(data, terrain, state)
	_seen = Vector2.ZERO
	_root = _layer(self)
	_play = _layer(_root)
	_minimap = MapView.new(_chart, _font, Vector2(LENS, LENS), LENS_ACROSS, true)
	_play.add_child(_minimap)
	_caption = _layer(_play)
	_caption.draw.connect(_draw_caption)
	_burden = _layer(_play)
	_burden.draw.connect(_draw_burden)
	_burden.modulate.a = 0.0
	_burden.visible = false
	_burden.add_child(_wash(Rect2(-46.0, -14.0, 330.0, 92.0)))
	_banner = _strip(620.0, 3.5)
	_prompt = _strip(560.0, 9.0)
	_hint = _strip(620.0, 6.0)
	_scroll = MapScroll.new(_chart, _font, state, DESIGN.y)
	_pause = PausePage.new(_font)
	_pause.resumed.connect(_leave_soon)
	for screen: Control in [_scroll, _pause]:
		screen.modulate.a = 0.0
		screen.visible = false
		_root.add_child(screen)
	var pads: Array = Input.get_connected_joypads()
	_use("keys" if pads.is_empty() else Ink.maker(pads[0]))


## Offers a button for what is in reach. An empty label takes it away.
func prompt(action: String, label: String) -> void:
	if action == "" or label == "":
		_prompt.dismiss()
	else:
		_prompt.present([["{%s} %s" % [action, label], 19, Ink.PAPER]])


func hint(text: String) -> void:
	_told = text
	_lessons.heard(text)


func toast(title: String, body: String) -> void:
	var texts: Array = [[title, 22, Ink.AMBER]]
	if title == _chart.place():  # an arrival, so this is the title card
		texts = [[title, 40, Ink.PAPER]]
		_place = title
		_caption.queue_redraw()
	if body != "":
		texts.append([body, 16, Ink.PAPER])
	_queue.append({"texts": texts, "time": 2.6 + body.length() * 0.05})


func _process(delta: float) -> void:
	if _chart == null:
		return
	var seen: Vector2 = get_viewport().get_visible_rect().size
	if seen != _seen:
		_fit(seen)
	if _pressed("pause"):
		_show_screen("pause" if _screen == "" else "")
	elif _pressed("map") and _screen != "pause":
		_show_screen("map" if _screen == "" else "")
	_chart.tick(delta)
	_fade(_play, _screen == "", delta)
	_fade(_scroll, _screen == "map", delta)
	_fade(_pause, _screen == "pause", delta)
	if _screen == "":
		_tick_play(delta)
	elif _screen == "map":
		_scroll.tick(delta)


func _input(event: InputEvent) -> void:
	if _chart == null:
		return
	if event is InputEventJoypadButton:
		_use(Ink.maker(event.device))
	elif event is InputEventJoypadMotion:
		if _device == "keys" and absf((event as InputEventJoypadMotion).axis_value) > 0.5:
			_use(Ink.maker(event.device))
	elif event is InputEventKey or event is InputEventMouseButton:
		_use("keys")
	elif event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).relative.length() > 12.0:
			_use("keys")
	if _screen != "" and event.is_action_pressed("ui_cancel"):
		_leave_soon()


# Screens.

func _pressed(action: String) -> bool:
	return InputMap.has_action(action) and Input.is_action_just_pressed(action)


func _show_screen(id: String) -> void:
	if id == _screen:
		return
	var opening: bool = _screen == ""
	_screen = id
	if opening:
		_mouse = Input.mouse_mode
		modal.emit(true)
	if id == "map":
		_lessons.learn("map")
		_scroll.open(_minimap.player, _minimap.facing, _minimap.gaze)
	elif id == "pause":
		_pause.visible = true
		_pause.open()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		modal.emit(false)
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:  # unless the player already took it back
			Input.mouse_mode = _mouse


# The button that closes a screen is also a move in the game, so let it come up first.
func _leave_soon() -> void:
	get_tree().create_timer(0.12).timeout.connect(_show_screen.bind(""))


func _fade(item: Control, on: bool, delta: float) -> void:
	item.modulate.a = move_toward(item.modulate.a, 1.0 if on else 0.0, delta * 7.0)
	item.visible = item.modulate.a > 0.0


func _use(device: String) -> void:
	_device = device
	for strip: Strip in [_banner, _prompt, _hint]:
		strip.device = device
	_scroll.device = device
	_pause.device = device


# Play.

func _tick_play(delta: float) -> void:
	var pos: Vector3 = _state.get("pos", Vector3.ZERO)
	var facing: Vector2 = _state.get("facing", Vector2.UP)
	var camera: Camera3D = get_viewport().get_camera_3d()
	var view: Vector3 = Vector3.FORWARD if camera == null else -camera.global_basis.z
	_track(Vector2(pos.x, pos.z), facing, Vector2(view.x, view.z).normalized(), delta)
	if roundi(pos.y) != _height:
		_height = roundi(pos.y)
		_caption.queue_redraw()

	var lesson: String = _lessons.tick(delta, view, _told != "")
	var line: String = _told if _told != "" else lesson
	if line == "":
		_hint.dismiss()
	else:
		_hint.present([[line, 17, Ink.PAPER]])
	_announce(delta)
	_tick_banner(delta)
	_tick_burden(delta)

	var middle: float = _root.size.x * 0.5
	_banner.home = Vector2(middle, 56.0 + _banner.tall() * 0.5)
	_hint.home = Vector2(middle, _root.size.y - 30.0 - _hint.tall() * 0.5)
	_prompt.home = Vector2(middle, _root.size.y - 42.0 - maxf(_hint.tall(), 46.0) - _prompt.tall() * 0.5)
	for strip: Strip in [_banner, _prompt, _hint]:
		strip.tick(delta)


func _track(at: Vector2, facing: Vector2, gaze: Vector2, delta: float) -> void:
	_stale += delta
	var still: bool = at.is_equal_approx(_minimap.player) and facing.is_equal_approx(_minimap.facing)
	if still and gaze.is_equal_approx(_minimap.gaze) and _stale < 0.25:
		return
	_stale = 0.0
	_minimap.player = at
	_minimap.facing = facing
	_minimap.gaze = gaze
	_minimap.aim(at)
	_minimap.refresh()


func _announce(delta: float) -> void:
	var here: String = _chart.place()
	if here == _place or here == "":
		_settled = 0.0
		return
	_settled += delta
	if _settled >= SETTLE:
		_place = here
		_caption.queue_redraw()
		_queue.push_front({"texts": [[here, 40, Ink.PAPER]], "time": 2.4})


func _tick_banner(delta: float) -> void:
	_banner_left -= delta
	if _banner_left <= 0.0:
		_banner.dismiss()
	if not _queue.is_empty() and _banner.is_idle():
		var next: Dictionary = _queue.pop_front()
		_banner_left = next["time"]
		_banner.present(next["texts"])


func _tick_burden(delta: float) -> void:
	var placed: Array = _state.get("placed", [])
	var carrying: bool = str(_state.get("carried", "")) != ""
	if _load != [carrying, placed.size()]:
		if not _load.is_empty() and _load[1] != placed.size():
			_burden_left = AFTERGLOW
		_load = [carrying, placed.size()]
		_burden.queue_redraw()
	_burden_left -= delta
	_fade(_burden, carrying or _burden_left > 0.0, delta)


func _draw_caption() -> void:
	if _place == "":
		return
	Ink.write(_caption, _font, Vector2(0.0, 0.0), _place, 16, Ink.PAPER, 0.5)
	Ink.write(_caption, _font, Vector2(0.0, 21.0), "%d m" % _height, 14, Ink.AMBER, 0.5)


func _draw_burden() -> void:
	var placed: int = _load[1]
	Ink.cairn(_burden, Vector2(26.0, 64.0), 50.0, placed, Color("8d8371"), Ink.AMBER, Color(Ink.PAPER, 0.6))
	Ink.write(_burden, _font, Vector2(66.0, 22.0), "소원돌", 18, Ink.PAPER)
	Ink.write(_burden, _font, Vector2(66.0, 46.0), "기도굴 기단에 쌓기" if _load[0] else "%d개 쌓음" % placed, 14, Ink.AMBER)


# Layout.

func _fit(seen: Vector2) -> void:
	_seen = seen
	var zoom: float = minf(seen.x / DESIGN.x, seen.y / DESIGN.y)
	var area: Vector2 = seen / zoom
	_root.scale = Vector2(zoom, zoom)
	_root.size = area
	if _font is FontFile:
		(_font as FontFile).oversampling = 0.0 if is_equal_approx(zoom, 1.0) else zoom
	_minimap.position = Vector2(area.x - LENS - EDGE, EDGE + 6.0)
	_caption.position = Vector2(area.x - LENS * 0.5 - EDGE, EDGE + LENS + 28.0)
	_burden.position = Vector2(EDGE, area.y - 104.0)
	_scroll.arrange(area)
	_pause.arrange(area)


func _layer(parent: Node) -> Control:
	var out: Control = Control.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(out)
	return out


func _strip(wide: float, speed: float) -> Strip:
	var out: Strip = Strip.new(_font, wide, speed)
	_play.add_child(out)
	return out


func _wash(rect: Rect2) -> ColorRect:
	var out: ColorRect = ColorRect.new()
	var ink: ShaderMaterial = ShaderMaterial.new()
	ink.shader = WASH
	ink.set_shader_parameter("extent", rect.size)
	out.material = ink
	out.show_behind_parent = true
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.position = rect.position
	out.size = rect.size
	return out
