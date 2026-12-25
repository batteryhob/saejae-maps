extends CanvasLayer
## 맵을 세우고 바꾸는 동안 화면을 가리는 막. 오토로드 /root/Veil.
## 언제 가리고 열지는 Journey의 신호만 정한다. 이 막이 없어도 전환은 똑같이 끝난다.

const FONT_PATH := "res://fonts/NanumGothic-Bold.ttf"
const LAYER := 900  # HUD 위, 제목 화면(1000) 아래
const OPEN_SECONDS := 0.6

var _shade := ColorRect.new()
var _fade: Tween
var _turn := 0  # 가리거나 열 때마다 는다. 늦게 깨어난 열기가 새로 가린 막을 걷지 않게 한다


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_shade.color = Color(0.1, 0.1, 0.1)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.add_child(_message("산길로 들어서는 중"))

	var journey: Node = get_node(^"/root/Journey")
	var seconds: float = journey.VEIL_SECONDS
	journey.travel_started.connect(func(_from: String, _to: String, _portal: String) -> void: _cover(seconds))
	journey.map_entered.connect(func(_map: String, _entry: String) -> void: _open())


## Journey가 장면을 바꾸기 전에 다 가려야 한다. 마지막 몇 프레임은 다 가린 채로 남긴다.
func _cover(seconds: float) -> void:
	_turn += 1
	_shade.show()
	_fade_to(1.0, seconds * 0.75)


## 맵을 세운 직후의 한 프레임은 몇 초로 재어진다. 그 프레임을 흘려보낸 뒤에 걷어야 툭 끊기지 않는다.
func _open() -> void:
	_turn += 1
	var turn := _turn
	await get_tree().process_frame
	await get_tree().process_frame
	if turn == _turn:
		_fade_to(0.0, OPEN_SECONDS)
		_fade.tween_callback(_shade.hide)


func _fade_to(alpha: float, seconds: float) -> void:
	if _fade != null:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(_shade, ^"modulate:a", alpha, seconds)


func _message(text: String) -> Label:
	var font := FontFile.new()
	var error := font.load_dynamic_font(FONT_PATH)
	if error != OK:
		push_error("veil: 글꼴을 열 수 없다: %s" % error_string(error))
	var label := Label.new()
	label.text = text
	label.add_theme_font_override(&"font", font)
	label.add_theme_font_size_override(&"font_size", 22)
	label.add_theme_color_override(&"font_color", Color(0.62, 0.62, 0.62))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return label
