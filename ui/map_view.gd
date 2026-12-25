extends Control
## The chart at one scale: the round minimap, or the whole sheet. North is up in both.

const Ink := preload("res://ui/ink.gd")
const Chart := preload("res://ui/chart.gd")
const PAPER_SHADER: Shader = preload("res://ui/paper.gdshader")
const STROKE_SHADER: Shader = preload("res://ui/stroke.gdshader")

const RIM: float = 11.0  # how far inside the lens a pinned goal sits
const CONE: float = 0.5  # half angle of the view wedge

var ratio: float  # pixels per metre
var focus: Vector2  # metres under the middle
var player: Vector2
var facing: Vector2 = Vector2.UP
var gaze: Vector2 = Vector2.UP  # camera direction

var _chart: Chart
var _font: Font
var _lens: bool
var _paper: ShaderMaterial = ShaderMaterial.new()
var _stroke: ShaderMaterial = ShaderMaterial.new()
var _strokes: Node2D = Node2D.new()
var _marks: Control = Control.new()


func _init(chart: Chart, font: Font, box: Vector2, across: float, lens: bool) -> void:
	_chart = chart
	_font = font
	_lens = lens
	ratio = box.x / across
	size = box
	mouse_filter = MOUSE_FILTER_IGNORE

	var frame: Control = Control.new()
	frame.size = box
	frame.clip_contents = true
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(frame)

	var sheet: ColorRect = ColorRect.new()
	sheet.size = box
	sheet.mouse_filter = MOUSE_FILTER_IGNORE
	sheet.material = _paper
	_paper.shader = PAPER_SHADER
	_paper.set_shader_parameter("ratio", ratio)
	_paper.set_shader_parameter("blank", 0.8 if lens else 1.0)
	frame.add_child(sheet)

	_stroke.shader = STROKE_SHADER
	_strokes.material = _stroke
	_strokes.scale = Vector2(ratio, ratio)
	_strokes.draw.connect(_draw_strokes)
	frame.add_child(_strokes)

	_marks.mouse_filter = MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	chart.adopt(_paper)
	chart.adopt(_stroke)
	aim(chart.bounds.get_center())


## Puts a point of the world under the middle of the view.
func aim(at: Vector2) -> void:
	focus = at
	var span: Vector2 = size / ratio
	var corner: Vector2 = focus - span * 0.5
	_strokes.position = -corner * ratio
	_paper.set_shader_parameter("view", Vector4(corner.x, corner.y, span.x, span.y))
	if _lens:
		var lens: Vector3 = Vector3(focus.x, focus.y, span.x * 0.5)
		_paper.set_shader_parameter("lens", lens)
		_stroke.set_shader_parameter("lens", lens)


func refresh() -> void:
	_marks.queue_redraw()


func _on_view(at: Vector2) -> Vector2:
	return (at - focus) * ratio + size * 0.5


# Strokes, in metres.

func _draw_strokes() -> void:
	var streams: Array = _chart.entries("water")
	for shore: bool in [true, false]:
		for stream: Dictionary in streams:
			var wide: float = stream.get("width", 6.0)
			_brush(Chart.flat(stream["pts"]), wide if shore else maxf(wide - 3.2, wide * 0.6), Ink.SHORE if shore else Ink.WATER)
	for kind: String in ["return", "side", "main"]:
		for path: Dictionary in _chart.entries("paths"):
			if path.get("kind", "main") != kind:
				continue
			var line: PackedVector2Array = Chart.flat(path["pts"])
			var wide: float = path.get("width", 4.0)
			match kind:
				"main":
					_brush(line, maxf(wide, 4.2), Ink.ROAD)
				"side":
					_brush(line, maxf(wide * 0.7, 2.8), Ink.ROAD)
				"return":
					for dash: PackedVector2Array in _dashes(line, 7.0, 5.0):
						_strokes.draw_polyline(dash, Ink.ROAD, 2.8, true)
	for wall: Chart.Wall in _chart.walls:
		_draw_wall(wall)


func _brush(line: PackedVector2Array, wide: float, tint: Color) -> void:
	if line.size() < 2:
		return
	_strokes.draw_polyline(line, tint, wide, true)
	for at: Vector2 in line:
		_strokes.draw_circle(at, wide * 0.5, tint, true, -1.0, true)


## A lip of ink with hachures falling to the foot. Climbable walls fall in ochre.
func _draw_wall(wall: Chart.Wall) -> void:
	var tint: Color = Ink.OCHRE if wall.climbable else Ink.INK
	for i: int in wall.foot.size() - 1:
		var ticks: int = maxi(1, roundi(wall.foot[i].distance_to(wall.foot[i + 1]) / 3.6))
		for k: int in ticks:
			var t: float = (k + 0.5) / ticks
			var lip: Vector2 = wall.lip[i].lerp(wall.lip[i + 1], t)
			var foot: Vector2 = wall.foot[i].lerp(wall.foot[i + 1], t)
			_strokes.draw_line(lip, foot + (foot - lip) * 0.35, tint, 1.7, true)
	_strokes.draw_polyline(wall.lip, Ink.INK, 3.0, true)


func _dashes(line: PackedVector2Array, on: float, off: float) -> Array:
	var out: Array = []
	var dash: PackedVector2Array = PackedVector2Array()
	var drawing: bool = true
	var left: float = on
	for i: int in line.size() - 1:
		var from: Vector2 = line[i]
		if drawing:
			dash.append(from)
		while from.distance_to(line[i + 1]) > left:
			from = from.move_toward(line[i + 1], left)
			if drawing:
				dash.append(from)
				out.append(dash)
				dash = PackedVector2Array()
			else:
				dash.append(from)
			drawing = not drawing
			left = on if drawing else off
		left -= from.distance_to(line[i + 1])
	if drawing and not line.is_empty() and dash.size() > 0:
		dash.append(line[-1])
		out.append(dash)
	return out


# Marks, in pixels.

func _draw_marks() -> void:
	var here: Vector2 = _on_view(player)
	var taken: Array = [Rect2(here - Vector2(13, 13), Vector2(26, 26))]
	for wall: Chart.Wall in _chart.walls:
		if wall.climbable and _chart.seen(wall.middle):
			var at: Vector2 = _on_view(wall.middle) + wall.outward * 15.0
			if _shows(at, 9.0):
				_badge(at, "climb", 7.0, false)
				taken.append(Rect2(at - Vector2(10, 10), Vector2(20, 20)))
	var labelled: Array = []
	for spot: Chart.Spot in _chart.known:
		var at: Vector2 = _on_view(spot.at)
		if not _shows(at, 9.0):
			continue
		var big: bool = spot.altar or spot.kind == "boss"
		_badge(at, spot.kind, 10.0 if big else 8.0, spot == _chart.goal)
		taken.append(Rect2(at - Vector2(13, 13), Vector2(26, 26)))
		if spot.title != "" and spot.kind != "fire":
			labelled.append(spot)
	if _lens:
		_draw_north()
		_draw_goal()
	else:
		_draw_regions(taken)
		for spot: Chart.Spot in labelled:
			_draw_label(_on_view(spot.at), spot.title, taken)
	_draw_player(here)


func _shows(at: Vector2, margin: float) -> bool:
	if _lens:
		return at.distance_to(size * 0.5) < size.x * 0.5 - margin
	return Rect2(Vector2.ZERO, size).grow(-margin).has_point(at)


func _badge(at: Vector2, kind: String, r: float, lit: bool) -> void:
	_marks.draw_circle(at, r + 4.0, Color(Ink.PAPER, 0.9), true, -1.0, true)
	_marks.draw_arc(at, r + 4.0, 0.0, TAU, 36, Ink.OCHRE if lit else Color(Ink.INK, 0.55), 2.0 if lit else 1.0, true)
	Ink.pictogram(_marks, kind, at, r * 0.86, Ink.INK, Ink.OCHRE, Ink.PAPER)


func _draw_player(at: Vector2) -> void:
	var wedge: PackedVector2Array = [at]
	var fade: PackedColorArray = [Color(Ink.OCHRE, 0.5)]
	var reach: float = 40.0 if _lens else 30.0
	for i: int in 9:
		wedge.append(at + gaze.rotated(lerpf(-CONE, CONE, i / 8.0)) * reach)
		fade.append(Color(Ink.OCHRE, 0.0))
	if gaze.length_squared() > 0.01:
		_marks.draw_polygon(wedge, fade)
	var turn: float = facing.angle() + PI * 0.5
	var arrow: PackedVector2Array = [Vector2(0, -1.2), Vector2(0.88, 0.92), Vector2(0, 0.46), Vector2(-0.88, 0.92)]
	Ink.blob(_marks, Transform2D(turn, Vector2(12.5, 12.5), 0.0, at) * arrow, Ink.PAPER)
	Ink.blob(_marks, Transform2D(turn, Vector2(10.5, 10.5), 0.0, at) * arrow, Ink.INK)
	Ink.blob(_marks, Transform2D(turn, Vector2(6.6, 6.6), 0.0, at) * arrow, Ink.AMBER)


func _draw_north() -> void:
	var at: Vector2 = Vector2(size.x * 0.5, 1.0)
	_marks.draw_circle(at, 10.5, Ink.INK, true, -1.0, true)
	var wide: float = Ink.text_width(_font, "북", 12)
	_marks.draw_string(_font, Vector2(at.x - wide * 0.5, Ink.baseline(_font, at.y, 12)), "북", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Ink.AMBER)


## Keeps a settled goal on the rim while it lies beyond the lens.
func _draw_goal() -> void:
	if _chart.goal == null:
		return
	var away: Vector2 = _on_view(_chart.goal.at) - size * 0.5
	var rim: float = size.x * 0.5 - RIM
	if away.length() <= rim + 2.0:
		return
	var way: Vector2 = away.normalized()
	var at: Vector2 = size * 0.5 + way * rim
	var side: Vector2 = way.orthogonal() * 6.0
	var tip: PackedVector2Array = [at + way * 21.0, at + way * 11.0 + side, at + way * 11.0 - side]
	Ink.blob(_marks, tip, Ink.AMBER)
	_badge(at, _chart.goal.kind, 8.0, true)


func _draw_regions(taken: Array) -> void:
	for region: Dictionary in _chart.entries("maps"):
		var poly: PackedVector2Array = region["poly"]
		var title: String = region["name"]
		var middle: Vector2 = Vector2.ZERO
		var hits: int = 0
		# The name sits on ground the player has walked, so it appears with the paint.
		var area: Rect2 = Rect2(poly[0], Vector2.ZERO)
		for at: Vector2 in poly:
			area = area.expand(at)
		for i: int in 144:
			var at: Vector2 = area.position + area.size * Vector2((i % 12 + 0.5) / 12.0, (floori(i / 12.0) + 0.5) / 12.0)
			if _chart.seen(at) and Geometry2D.is_point_in_polygon(at, poly):
				middle += at
				hits += 1
		if hits < 3:
			continue
		var span: Vector2 = Vector2(Ink.text_width(_font, title, 24) + 8.0, 30.0)
		var spot: Vector2 = _on_view(middle / hits)
		for step: Vector2 in [Vector2.ZERO, Vector2(0, -36), Vector2(0, 36), Vector2(-60, 0), Vector2(60, 0), Vector2(0, -72), Vector2(0, 72)]:
			var box: Rect2 = Rect2(spot + step - span * 0.5, span)
			if _free(box, taken):
				taken.append(box)
				_text(box.get_center(), title, 24, Color(Ink.INK, 0.78))
				break


func _draw_label(at: Vector2, title: String, taken: Array) -> void:
	var span: Vector2 = Vector2(Ink.text_width(_font, title, 14) + 6.0, 18.0)
	for way: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var box: Rect2 = Rect2(at + way * (Vector2(17, 23) + Vector2(span.x * 0.5, 0)) - span * 0.5, span)
		if _free(box, taken):
			taken.append(box)
			_text(box.get_center(), title, 14, Ink.INK)
			return


func _free(box: Rect2, taken: Array) -> bool:
	if not Rect2(Vector2.ZERO, size).grow(-6.0).encloses(box):
		return false
	for other: Rect2 in taken:
		if other.intersects(box):
			return false
	return true


func _text(mid: Vector2, text: String, px: int, tint: Color) -> void:
	var from: Vector2 = Vector2(mid.x - Ink.text_width(_font, text, px) * 0.5, Ink.baseline(_font, mid.y, px))
	_marks.draw_string_outline(_font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6, Color(Ink.PAPER, 0.7))
	_marks.draw_string(_font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)
