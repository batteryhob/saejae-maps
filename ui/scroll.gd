extends Control
## The full map: a hanging scroll of the same chart, with where you are and what you carry beside it.

const Ink := preload("res://ui/ink.gd")
const Chart := preload("res://ui/chart.gd")
const MapView := preload("res://ui/map_view.gd")

const MARGIN: float = 24.0  # metres of blank paper around the world
const SILK: Color = Color("46544d")
const WOOD: Color = Color("3a2a1e")
const COLUMN: float = 250.0
const GAP: float = 64.0
const LEAVE: float = 52.0  # pixels above and below the scroll

var device: String = "keys"
var map: MapView

var _font: Font
var _state: Dictionary
var _chart: Chart
var _wishes: int = 0
var _beat: float = 0.0


func _init(chart: Chart, font: Font, state: Dictionary, tall: float) -> void:
	_font = font
	_state = state
	_chart = chart
	mouse_filter = MOUSE_FILTER_STOP
	for point: Dictionary in chart.entries("points"):
		if point["kind"] == "wish":
			_wishes += 1
	var world: Vector2 = chart.bounds.size + Vector2(MARGIN, MARGIN) * 2.0
	var ratio: float = minf((tall - LEAVE * 2.0) / world.y, 640.0 / world.x)
	map = MapView.new(chart, font, world * ratio, world.x, false)
	add_child(map)


func arrange(area: Vector2) -> void:
	size = area
	var wide: float = map.size.x + GAP + COLUMN
	map.position = Vector2((area.x - wide) * 0.5, (area.y - map.size.y) * 0.5).round()
	queue_redraw()


## Called while open: the world keeps its state, so a slow redraw is enough.
func tick(delta: float) -> void:
	_beat -= delta
	if _beat <= 0.0:
		_beat = 0.25
		map.refresh()


func open(at: Vector2, facing: Vector2, gaze: Vector2) -> void:
	map.player = at
	map.facing = facing
	map.gaze = gaze
	map.refresh()
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.06, 0.055, 0.8))
	_draw_mount(Rect2(map.position, map.size))
	var x: float = map.position.x + map.size.x + GAP
	var y: float = size.y * 0.5 - 188.0
	var pos: Vector3 = _state.get("pos", Vector3.ZERO)
	_say(Vector2(x, y), "지금 있는 곳", 15, Ink.DIM)
	_say(Vector2(x, y + 42.0), _chart.place(), 38, Ink.PAPER)
	_say(Vector2(x, y + 84.0), "높이 %d m" % roundi(pos.y), 17, Ink.AMBER)
	draw_line(Vector2(x, y + 118.0), Vector2(x + COLUMN, y + 118.0), Color(Ink.PAPER, 0.22), 1.0)

	var placed: Array = _state.get("placed", [])
	Ink.cairn(self, Vector2(x + 44.0, y + 246.0), 84.0, placed.size(), Color("8d8371"), Ink.AMBER, Color(Ink.PAPER, 0.4))
	_say(Vector2(x + 112.0, y + 184.0), "소원돌", 18, Ink.PAPER)
	_say(Vector2(x + 112.0, y + 214.0), "%d / %d" % [placed.size(), _wishes], 22, Ink.AMBER)
	draw_line(Vector2(x, y + 278.0), Vector2(x + COLUMN, y + 278.0), Color(Ink.PAPER, 0.22), 1.0)

	draw_circle(Vector2(x + 14.0, y + 312.0), 13.0, Ink.PAPER, true, -1.0, true)
	Ink.pictogram(self, "climb", Vector2(x + 14.0, y + 312.0), 7.5, Ink.INK, Ink.OCHRE, Ink.PAPER)
	_say(Vector2(x + 40.0, y + 312.0), "오를 수 있는 절벽", 16, Ink.DIM)
	var close: Array = Ink.layout(_font, "{map} 지도 접기", 16, COLUMN, device)
	Ink.draw_row(self, _font, close[0], x - Ink.GLYPH_PAD, y + 376.0, 16, Ink.PAPER, Ink.INK)


# Silk border, then a wooden rod with amber caps at each end.
func _draw_mount(sheet: Rect2) -> void:
	draw_rect(sheet.grow_individual(12.0, 20.0, 12.0, 20.0), SILK)
	draw_rect(sheet.grow(5.0), Color(Ink.AMBER, 0.5), false, 1.0)
	for y: float in [sheet.position.y - 24.0, sheet.end.y + 24.0]:
		var rod: StyleBoxFlat = StyleBoxFlat.new()
		rod.bg_color = WOOD
		rod.set_corner_radius_all(5)
		draw_style_box(rod, Rect2(sheet.position.x - 22.0, y - 5.0, sheet.size.x + 44.0, 10.0))
		for x: float in [sheet.position.x - 22.0, sheet.end.x + 22.0]:
			draw_circle(Vector2(x, y), 7.0, Ink.AMBER, true, -1.0, true)


func _say(at: Vector2, text: String, px: int, tint: Color) -> void:
	draw_string(_font, Vector2(at.x, Ink.baseline(_font, at.y, px)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)
