extends Node
## 제목 화면. 이어하기와 새로 시작만 고르고 나머지는 Journey에 맡긴다.
## 고르는 입력도 다른 곳처럼 Input 조회로 읽는다. 두 번 처리되지 않도록 버튼의 포커스는 끈다.

const FONT_PATH := "res://fonts/NanumGothic-Bold.ttf"
const LAYER := 1000  # Veil은 시작할 때 화면을 가린다. 제목은 그 위에 놓는다

var _buttons: Array[Button] = []
var _picked := 0
var _message: Label

@onready var _journey: Node = get_node(^"/root/Journey")


func _ready() -> void:
	var box := _build_screen()
	_add_label(box, "문경새재", 56)
	_add_label(box, "1스테이지 탐험맵", 20)
	var has_save: bool = _journey.has_save()
	_add_button(box, "이어하기", _journey.resume).disabled = not has_save
	_add_button(box, "새로 시작", _journey.start_new)
	_message = _add_label(box, "", 18)
	_journey.notice.connect(_message.set_text)
	_pick(0 if has_save else 1)


func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("ui_up") or Input.is_action_just_pressed("move_forward"):
		_pick(_picked - 1)
	elif Input.is_action_just_pressed("ui_down") or Input.is_action_just_pressed("move_back"):
		_pick(_picked + 1)
	elif Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("interact"):
		_buttons[_picked].pressed.emit()


## 범위 밖이거나 꺼진 버튼이면 지금 고른 것을 그대로 둔다.
func _pick(index: int) -> void:
	if index < 0 or index >= _buttons.size() or _buttons[index].disabled:
		return
	_picked = index
	for i in _buttons.size():
		_buttons[i].modulate.a = 1.0 if i == _picked else 0.45


func _build_screen() -> VBoxContainer:
	var font := FontFile.new()
	var error := font.load_dynamic_font(FONT_PATH)
	if error != OK:
		push_error("main: 글꼴을 열 수 없다: %s" % error_string(error))
	var layer := CanvasLayer.new()
	layer.layer = LAYER
	add_child(layer)
	var back := ColorRect.new()
	back.color = Color(0.12, 0.12, 0.12)
	back.theme = Theme.new()
	back.theme.default_font = font
	layer.add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	back.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	center.add_child(box)
	return box


func _add_label(box: VBoxContainer, text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	box.add_child(label)
	return label


func _add_button(box: VBoxContainer, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(280.0, 56.0)
	button.add_theme_font_size_override("font_size", 26)
	button.pressed.connect(action)
	button.mouse_entered.connect(_pick.bind(_buttons.size()))
	box.add_child(button)
	_buttons.append(button)
	return button
