extends RefCounted
## One world grid for all six forests and meadows.
const SIZE := 10
const MARGIN := 0.6
const BLOCK := 5
const NEAR_BLOCK := 10.41
const FAR_BLOCK := 39.0
const TREE_WINDOW := 13
const NEAR_SAMPLES := 1102
const MID_SAMPLES := 216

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

# Quantise only once, in the same hysteretic cell used by the grass.
# The nearest nine cells have the full model. The remainder of the
# three-cell radius uses the middle mesh, with the same root and variant.
static func tree_lod(id: Vector2i, focus: Vector2i) -> int:
	var d2 := (id - focus).length_squared()
	return 0 if d2 <= 2 else (1 if d2 <= 9 else 2)

# A 5x5 block belongs either to streamed cells or to one distant batch.
# The distance is measured from the block centre, including negative cells.
static func tree_block(id: Vector2i) -> Vector2i:
	return Vector2i((Vector2(id) / BLOCK).floor())

static func block_distance(block: Vector2i, focus: Vector2i) -> float:
	return (Vector2(block * BLOCK - focus) + Vector2.ONE * (BLOCK * .5)).length()

static func show_block(block: Vector2i, focus: Vector2i) -> bool:
	var d := block_distance(block, focus)
	return d > NEAR_BLOCK and d < FAR_BLOCK

static func stream_cell(id: Vector2i, focus: Vector2i) -> bool:
	return block_distance(tree_block(id), focus) <= NEAR_BLOCK

# Scale D's prefix with the local sample budget, never by the number of
# surviving tufts. The same random trials then occur in both tile passes.
static func meadow_prefix(samples: int) -> int:
	return roundi(float(samples * MID_SAMPLES) / NEAR_SAMPLES)

# Distance limits travel with the root. The inset staggers neighbouring
# clumps, with 40 cm left for the first frame across a tile boundary.
static func meadow_range(foot: Vector2, radius: int) -> Color:
	var local := foot.posmod(float(SIZE))
	var inset := minf(minf(local.x,local.y), SIZE-maxf(local.x,local.y))
	var end := radius * SIZE - MARGIN + inset - .40
	return Color(end-3.20,end,0.,1.)
