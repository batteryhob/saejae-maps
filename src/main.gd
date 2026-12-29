extends Node
## 제목 화면. 스테이지를 정하고 이어하기나 새로 시작을 고르면 나머지는 Journey에 맡긴다.
## 위아래는 할 일, 좌우는 스테이지다. 고른 스테이지는 Journey.stage에만 있고 여기서는 읽어서 보여 준다.
## 고르는 입력도 다른 곳처럼 Input 조회로 읽는다. 두 번 처리되지 않도록 버튼의 포커스는 끈다.

const UIFont := preload("res://src/ui_font.gd")
const LAYER := 1000  # Veil은 시작할 때 화면을 가린다. 제목은 그 위에 놓는다
const PLACES := {1: "감돌벼루 · 도래골 · 송곳니재", 2: "1관 · 성황신전 · 꽃밭서덜", 3: "2관 · 왕꾸구리전 · 급류",
	4: "3관 · 강철이전 · 강철이등", 5: "산신들의 놀이터 · 학주전 · 새들도 못 넘는 하늘"}  # 스테이지마다 지나는 곳

var _buttons: Array[Button] = []
var _picked := 0
var _last_turn := -100
var _arrows: Array[Button] = []  # 이전 스테이지, 다음 스테이지
var _stage_name: Label
var _places: Label
var _message: Label

@onready var _journey: Node = get_node(^"/root/Journey")


func _ready() -> void:
	var box := _build_screen()
	_add_label(box, "문경새재", 56)
	var row := HBoxContainer.new()
	box.add_child(row)
	_arrows.append(_add_button(row, "<", 56.0, _turn.bind(-1)))
	_stage_name = _add_label(row, "", 22)
	_stage_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_arrows.append(_add_button(row, ">", 56.0, _turn.bind(1)))
	_places = _add_label(box, "", 18)
	_add_choice(box, "이어하기", _journey.resume)
	_add_choice(box, "새로 시작", _journey.start_new)
	_message = _add_label(box, "", 18)
	var guide := _add_label(box, "왼쪽과 오른쪽으로 스테이지를 고른다.", 16)
	guide.modulate.a = 0.6
	_journey.notice.connect(_message.set_text)
	_show_stage()


func _physics_process(_delta: float) -> void:
	# 위아래로 기울인 스틱에는 좌우가 조금 섞인다. 그때는 스테이지를 바꾸지 않는다
	var tilt := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var sideways := absf(tilt.x) >= absf(tilt.y)
	if Input.is_action_just_pressed("ui_up") or Input.is_action_just_pressed("move_forward"):
		_pick(_picked - 1)
	elif Input.is_action_just_pressed("ui_down") or Input.is_action_just_pressed("move_back"):
		_pick(_picked + 1)
	elif Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("interact"):
		_buttons[_picked].pressed.emit()
	elif sideways and (Input.is_action_just_pressed("ui_left") or Input.is_action_just_pressed("move_left")):
		_turn(-1)
	elif sideways and (Input.is_action_just_pressed("ui_right") or Input.is_action_just_pressed("move_right")):
		_turn(1)


## 범위 밖이거나 꺼진 버튼이면 지금 고른 것을 그대로 둔다.
func _pick(index: int) -> void:
	if index < 0 or index >= _buttons.size() or _buttons[index].disabled:
		return
	_picked = index
	for i in _buttons.size():
		_buttons[i].modulate.a = 1.0 if i == _picked else 0.45


## 옆 스테이지로 넘긴다. 없는 번호는 Journey가 받지 않으므로 양 끝에서 멈춘다.
## 스틱 한 번에 move와 ui가 이웃한 틱에 들어오는 경우를 합친다.
func _turn(step: int) -> void:
	var tick := Engine.get_physics_frames()
	if tick - _last_turn < 3:
		return
	if _journey.choose_stage(_journey.stage + step):
		_last_turn = tick
		_show_stage()


## 고른 스테이지와, 그 스테이지의 저장으로 할 수 있는 일을 보여 준다.
func _show_stage() -> void:
	var stage: int = _journey.stage
	var has_save: bool = _journey.has_save()
	_stage_name.text = "%d스테이지 탐험맵" % stage
	_places.text = PLACES.get(stage, "")
	_arrows[0].disabled = not _journey.STAGES.has(stage - 1)
	_arrows[1].disabled = not _journey.STAGES.has(stage + 1)
	_message.text = ""
	_buttons[0].disabled = not has_save
	_pick(0 if has_save else 1)


func _build_screen() -> VBoxContainer:
	var font := UIFont.get_font()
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


func _add_label(box: BoxContainer, text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	box.add_child(label)
	return label


func _add_button(box: BoxContainer, text: String, width: float, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(width, 56.0)
	button.add_theme_font_size_override("font_size", 26)
	button.pressed.connect(action)
	box.add_child(button)
	return button


## 위아래로 고르는 할 일. 마우스를 올려도 골라진다.
func _add_choice(box: BoxContainer, text: String, action: Callable) -> void:
	var button := _add_button(box, text, 280.0, action)
	button.mouse_entered.connect(_pick.bind(_buttons.size()))
	_buttons.append(button)
