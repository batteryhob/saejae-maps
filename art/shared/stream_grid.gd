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

# How far to walk along one axis before center() steps to that side.
static func gap(point: Vector2, focus: Vector2i, axis: int, side: int) -> float:
	return SIZE * 0.5 + MARGIN - (point[axis] - (focus[axis] + 0.5) * SIZE) * side

# Only stones, meadow and scatter use the original 10 m tile rings.
static func surface_lod(id: Vector2i, focus: Vector2i) -> int:
	var d2 := (id - focus).length_squared()
	return 0 if d2 <= 2 else (1 if d2 <= 9 else 2)

# Stable per-root offsets avoid a whole avenue changing on a cell boundary.
# Switch from the actor's footprint so looking around in place cannot
# change detail. LOD1's outer edge (52 m) stays inside streamed ownership:
# 104.1 - sqrt(2) * (25 + 10.6) = 53.75 m at the nearest possible edge.
const TREE_NEAR := 28.
const TREE_MID := 44.
const STAGGER := 4.
const RETREAT := 4.
const STEP := .5

static func tree_lod(foot: Vector2, point: Vector2, previous: int = 2) -> int:
	var offset := float(hash(foot) & 1023) * (STAGGER / 1023.)
	var near_limit := TREE_NEAR + offset + (RETREAT if previous == 0 else 0.)
	var mid_limit := TREE_MID + offset + (RETREAT if previous <= 1 else 0.)
	var d2 := foot.distance_squared_to(point)
	if d2 <= near_limit * near_limit:
		return 0
	return 1 if d2 <= mid_limit * mid_limit else 2

var cells := {}
var _levels := {}
var _sample := Vector2.INF
var _center := Vector2i.MAX

# Mesh registration, root correction and material choice stay with the
# season renderer. Rebuild only tree batches that actually changed tier.
func stream_trees(point: Vector2, focus: Vector2i, stands: Dictionary, host: Node3D, submit: Callable):
	var travel := _sample.distance_squared_to(point)
	if focus == _center and travel < STEP * STEP:
		return
	if focus != _center:
		for id: Vector2i in cells.keys():
			if stream_cell(id, focus):
				continue
			cells[id].free()
			cells.erase(id)
			_levels.erase(id)
		for z in range(-TREE_WINDOW, TREE_WINDOW + 1):
			for x in range(-TREE_WINDOW, TREE_WINDOW + 1):
				var id := focus + Vector2i(x,z)
				if stands.has(id) and stream_cell(id, focus) and not _levels.has(id):
					_levels[id] = PackedByteArray()
		_center = focus
	_sample = point
	for id in _levels:
		var old: PackedByteArray = _levels[id]
		var levels := PackedByteArray()
		var rows: Dictionary = stands[id]
		for group: Array in rows.values():
			for t: Transform3D in group:
				var prior := 2 if travel > SIZE * SIZE or old.is_empty() else int(old[levels.size()])
				levels.append(tree_lod(Vector2(t.origin.x,t.origin.z),point,prior))
		if levels == old:
			continue
		_levels[id] = levels
		var tables := {}
		var i := 0
		for key: String in rows:
			for t: Transform3D in rows[key]:
				var model := "%s_%d_%s" % [key.get_slice("_",0),levels[i],key.get_slice("_",2)]
				if not tables.has(model):tables[model] = []
				tables[model].append(t)
				i += 1
		if cells.has(id):cells[id].free()
		var batch := Node3D.new()
		batch.set_meta(&"lod",levels)
		cells[id] = batch
		host.add_child(batch)
		submit.call(batch,tables)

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
