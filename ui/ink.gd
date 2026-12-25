extends RefCounted
## Palette, type, pictograms and button glyphs shared by every HUD element.

const PAPER: Color = Color("f4ead3")
const DIM: Color = Color("d3c6a7")
const INK: Color = Color("1e1a17")
const AMBER: Color = Color("ecb453")  # accent on ink
const OCHRE: Color = Color("b9661a")  # the same accent on paper
const WATER: Color = Color("7fa3a6")
const SHORE: Color = Color("4d7076")
const ROAD: Color = Color("6d4c2e")

const FONT_PATH: String = "res://fonts/NanumGothic-Bold.ttf"
const GLYPH_SCALE: float = 1.45  # button height over text size
const GLYPH_PAD: float = 3.0

## Silhouettes in a unit box, y down. Each layer is [role, outline].
const PICTOGRAMS: Dictionary = {
	"start": [
		["fill", [Vector2(-1, 0.02), Vector2(-0.82, -0.4), Vector2(-0.4, -0.74), Vector2(0.4, -0.74), Vector2(0.82, -0.4), Vector2(1, 0.02), Vector2(0.86, 0.16), Vector2(-0.86, 0.16)]],
		["fill", [Vector2(-0.64, 0.1), Vector2(0.64, 0.1), Vector2(0.64, 0.8), Vector2(-0.64, 0.8)]],
		["cut", [Vector2(-0.18, 0.32), Vector2(0.18, 0.32), Vector2(0.18, 0.8), Vector2(-0.18, 0.8)]],
	],
	"prayer": [
		["fill", [Vector2(-1, 0.82), Vector2(-0.98, 0.2), Vector2(-0.78, -0.36), Vector2(-0.38, -0.78), Vector2(0.1, -0.92), Vector2(0.56, -0.7), Vector2(0.88, -0.2), Vector2(1, 0.3), Vector2(1, 0.82)]],
		["cut", [Vector2(-0.48, 0.82), Vector2(-0.48, 0.16), Vector2(-0.3, -0.2), Vector2(0, -0.34), Vector2(0.3, -0.2), Vector2(0.48, 0.16), Vector2(0.48, 0.82)]],
		["glow", [Vector2(-0.2, 0.82), Vector2(-0.22, 0.44), Vector2(0, 0), Vector2(0.22, 0.44), Vector2(0.2, 0.82)]],
	],
	"wish": [
		["glow", [Vector2(-0.95, 0.15), Vector2(-0.8, -0.3), Vector2(-0.35, -0.62), Vector2(0.25, -0.66), Vector2(0.75, -0.36), Vector2(0.95, 0.1), Vector2(0.78, 0.52), Vector2(0.25, 0.7), Vector2(-0.4, 0.68), Vector2(-0.82, 0.5)]],
		["cut", [Vector2(-0.52, 0.02), Vector2(-0.42, -0.24), Vector2(-0.1, -0.4), Vector2(0.24, -0.4), Vector2(-0.08, -0.2), Vector2(-0.3, 0.04)]],
	],
	"fox": [
		["glow", [Vector2(-0.78, 0.86), Vector2(-0.34, 0.8), Vector2(0.22, 0.52), Vector2(0.64, 0.06), Vector2(0.78, -0.45), Vector2(0.52, -0.98), Vector2(0.2, -0.64), Vector2(-0.18, -0.3), Vector2(-0.56, 0.1), Vector2(-0.86, 0.52)]],
		["cut", [Vector2(0.52, -0.98), Vector2(0.78, -0.45), Vector2(0.5, -0.36), Vector2(0.2, -0.64)]],
	],
	"fire": [
		["fill", [Vector2(0.04, -1), Vector2(0.38, -0.44), Vector2(0.72, 0.08), Vector2(0.6, 0.62), Vector2(0.2, 0.9), Vector2(-0.26, 0.9), Vector2(-0.64, 0.6), Vector2(-0.7, 0.12), Vector2(-0.44, -0.24), Vector2(-0.3, 0.02), Vector2(-0.1, -0.5)]],
		["glow", [Vector2(0.06, -0.1), Vector2(0.32, 0.36), Vector2(0.18, 0.68), Vector2(-0.18, 0.68), Vector2(-0.3, 0.38)]],
	],
	"artisan": [
		["fill", [Vector2(-1, -0.46), Vector2(-0.46, -0.5), Vector2(-0.46, -0.64), Vector2(0.92, -0.64), Vector2(0.92, -0.22), Vector2(0.42, -0.08), Vector2(0.3, 0.3), Vector2(0.64, 0.5), Vector2(0.64, 0.76), Vector2(-0.52, 0.76), Vector2(-0.52, 0.5), Vector2(-0.18, 0.3), Vector2(-0.26, -0.02), Vector2(-0.64, -0.14)]],
	],
	"boss": [
		["fill", [Vector2(-0.92, 0.88), Vector2(-0.88, -0.36), Vector2(-0.34, -0.36), Vector2(-0.28, 0.88)]],
		["fill", [Vector2(0.28, 0.88), Vector2(0.36, -0.36), Vector2(0.86, -0.36), Vector2(0.94, 0.88)]],
		["fill", [Vector2(-1, -0.4), Vector2(-0.76, -0.82), Vector2(-0.1, -0.96), Vector2(0.62, -0.86), Vector2(1, -0.46), Vector2(0.84, -0.22), Vector2(-0.84, -0.2)]],
		["glow", [Vector2(-0.12, 0.88), Vector2(-0.14, 0.2), Vector2(0, -0.04), Vector2(0.14, 0.2), Vector2(0.12, 0.88)]],
	],
	"climb": [
		["glow", [Vector2(-0.85, 0), Vector2(0, -0.9), Vector2(0.85, 0), Vector2(0.85, 0.36), Vector2(0, -0.5), Vector2(-0.85, 0.36)]],
		["fill", [Vector2(-0.85, 0.62), Vector2(0, -0.28), Vector2(0.85, 0.62), Vector2(0.85, 0.98), Vector2(0, 0.12), Vector2(-0.85, 0.98)]],
	],
}

const FACES: Dictionary = {"xbox": ["A", "B", "X", "Y"], "nintendo": ["B", "A", "Y", "X"]}
const SHOULDERS: Dictionary = {
	"xbox": ["LB", "RB", "LT", "RT"], "sony": ["L1", "R1", "L2", "R2"], "nintendo": ["L", "R", "ZL", "ZR"],
}


class Glyph extends RefCounted:
	var shape: String = "cap"  # cap, disc, stick, mouse, cross, menu, view
	var text: String = ""
	var mark: int = -1  # sony face, mouse button or d-pad arm


class Row extends RefCounted:
	var width: float = 0.0
	var at: PackedFloat32Array = PackedFloat32Array()
	var items: Array = []  # String or Glyph, starting at the matching `at`


static func load_font() -> Font:
	if FileAccess.file_exists(FONT_PATH):
		var file: FontFile = FontFile.new()
		if file.load_dynamic_font(FONT_PATH) == OK:
			return file
	if ResourceLoader.exists(FONT_PATH):
		return load(FONT_PATH) as Font
	return ThemeDB.fallback_font


## "keys", or the maker whose button names the pad carries.
static func maker(joy: int) -> String:
	var title: String = Input.get_joy_name(joy).to_lower()
	for word: String in ["ps3", "ps4", "ps5", "dualshock", "dualsense", "sony", "playstation"]:
		if title.contains(word):
			return "sony"
	for word: String in ["nintendo", "switch", "joy-con"]:
		if title.contains(word):
			return "nintendo"
	return "xbox"


# Text with buttons in it.

## Breaks text at spaces into rows. "{jump}" turns into the button bound to it.
static func layout(font: Font, text: String, px: int, wide: float, device: String) -> Array:
	var rows: Array = []
	var gap: float = text_width(font, " ", px)
	for line: String in text.split("\n"):
		var row: Row = Row.new()
		rows.append(row)
		for word: String in line.split(" "):
			var items: Array = _pieces(word, device)
			var span: float = 0.0
			for item: Variant in items:
				span += _item_width(font, item, px)
			if row.width > 0.0:
				if row.width + gap + span > wide:
					row = Row.new()
					rows.append(row)
				else:
					row.width += gap
			for item: Variant in items:
				row.items.append(item)
				row.at.append(row.width)
				row.width += _item_width(font, item, px)
	return rows


static func draw_row(ci: CanvasItem, font: Font, row: Row, left: float, mid: float, px: int, face: Color, back: Color) -> void:
	for i: int in row.items.size():
		var x: float = left + row.at[i]
		var item: Variant = row.items[i]
		if item is Glyph:
			draw_glyph(ci, font, item as Glyph, Vector2(x + GLYPH_PAD, mid), px * GLYPH_SCALE, face, back)
		else:
			ci.draw_string(font, Vector2(x, baseline(font, mid, px)), str(item), HORIZONTAL_ALIGNMENT_LEFT, -1, px, face)


static func text_width(font: Font, text: String, px: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


static func baseline(font: Font, mid: float, px: int) -> float:
	return mid + (font.get_ascent(px) - font.get_descent(px)) * 0.5


## Text laid straight over the scene, with a thin ink edge instead of a panel.
static func write(ci: CanvasItem, font: Font, at: Vector2, text: String, px: int, tint: Color, align: float = 0.0) -> void:
	var from: Vector2 = Vector2(at.x - text_width(font, text, px) * align, baseline(font, at.y, px))
	ci.draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 5, Color(INK, 0.62 * tint.a))
	ci.draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)


static func _pieces(word: String, device: String) -> Array:
	var out: Array = []
	var rest: String = word
	while rest != "":
		var open: int = rest.find("{")
		var close: int = rest.find("}", open + 1)
		if open < 0 or close < 0:
			out.append(rest)
			break
		if open > 0:
			out.append(rest.left(open))
		out.append(glyph(rest.substr(open + 1, close - open - 1), device))
		rest = rest.substr(close + 1)
	return out


static func _item_width(font: Font, item: Variant, px: int) -> float:
	if item is Glyph:
		return glyph_width(font, item as Glyph, px * GLYPH_SCALE) + GLYPH_PAD * 2.0
	return text_width(font, str(item), px)


# Buttons.

## The button bound to an action on the active device. "move" and "look" stand for the whole stick.
static func glyph(action: String, device: String) -> Glyph:
	var out: Glyph = Glyph.new()
	if action == "move" or action == "look":
		if device != "keys":
			out.shape = "stick"
			out.text = "L" if action == "move" else "R"
		elif action == "look":
			out.shape = "mouse"
		else:
			for step: String in ["move_forward", "move_left", "move_back", "move_right"]:
				out.text += glyph(step, device).text
		return out
	out.text = action
	if not InputMap.has_action(action):
		return out
	var spare: InputEvent = null
	for event: InputEvent in InputMap.action_get_events(action):
		var is_pad: bool = event is InputEventJoypadButton or event is InputEventJoypadMotion
		if is_pad == (device != "keys"):
			return _event_glyph(event, device)
		if spare == null:
			spare = event
	return out if spare == null else _event_glyph(spare, device)


static func _event_glyph(event: InputEvent, device: String) -> Glyph:
	var out: Glyph = Glyph.new()
	var brand: String = "xbox" if device == "keys" else device
	var shoulders: Array = SHOULDERS[brand]
	if event is InputEventJoypadButton:
		var index: int = (event as InputEventJoypadButton).button_index
		match index:
			JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y:
				out.shape = "disc"
				if brand == "sony":
					out.mark = index
				else:
					var faces: Array = FACES[brand]
					out.text = faces[index]
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
				out.text = shoulders[index - JOY_BUTTON_LEFT_SHOULDER]
			JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK:
				out.shape = "stick"
				out.text = "L3" if index == JOY_BUTTON_LEFT_STICK else "R3"
			JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
				out.shape = "cross"
				out.mark = index - JOY_BUTTON_DPAD_UP
			JOY_BUTTON_START:
				out.shape = "menu"
			_:
				out.shape = "view"
	elif event is InputEventJoypadMotion:
		var axis: int = (event as InputEventJoypadMotion).axis
		if axis == JOY_AXIS_TRIGGER_LEFT or axis == JOY_AXIS_TRIGGER_RIGHT:
			out.text = shoulders[2 if axis == JOY_AXIS_TRIGGER_LEFT else 3]
		else:
			out.shape = "stick"
			out.text = "L" if axis <= JOY_AXIS_LEFT_Y else "R"
	elif event is InputEventMouseButton:
		out.shape = "mouse"
		out.mark = (event as InputEventMouseButton).button_index
	elif event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		out.text = OS.get_keycode_string(key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode)
		if out.text == "Escape":
			out.text = "Esc"
	return out


static func glyph_width(font: Font, item: Glyph, tall: float) -> float:
	match item.shape:
		"cap":
			return maxf(tall, text_width(font, item.text, int(tall * 0.56)) + tall * 0.56)
		"mouse":
			return tall * 0.72
	return tall


## `at` is the left end at mid height.
static func draw_glyph(ci: CanvasItem, font: Font, item: Glyph, at: Vector2, tall: float, face: Color, back: Color) -> void:
	var wide: float = glyph_width(font, item, tall)
	var mid: Vector2 = at + Vector2(wide * 0.5, 0.0)
	var r: float = tall * 0.5
	match item.shape:
		"cap":
			_plate(ci, Rect2(at.x, at.y - r, wide, tall), tall * 0.26, face)
			_label(ci, font, item.text, mid, int(tall * 0.56), back)
		"stick":
			ci.draw_arc(mid, r - 1.0, 0.0, TAU, 32, face, 1.6, true)
			ci.draw_circle(mid, r * 0.68, face, true, -1.0, true)
			_label(ci, font, item.text, mid, int(tall * 0.46), back)
		"mouse":
			_draw_mouse(ci, mid, Vector2(wide, tall), item.mark, face, back)
		"cross":
			var arm: float = tall * 0.17
			ci.draw_rect(Rect2(mid.x - r, mid.y - arm, tall, arm * 2.0), Color(face, 0.55))
			ci.draw_rect(Rect2(mid.x - arm, mid.y - r, arm * 2.0, tall), Color(face, 0.55))
			var way: Vector2 = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT][item.mark]
			ci.draw_rect(Rect2(mid + way * (r - arm) - Vector2(arm, arm), Vector2(arm, arm) * 2.0), face)
		_:
			ci.draw_circle(mid, r, face, true, -1.0, true)
			_draw_mark(ci, font, item, mid, tall, back)


static func _draw_mark(ci: CanvasItem, font: Font, item: Glyph, mid: Vector2, tall: float, tint: Color) -> void:
	var k: float = tall * 0.21
	var pen: float = maxf(1.6, tall * 0.075)
	if item.shape == "menu":
		for i: int in [-1, 0, 1]:
			ci.draw_line(mid + Vector2(-k, i * k * 0.8), mid + Vector2(k, i * k * 0.8), tint, pen, true)
	elif item.shape == "view":
		ci.draw_rect(Rect2(mid.x - k * 1.1, mid.y - k * 0.9, k * 1.4, k * 1.2), tint, false, pen)
		ci.draw_rect(Rect2(mid.x - k * 0.2, mid.y - k * 0.2, k * 1.4, k * 1.2), tint, false, pen)
	elif item.mark == JOY_BUTTON_A:
		ci.draw_line(mid - Vector2(k, k), mid + Vector2(k, k), tint, pen, true)
		ci.draw_line(mid + Vector2(-k, k), mid + Vector2(k, -k), tint, pen, true)
	elif item.mark == JOY_BUTTON_B:
		ci.draw_arc(mid, k * 1.1, 0.0, TAU, 24, tint, pen, true)
	elif item.mark == JOY_BUTTON_X:
		ci.draw_rect(Rect2(mid - Vector2(k, k), Vector2(k, k) * 2.0), tint, false, pen)
	elif item.mark == JOY_BUTTON_Y:
		var tri: PackedVector2Array = [mid + Vector2(0, -k * 1.2), mid + Vector2(k * 1.1, k * 0.8), mid + Vector2(-k * 1.1, k * 0.8), mid + Vector2(0, -k * 1.2)]
		ci.draw_polyline(tri, tint, pen, true)
	else:
		_label(ci, font, item.text, mid, int(tall * 0.62), tint)


static func _draw_mouse(ci: CanvasItem, mid: Vector2, box: Vector2, button: int, face: Color, back: Color) -> void:
	_plate(ci, Rect2(mid - box * 0.5, box), box.x * 0.48, face)
	var seam: float = mid.y - box.y * 0.06
	ci.draw_line(Vector2(mid.x - box.x * 0.5, seam), Vector2(mid.x + box.x * 0.5, seam), back, 1.4)
	ci.draw_line(Vector2(mid.x, mid.y - box.y * 0.5), Vector2(mid.x, seam), back, 1.4)
	if button == MOUSE_BUTTON_LEFT or button == MOUSE_BUTTON_RIGHT:
		var side: float = -1.0 if button == MOUSE_BUTTON_LEFT else 1.0
		var pad: PackedVector2Array = [Vector2(0.08, -0.06), Vector2(0.08, -0.47), Vector2(0.3, -0.42), Vector2(0.44, -0.28), Vector2(0.48, -0.06)]
		for i: int in pad.size():
			pad[i] = mid + Vector2(pad[i].x * side * box.x, pad[i].y * box.y)
		blob(ci, pad, OCHRE)
	elif button == MOUSE_BUTTON_MIDDLE:
		ci.draw_circle(Vector2(mid.x, mid.y - box.y * 0.26), box.x * 0.17, OCHRE, true, -1.0, true)


static func _plate(ci: CanvasItem, rect: Rect2, corner: float, tint: Color) -> void:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = tint
	box.set_corner_radius_all(int(corner))
	ci.draw_style_box(box, rect)


static func _label(ci: CanvasItem, font: Font, text: String, mid: Vector2, px: int, tint: Color) -> void:
	var from: Vector2 = Vector2(mid.x - text_width(font, text, px) * 0.5, baseline(font, mid.y, px))
	ci.draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)


# Shapes.

static func pictogram(ci: CanvasItem, kind: String, mid: Vector2, r: float, fill: Color, glow: Color, cut: Color) -> void:
	var tints: Dictionary = {"fill": fill, "glow": glow, "cut": cut}
	var layers: Array = PICTOGRAMS.get(kind, [])
	for layer: Array in layers:
		var outline: Array = layer[1]
		var tint: Color = tints[layer[0]]
		blob(ci, Transform2D(0.0, Vector2(r, r), 0.0, mid) * PackedVector2Array(outline), tint)


## Filled polygon with a feathered rim, since 2D has no MSAA in this renderer.
static func blob(ci: CanvasItem, outline: PackedVector2Array, tint: Color) -> void:
	ci.draw_colored_polygon(outline, tint)
	ci.draw_polyline(closed(outline), tint, 1.0, true)


static func closed(outline: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = outline.duplicate()
	out.append(outline[0])
	return out


static func pebble(mid: Vector2, wide: float, tall: float, variant: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in 24:
		var a: float = TAU * i / 24.0
		var bump: float = 1.0 + 0.05 * sin(a * 3.0 + variant * 1.7) + 0.025 * sin(a * 5.0 + variant)
		var way: Vector2 = Vector2(signf(cos(a)) * pow(absf(cos(a)), 0.7), signf(sin(a)) * pow(absf(sin(a)), 0.7))
		out.append(mid + way * Vector2(wide, tall) * 0.5 * bump)
	return out


## The tower before the prayer cave: a plinth and four wish stones. `foot` is the middle of its base.
static func cairn(ci: CanvasItem, foot: Vector2, wide: float, placed: int, base: Color, lit: Color, empty: Color) -> void:
	var y: float = foot.y
	for i: int in 5:
		var tall: float = wide * (0.24 - i * 0.012)
		var mid: Vector2 = Vector2(foot.x + sin(i * 2.4) * wide * 0.035, y - tall * 0.5)
		var stone: PackedVector2Array = pebble(mid, wide * (1.0 - i * 0.165), tall, i)
		if i > placed:
			ci.draw_polyline(closed(stone), empty, 1.3, true)
		else:
			blob(ci, stone, base if i == 0 else lit)
		y -= tall + wide * 0.02
