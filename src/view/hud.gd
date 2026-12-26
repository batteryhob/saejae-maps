extends CanvasLayer
## 화면 위의 안내, 지도, 쉬는 화면. 플레이어와 맵은 snapshot()과 신호로 읽기만 한다.
##
## 여기서 바꾸는 것은 표현의 몫인 일시정지와 마우스 모드뿐이다. 이어하기는 Journey에 부탁한다.
## 버튼 이름은 InputMap에서 읽는다. 글에 {kick}처럼 적으면 지금 쓰는 기기의 이름으로 바꾸고 조사도 맞춘다.
## 솟은 바위와 벽을 오를 길은 화면에 알리지 않는다.

const Atlas := preload("res://src/view/atlas.gd")
const FONT_PATH := "res://fonts/NanumGothic-Bold.ttf"
const INK := Color(0.08, 0.08, 0.08)
const CHALK := Color(0.96, 0.96, 0.96)
const TALK_WIDTH := 720.0  # 알림 한 줄의 폭
const TALK_SIZE := 22
const LOW_STAMINA := 0.25

const TOKEN := "\\{([a-z_]+)\\}(?:(으로|로|을|를|은|는|이|가|과|와)(?![가-힣]))?"
const PARTICLES := [["으로", "로"], ["을", "를"], ["은", "는"], ["이", "가"], ["과", "와"]]  # [받침 뒤, 모음 뒤]
const PADS := {  # 버튼 번호의 이름. 번호는 기기와 상관없이 자리를 가리킨다
	"xbox": {0: "A", 1: "B", 2: "X", 3: "Y", 4: "View", 6: "Menu", 7: "L3", 9: "LB", 10: "RB"},
	"sony": {0: "×", 1: "○", 2: "□", 3: "△", 4: "SHARE", 6: "OPTIONS", 7: "L3", 9: "L1", 10: "R1"},
	"nintendo": {0: "B", 1: "A", 2: "Y", 3: "X", 4: "-", 6: "+", 7: "왼쪽 스틱 누르기", 9: "L", 10: "R"},
}
const PLAY_ACTIONS: Array[StringName] = [&"attack", &"jump", &"dodge", &"kick", &"interact"]
const CHOICES := [  # [항목, 고르면 되묻는 말]
	["계속하기", ""],
	["마지막 기도 자리로", "기도한 뒤의 일은 사라진다. 한 번 더"],
	["게임 끝내기", "기도한 뒤의 일은 남지 않는다. 한 번 더"]]
const CONTROLS := [["{move_forward}", "걷기, 벽에서 옮겨 짚기"], ["{look_up}", "둘러보기"], ["{run}", "달리기"],
	["{attack}", "칼, 든 돌은 떨어진다"], ["{jump}", "뛰기"], ["{dodge}", "피하기, 벽에서 손 놓기"], ["{kick}", "발차기"],
	["{interact}", "살피기, 돌 들고 놓기"], ["{map}", "지도"], ["{menu}", "쉬기"]]
const ENDINGS := {  # 관문이 있는 맵 → 조건을 채우고 관문에 섰을 때의 말. 보스 장면은 본편 몫이다
	"c": "산군전 앞에 섰다. 1스테이지 탐험은 여기까지다.",
	"f": "성황신의 치마를 들고 성황신전 앞에 섰다. 2스테이지 탐험은 여기까지다.",
}
const MAKERS := {  # 기기 이름에 들어 있는 말. 여기에 없으면 xbox로 본다
	"sony": ["ps3", "ps4", "ps5", "playstation", "sony", "dualshock", "dualsense"],
	"nintendo": ["nintendo", "switch", "joy-con"],
}

var _map: Node3D
var _journey: Node
var _token := RegEx.new()
var _pad := "xbox"  # PADS의 이름. 키보드와 마우스를 쓰면 ""

var _root := Control.new()
var _font := FontFile.new()
var _atlas: Atlas
var _height: Label
var _height_from := "이 맵 기준"  # 높이를 재는 곳. 출발점까지 이어지면 "출발점 기준"이다
var _height_zero := 0.0  # 그곳이 이 맵의 y로 몇 m인지
var _below := VBoxContainer.new()  # 화면 아래에 쌓는 것들
var _talk := VBoxContainer.new()
var _prompt := HBoxContainer.new()
var _prompt_text: Label
var _gauge := ColorRect.new()
var _gauge_fill := ColorRect.new()
var _aside: Label
var _climbed := false  # 등반을 배웠으면 벽에서 조작 안내를 거둔다
var _full := 100.0  # 기력의 최댓값

var _page := ""  # "map", "menu". 비면 놀이 중이다
var _resting := false  # 여기서 멈춘 놀이. 다른 곳에서 멈춘 것은 풀지 않는다
var _curtain := ColorRect.new()
var _menu := HBoxContainer.new()
var _items: Array[Button] = []
var _picked := 0
var _asked := -1  # 되물어 놓고 한 번 더 누르기를 기다리는 항목
var _next_step := 0  # 이 시각까지는 위아래 입력을 다시 받지 않는다, ms


## map_root가 트리에 붙인 뒤 한 번 부른다.
func setup(map: Node3D) -> void:
	_map = map
	_journey = get_node(^"/root/Journey")
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_token.compile(TOKEN)
	_pad = _known_pad()
	var player: CharacterBody3D = map.player
	_full = (player.get_script() as GDScript).get_script_constant_map().get("STAMINA", 100.0)
	var progress: Dictionary = _journey.snapshot()
	_climbed = "climb" in progress["marks"]["lesson"]
	var start_y: Variant = _start_y(map.data)
	if start_y != null:
		_height_from = "출발점 기준"
		_height_zero = start_y
	_build()
	_turn_to("")

	_journey.notice.connect(_say)
	_journey.saved.connect(_say.bind("기도를 마쳤다. 여기까지 저장했다.").unbind(1))
	_journey.boss_reached.connect(_say.bind(ENDINGS.get(map.data["map"], ENDINGS["c"])))
	_journey.map_entered.connect(_announce.unbind(2))
	_journey.travel_started.connect(_turn_to.bind("").unbind(3))
	_journey.changed.connect(_on_changed)
	player.topped.connect(_on_topped)
	player.slipped.connect(_on_slipped)


## 맵이 바뀌는 동안에는 다음 HUD가 이어받으므로 마우스를 그대로 둔다.
func _exit_tree() -> void:
	if _journey != null and not _journey.traveling:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(_delta: float) -> void:
	if _map == null or _page != "":
		return
	var now: Dictionary = _map.player.snapshot()
	var climbing: bool = now["state"] in ["climb", "mantle"]
	var pos: Vector3 = now["pos"]
	var rise := roundi(pos.y - _height_zero)
	_height.text = "%s %s m" % [_height_from, "%+d" % rise if rise != 0 else "0"]
	_show_prompt(now["focus"])
	_show_stamina(now["stamina"], climbing)
	_show_aside(climbing, now["carrying"])


# 출발점에서 잰 높이 ----------------------------------------------------------

## 출발점이 이 맵의 y로 몇 m인지. 이웃 맵은 서로를 가리키는 같은 id의 출입구를 한자리로 보고 잇는다.
## 맵 데이터만 읽으므로 어느 맵을 먼저 열어도, 다시 들러도 같다. 출발점까지 이어지지 않으면 null이다.
static func _start_y(data: Dictionary, passed: Array = []) -> Variant:
	var doors: Array[Dictionary] = []
	for row: Dictionary in data.get("props", []):
		if row["kind"] == "start":
			return row["pos"].y
		if row["kind"] == "portal" and not row["to"] in passed:
			doors.append(row)
	for door in doors:
		var beyond := _data_of(door["to"])
		for twin: Dictionary in beyond.get("props", []):
			if twin["id"] != door["id"] or twin["to"] != data["map"]:
				continue
			var there: Variant = _start_y(beyond, passed + [data["map"]])
			if there != null:
				return there + door["pos"].y - twin["pos"].y
	return null


## 이웃 맵의 데이터. 그 맵이 없으면 비어 있다.
static func _data_of(map_id: String) -> Dictionary:
	var path := "res://maps/%s_data.gd" % map_id
	if not ResourceLoader.exists(path):
		return {}
	var script := load(path) as Script
	return script.get_script_constant_map().get("DATA", {}) if script != null else {}


# 화면 아래 -----------------------------------------------------------------

func _show_prompt(focus: String) -> void:
	var prop: Node3D = _map.piece(focus)
	var text: String = prop.prompt() if prop != null else ""
	if text != "" and prop.get_meta(&"kind") == "plinth":
		text += "  %d / 4" % _journey.stacked()
	_prompt.visible = text != ""
	_prompt_text.text = text


## 벽에 있거나 덜 찼을 때만 보인다. 바닥나기 전에 깜박여 솟은 바위를 찾게 한다.
func _show_stamina(left: float, climbing: bool) -> void:
	var share := clampf(left / _full, 0.0, 1.0)
	_gauge.visible = climbing or share < 1.0
	_gauge_fill.set_anchor(SIDE_RIGHT, share, true)  # 속성으로 바꾸면 offset이 되맞춰져 길이가 그대로 남는다
	var blink := 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.012)
	_gauge_fill.color = Color(CHALK, blink if climbing and share < LOW_STAMINA else 1.0)


func _show_aside(climbing: bool, carrying: bool) -> void:
	var raw := ""
	if climbing and not _climbed:
		raw = "{move_forward} 옮겨 짚기    {look_up} 위아래 살피기    {dodge} 손 놓기"
	elif climbing and carrying:
		raw = "돌은 허리에 찼다. 올라서면 다시 손에 든다."
	elif carrying:
		raw = "{interact} 돌 내려놓기    {attack} 칼 뽑기, 돌은 떨어진다"
	_aside.visible = raw != ""
	_word(_aside, raw)


## 같은 말이 다시 오면 겹쳐 쌓지 않고 처음부터 센다. 쉬는 동안에는 시간이 멈춘다.
## 한 줄에 넘치면 문장마다 줄을 바꾼다. 엔진은 한글을 글자 사이에서도 끊어 "요."만 다음 줄에 남기기도 한다.
func _say(text: String) -> void:
	for old: Node in _talk.get_children():
		if old.get_meta(&"said") == text or _talk.get_child_count() > 2:
			_talk.remove_child(old)
			old.queue_free()
	var label := _label(text, TALK_SIZE)
	if _overflows(label):
		_word(label, text.replace(". ", ".\n"))
	if _overflows(label):  # 문장 하나가 한 줄보다 길 때만 엔진에 맡긴다
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = TALK_WIDTH
		label.size.x = TALK_WIDTH  # 폭을 먼저 알아야 첫 프레임부터 줄 수가 맞는다
	var box := _panel(Color(INK, 0.82), 20.0, 10.0)
	box.set_meta(&"said", text)
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(label)
	_talk.add_child(box)
	var life := box.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	life.tween_interval(clampf(1.8 + text.length() * 0.075, 3.0, 9.0))
	life.tween_property(box, ^"modulate:a", 0.0, 0.35)
	life.tween_callback(box.queue_free)


## 가장 긴 줄이 알림 한 줄의 폭을 넘는가
func _overflows(label: Label) -> bool:
	return _font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, TALK_SIZE).x > TALK_WIDTH


## 맵에 들어설 때 이름을 잠깐 띄운다.
func _announce() -> void:
	var title := _label(_map.data["title"], 40)
	_root.add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.position.y = 96.0
	title.modulate.a = 0.0
	var life := title.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	life.tween_property(title, ^"modulate:a", 1.0, 0.5)
	life.tween_interval(2.4)
	life.tween_property(title, ^"modulate:a", 0.0, 0.8)
	life.tween_callback(title.queue_free)


func _on_topped(_wall_id: String, gain: float) -> void:
	if gain >= 10.0:
		_say("%d m를 올랐다." % roundi(gain))


func _on_slipped(reason: String) -> void:
	if reason == "stamina":
		_say("기력이 다해 손이 풀렸다. 솟은 바위에 올라서면 기력이 돌아온다.")


func _on_changed(key: String, id: String) -> void:
	if key == "lesson" and id == "climb":
		_climbed = true
	elif key == "stones" and _journey.carried() == id:
		_say("소원성취돌을 들었다. 달리고 뛰고 벽을 올라도 놓치지 않는다.")


# 지도와 쉬는 화면 ------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if _map == null or _journey.traveling:
		return
	if _page == "":
		if _resting and not _held(PLAY_ACTIONS):
			_resting = false
			get_tree().paused = false
		elif _tapped([&"menu"]):
			_turn_to("menu")
		elif _tapped([&"map"]):
			_turn_to("map")
	elif _tapped([&"menu", &"dodge", &"ui_cancel"]) or (_page == "map" and _tapped([&"map"])):
		_turn_to("")
	elif _page == "menu":
		_steer()


## 펼친 동안에는 놀이가 멈춘다. 닫을 때 누른 버튼이 놀이로 새어 나가지 않게, 멈춤은 버튼이 떨어진 뒤에 푼다.
func _turn_to(page: String) -> void:
	_page = page
	var open := page != ""
	if open:
		_resting = true
		get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	_curtain.visible = open
	_below.visible = not open
	_height.visible = not open
	_atlas.visible = page != "menu"
	_atlas.spread(page == "map")
	_menu.visible = page == "menu"
	if page == "menu":
		_items[1].disabled = not _journey.has_save()
		_pick(0)


## 이번 틱에 새로 눌린 동작이 있는지
func _tapped(actions: Array[StringName]) -> bool:
	return actions.any(func(action: StringName) -> bool: return Input.is_action_just_pressed(action))


func _held(actions: Array[StringName]) -> bool:
	return actions.any(func(action: StringName) -> bool: return Input.is_action_pressed(action))


func _steer() -> void:
	var step := 0
	if _tapped([&"ui_up", &"move_forward"]):
		step = -1
	elif _tapped([&"ui_down", &"move_back"]):
		step = 1
	if step != 0:
		# 스틱 하나가 두 동작의 문턱을 서로 다른 틱에 넘는다. 한 번 기울이면 한 칸만 간다
		if Time.get_ticks_msec() >= _next_step:
			_next_step = Time.get_ticks_msec() + 160
			var index := _picked + step
			if index > 0 and index < _items.size() and _items[index].disabled:
				index += step
			_pick(clampi(index, 0, _items.size() - 1))
	elif _tapped([&"ui_accept", &"interact", &"kick"]):
		_choose(_picked)


func _pick(index: int) -> void:
	_picked = index
	_asked = -1
	for n: int in _items.size():
		_items[n].text = CHOICES[n][0]
		_items[n].modulate.a = 1.0 if n == index else 0.45


## 되돌릴 수 없는 항목은 무엇을 잃는지 알리고 한 번 더 묻는다.
func _choose(index: int) -> void:
	if _items[index].disabled:
		return
	if index != _picked:
		_pick(index)
	if CHOICES[index][1] != "" and _asked != index:
		_asked = index
		_items[index].text = CHOICES[index][1]
		return
	match index:
		0:
			_turn_to("")
		1:
			_journey.resume()  # 떠나기 시작하면 travel_started가 이 화면을 닫는다
		2:
			get_tree().quit()


# 버튼 이름 -----------------------------------------------------------------

## 이름을 바꿀 기기만 알아낸다. 조작은 모두 _physics_process에서 Input 조회로 읽는다.
func _input(event: InputEvent) -> void:
	var pad := _pad
	if event is InputEventKey or event is InputEventMouseButton:
		pad = ""
	elif event is InputEventJoypadButton:
		pad = _maker(event.device)
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5:
		pad = _maker(event.device)
	if pad == _pad:
		return
	_pad = pad
	get_tree().root.set_meta(&"pad", pad)  # 맵이 바뀌면 HUD도 새로 만들어진다
	for label: Label in _root.find_children("*", "Label", true, false):
		if label.has_meta(&"raw"):
			label.text = _fill(label.get_meta(&"raw"))


## 아직 아무것도 누르지 않았으면 패드로 본다. 패드 우선이 이 게임의 전제다.
func _known_pad() -> String:
	var window := get_tree().root
	if window.has_meta(&"pad"):
		return window.get_meta(&"pad")
	var pads := Input.get_connected_joypads()
	return "xbox" if pads.is_empty() else _maker(pads[0])


static func _maker(device: int) -> String:
	var title := Input.get_joy_name(device).to_lower()
	for maker: String in MAKERS:
		for word: String in MAKERS[maker]:
			if title.contains(word):
				return maker
	return "xbox"


func _fill(raw: String) -> String:
	var out := ""
	var from := 0
	for found: RegExMatch in _token.search_all(raw):
		out += raw.substr(from, found.get_start() - from)
		from = found.get_end()
		var action := found.get_string(1)
		if InputMap.has_action(action):
			var key := _key(action)
			out += key + _particle(key, found.get_string(2))
		else:
			push_warning("hud: 없는 동작을 가리키는 글이다: %s" % found.get_string())
			out += found.get_string()
	return out + raw.substr(from)


func _key(action: String) -> String:
	if _pad == "":
		if action.begins_with("look_"):
			return "마우스"
		if action.begins_with("move_"):
			return "WASD"
	for event: InputEvent in InputMap.action_get_events(action):
		if _pad == "" and event is InputEventKey:
			return OS.get_keycode_string((event as InputEventKey).physical_keycode).replace("Escape", "Esc")
		if _pad == "" and event is InputEventMouseButton:
			var left := (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
			return "왼쪽 클릭" if left else "오른쪽 클릭"
		if _pad != "" and event is InputEventJoypadButton:
			return PADS[_pad].get((event as InputEventJoypadButton).button_index, action)
		if _pad != "" and event is InputEventJoypadMotion:
			return "왼쪽 스틱" if (event as InputEventJoypadMotion).axis < JOY_AXIS_RIGHT_X else "오른쪽 스틱"
	return action


## "오른쪽 스틱으로", "마우스로"처럼 이름의 받침에 맞는 조사를 고른다.
static func _particle(word: String, given: String) -> String:
	for pair: Array in PARTICLES:
		if given in pair:
			var end := _coda(word)
			return pair[0] if end == "ㅇ" or (end == "ㄹ" and pair[1] != "로") else pair[1]
	return given


## 마지막 글자를 소리 낼 때의 받침. 없으면 "", ㄹ이면 "ㄹ", 그 밖은 모두 "ㅇ"이다.
static func _coda(word: String) -> String:
	var last := word.right(1)
	var code := last.unicode_at(0)
	if code >= 0xAC00 and code <= 0xD7A3:  # 한글 음절은 받침 28가지가 차례로 되풀이된다
		var tail := (code - 0xAC00) % 28
		return "" if tail == 0 else ("ㄹ" if tail == 8 else "ㅇ")
	if last == "L" or last == "R":  # 엘, 알
		return "ㄹ"
	return "ㅇ" if last in ["M", "N", "1"] else ""  # 엠, 엔, 원


# 세우기 -------------------------------------------------------------------

func _build() -> void:
	var error := _font.load_dynamic_font(FONT_PATH)
	if error != OK:
		push_error("hud: 글꼴을 열 수 없다: %s" % error_string(error))
	var theme := Theme.new()
	theme.default_font = _font
	theme.default_font_size = 20
	theme.set_color(&"font_color", &"Label", CHALK)
	theme.set_color(&"font_outline_color", &"Label", Color(INK, 0.9))
	theme.set_constant(&"outline_size", &"Label", 6)
	_root.theme = theme
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_below()
	_curtain.color = Color(0.05, 0.05, 0.05, 0.88)
	_root.add_child(_curtain)
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_menu()

	_atlas = Atlas.new()
	_root.add_child(_atlas)
	_atlas.setup(_map)
	_height = _label("", 16)
	_root.add_child(_height)
	_height.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_height.offset_left = -Atlas.MARGIN - Atlas.MINI
	_height.offset_right = -Atlas.MARGIN
	_height.offset_top = Atlas.MARGIN + Atlas.MINI + 6.0


## 아래에서 위로 조작 안내, 기력, 할 수 있는 일, 알림이 쌓인다.
func _build_below() -> void:
	_below.alignment = BoxContainer.ALIGNMENT_END
	_below.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_below.add_theme_constant_override(&"separation", 14)
	_root.add_child(_below)
	_below.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 36)

	_talk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_talk.add_theme_constant_override(&"separation", 8)
	_prompt.add_theme_constant_override(&"separation", 10)
	_prompt.add_child(_cap("{interact}"))
	_prompt_text = _label("", 22)
	_prompt.add_child(_prompt_text)
	_gauge.color = Color(INK, 0.7)
	_gauge.custom_minimum_size = Vector2(300.0, 10.0)
	_gauge.add_child(_gauge_fill)
	_gauge_fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_aside = _label("", 18)
	for part: Control in [_talk, _prompt, _gauge, _aside]:
		part.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_below.add_child(part)


## 왼쪽에 항목, 오른쪽에 조작표. 두 번 처리되지 않도록 버튼의 포커스는 끄고 _steer()가 고른다.
func _build_menu() -> void:
	_menu.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_theme_constant_override(&"separation", 96)
	_root.add_child(_menu)
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var list := VBoxContainer.new()
	list.alignment = BoxContainer.ALIGNMENT_CENTER
	list.add_theme_constant_override(&"separation", 16)
	_menu.add_child(list)
	list.add_child(_label("쉬는 중", 34))
	for n: int in CHOICES.size():
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(440.0, 54.0)
		button.pressed.connect(_choose.bind(n))
		button.mouse_entered.connect(_hover.bind(n))
		list.add_child(button)
		_items.append(button)
	var table := GridContainer.new()
	table.columns = 2
	table.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	table.add_theme_constant_override(&"h_separation", 16)
	table.add_theme_constant_override(&"v_separation", 10)
	_menu.add_child(table)
	for row: Array in CONTROLS:
		var cap := _cap(row[0])
		cap.size_flags_horizontal = Control.SIZE_SHRINK_END
		table.add_child(cap)
		var what := _label(row[1], 18)
		what.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		table.add_child(what)


## 가만히 둔 마우스가 패드로 고른 항목을 빼앗지 않는다. 되묻는 중인 항목 위에서 움직여도 그대로 둔다.
func _hover(index: int) -> void:
	if index != _picked and not _items[index].disabled:
		_pick(index)


## 기기가 바뀌면 다시 풀어 쓸 수 있게 원래 글을 함께 남긴다.
func _word(label: Label, raw: String) -> void:
	if label.get_meta(&"raw", "") != raw:
		label.set_meta(&"raw", raw)
		label.text = _fill(raw)


func _label(raw: String, font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override(&"font_size", font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_word(label, raw)
	return label


## 버튼 이름을 밝은 판 위에 적는다.
func _cap(raw: String) -> PanelContainer:
	var label := _label(raw, 18)
	label.custom_minimum_size.x = 20.0
	label.add_theme_color_override(&"font_color", INK)
	label.add_theme_constant_override(&"outline_size", 0)
	var cap := _panel(CHALK, 9.0, 3.0)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.add_child(label)
	return cap


func _panel(color: Color, beside: float, above: float) -> PanelContainer:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(6)
	style.content_margin_left = beside
	style.content_margin_right = beside
	style.content_margin_top = above
	style.content_margin_bottom = above
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override(&"panel", style)
	return panel
