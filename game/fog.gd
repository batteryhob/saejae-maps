extends RefCounted
## The part of the map walked so far. One pixel covers CELL metres; 255 is fully revealed.

const CELL := 4.0
const SOFT := 3.0  # pixels over which the edge fades

var image: Image

var _origin := Vector2.ZERO
var _size := Vector2i.ZERO
var _px := PackedByteArray()


func _init(bounds: Rect2) -> void:
	_origin = bounds.position
	_size = Vector2i(ceili(bounds.size.x / CELL), ceili(bounds.size.y / CELL))
	image = Image.create_empty(_size.x, _size.y, false, Image.FORMAT_L8)
	restore(PackedByteArray())


## Any other size comes from a save made before the bounds changed, so the map starts covered.
func restore(px: PackedByteArray) -> void:
	_px = px.duplicate()
	if _px.size() != _size.x * _size.y:
		_px = PackedByteArray()
		_px.resize(_size.x * _size.y)
	_push()


func cell(at: Vector3) -> Vector2i:
	return Vector2i(((Vector2(at.x, at.z) - _origin) / CELL).floor())


## True when something new was uncovered.
func reveal(at: Vector3, radius: float) -> bool:
	var c := (Vector2(at.x, at.z) - _origin) / CELL
	var r := radius / CELL
	var changed := false
	for y in range(maxi(0, floori(c.y - r)), mini(_size.y, ceili(c.y + r))):
		for x in range(maxi(0, floori(c.x - r)), mini(_size.x, ceili(c.x + r))):
			var inside := (r - Vector2(x + 0.5, y + 0.5).distance_to(c)) / SOFT
			var value := int(clampf(inside, 0.0, 1.0) * 255.0)
			var i := y * _size.x + x
			if value > _px[i]:
				_px[i] = value
				changed = true
	if changed:
		_push()
	return changed


func _push() -> void:
	image.set_data(_size.x, _size.y, false, Image.FORMAT_L8, _px)
