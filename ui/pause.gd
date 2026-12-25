extends Control
## The pause page: go on, leave, and the buttons as they are bound right now.

signal resumed

const Ink := preload("res://ui/ink.gd")

const CONTROLS: Array = [
	["move", "걷기"], ["look", "둘러보기"], ["run", "달리기"], ["jump", "뛰기 · 붙잡기"], ["gaze", "올려다보기"],
	["attack", "칼 휘두르기"], ["dodge", "피하기"], ["kick", "발차기"], ["interact", "살피기"], ["map", "지도"],
]
const LEAVE: String = "게임 끝내기"

var device: String = "keys":
	set(value):
		if value != device:
			device = value
			queue_redraw()

var _font: Font
var _go: Button
var _quit: Button
var _sure: bool = false


func _init(font: Font) -> void:
	_font = font
	mouse_filter = MOUSE_FILTER_STOP
	_go = _choice("계속하기")
	_go.pressed.connect(func() -> void: resumed.emit())
	_quit = _choice(LEAVE)
	_quit.pressed.connect(_leave)
	_quit.focus_exited.connect(_calm)


func arrange(area: Vector2) -> void:
	size = area
	_go.position = Vector2(area.x * 0.5 - 420.0, area.y * 0.5 - 24.0)
	_quit.position = _go.position + Vector2(0.0, 54.0)
	queue_redraw()


func open() -> void:
	_calm()
	_go.grab_focus()
	queue_redraw()


# Leaving loses unsaved ground, so it asks once more.
func _leave() -> void:
	if _sure:
		get_tree().quit()
	_sure = true
	_quit.text = "한 번 더 누르면 종료"


func _calm() -> void:
	_sure = false
	_quit.text = LEAVE


func _choice(text: String) -> Button:
	var out: Button = Button.new()
	out.text = text
	out.alignment = HORIZONTAL_ALIGNMENT_LEFT
	out.size = Vector2(300.0, 46.0)
	out.add_theme_font_override("font", _font)
	out.add_theme_font_size_override("font_size", 22)
	for look: String in ["normal", "hover", "pressed", "focus", "hover_pressed", "disabled"]:
		out.add_theme_stylebox_override(look, StyleBoxEmpty.new())
	out.add_theme_color_override("font_color", Ink.DIM)
	for look: String in ["font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		out.add_theme_color_override(look, Ink.PAPER)
	out.mouse_entered.connect(out.grab_focus)
	out.draw.connect(_draw_focus.bind(out))
	add_child(out)
	return out


func _draw_focus(choice: Button) -> void:
	if choice.has_focus():
		Ink.blob(choice, Ink.pebble(Vector2(-20.0, choice.size.y * 0.5), 14.0, 10.0, 2), Ink.AMBER)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.06, 0.055, 0.8))
	var left: Vector2 = _go.position + Vector2(0.0, -78.0)
	draw_string(_font, left, "쉬어 가는 중", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Ink.PAPER)
	draw_line(left + Vector2(0.0, 30.0), left + Vector2(230.0, 30.0), Color(Ink.AMBER, 0.7), 1.5, true)

	var from: Vector2 = Vector2(size.x * 0.5 - 30.0, size.y * 0.5 - 132.0)
	for i: int in CONTROLS.size():
		var item: Ink.Glyph = Ink.glyph(CONTROLS[i][0], device)
		var at: Vector2 = from + Vector2(floorf(i / 5.0) * 250.0, (i % 5) * 58.0)
		var wide: float = Ink.glyph_width(_font, item, 30.0)
		Ink.draw_glyph(self, _font, item, Vector2(at.x + 78.0 - wide, at.y), 30.0, Ink.PAPER, Ink.INK)
		draw_string(_font, Vector2(at.x + 94.0, Ink.baseline(_font, at.y, 17)), CONTROLS[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Ink.DIM)
