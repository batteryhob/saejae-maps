extends Control
## Centred words on one stroke of ink. Fades itself and redraws only when the words change.

const Ink := preload("res://ui/ink.gd")
const WASH: Shader = preload("res://ui/wash.gdshader")

const RISE: float = 8.0  # pixels it settles by while fading in

var home: Vector2  # where its middle rests
var device: String = "keys":
	set(value):
		if value != device:
			device = value
			_lay()

var _font: Font
var _wide: float
var _speed: float
var _texts: Array = []  # [text, px, tint] per paragraph
var _rows: Array = []  # [Ink.Row, px, tint, mid]
var _on: bool = false
var _wash: ColorRect = ColorRect.new()
var _ink: ShaderMaterial = ShaderMaterial.new()


func _init(font: Font, wide: float, speed: float = 6.0) -> void:
	_font = font
	_wide = wide
	_speed = speed
	mouse_filter = MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	visible = false
	_ink.shader = WASH
	_ink.set_shader_parameter("grain", randf() * 40.0)
	_wash.material = _ink
	_wash.show_behind_parent = true
	_wash.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_wash)


func present(texts: Array) -> void:
	_on = true
	if texts != _texts:
		_texts = texts
		_lay()


func dismiss() -> void:
	_on = false


func is_idle() -> bool:
	return not _on and modulate.a == 0.0


func tall() -> float:
	return _wash.size.y


func tick(delta: float) -> void:
	modulate.a = move_toward(modulate.a, 1.0 if _on else 0.0, delta * _speed)
	visible = modulate.a > 0.0
	position = home + Vector2(0.0, (1.0 - modulate.a) * RISE)


func _lay() -> void:
	_rows.clear()
	var tall: float = 0.0
	var wide: float = 0.0
	for text: Array in _texts:
		var px: int = text[1]
		for row: Ink.Row in Ink.layout(_font, text[0], px, _wide, device):
			var step: float = px * 1.62
			_rows.append([row, px, text[2], tall + step * 0.5])
			tall += step
			wide = maxf(wide, row.width)
	for row: Array in _rows:
		row[3] -= tall * 0.5
	var extent: Vector2 = Vector2(wide + 116.0, tall + 18.0)
	_wash.size = extent
	_wash.position = -extent * 0.5
	_ink.set_shader_parameter("extent", extent)
	queue_redraw()


func _draw() -> void:
	for entry: Array in _rows:
		var row: Ink.Row = entry[0]
		Ink.draw_row(self, _font, row, -row.width * 0.5, entry[3], entry[1], entry[2], Ink.INK)
