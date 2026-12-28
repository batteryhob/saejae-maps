extends RefCounted
## One tile grid for the D ledger and the five seasonal meadows.
const SIZE := 10
const MARGIN := 0.6

# Keep each axis independently while steering along the edge. For a 5x5
# meadow the nearest incoming edge is 2*SIZE - MARGIN = 19.4 m, beyond
# the 19 m fade. A teleport still goes straight to its destination.
static func center(point: Vector2, previous: Vector2i) -> Vector2i:
	var cell := Vector2i((point / SIZE).floor())
	var offset := point - (Vector2(previous) + Vector2(0.5, 0.5)) * SIZE
	if absf(offset.x) < SIZE * 0.5 + MARGIN:
		cell.x = previous.x
	if absf(offset.y) < SIZE * 0.5 + MARGIN:
		cell.y = previous.y
	return cell
