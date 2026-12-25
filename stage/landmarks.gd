extends RefCounted
## Hand-composed shapes the kit does not carry: landmarks, farmyard pieces, light
## foliage, and the far-distance stand-ins. Origin on the ground, +Z is the front,
## metres, kit palette.

const Kit = preload("res://stage/kit.gd")
const Facets = preload("res://stage/facets.gd")

const LEAF_LOW := Color(0.38, 0.47, 0.31)
const LEAF_HIGH := Color(0.62, 0.66, 0.41)

## Needle layers of the kit pine at rest, as x, y, z, radius.
const PADS: Array[Vector4] = [
	Vector4(2.4, 3.9, -0.4, 1.05), Vector4(-1.3, 4.5, 0.35, 1.25), Vector4(0.5, 5.5, -1.8, 1.0),
	Vector4(1.25, 6.15, 1.4, 1.1), Vector4(-0.7, 6.85, -0.6, 0.95), Vector4(0.7, 7.45, 0.05, 1.42),
]


# --- Landmarks -------------------------------------------------------------

## Prayer grotto. Two jambs carry one capstone over a dark mouth, so it reads as a
## doorway from across the valley. `glow` holds the unshaded candlelight.
static func grotto(stone: Facets, glow: Facets) -> void:
	_crag(stone, Vector3(0.4, -1.4, -7.8), Vector3(10.0, 7.6, 6.6), 9)
	_crag(stone, Vector3(-3.1, -0.9, -2.6), Vector3(3.0, 4.7, 3.7))
	_crag(stone, Vector3(3.2, -0.9, -2.8), Vector3(3.3, 4.2, 3.7))
	_crag(stone, Vector3(0.1, 2.6, -2.7), Vector3(7.8, 2.4, 4.2), 8)
	_crag(stone, Vector3(-5.5, -0.6, -1.9), Vector3(2.4, 2.0, 2.1))
	_crag(stone, Vector3(5.6, -0.6, -2.3), Vector3(1.9, 1.4, 1.8))
	stone.block(_stand(0.0, -0.6, -4.1), Vector3(4.2, 3.7, 1.4), Kit.INK, Kit.INK, 1.0)
	stone.block(_stand(0.0, -0.3, -2.95), Vector3(2.3, 0.8, 0.6), Kit.SHADE, Kit.STONE)
	# Banded glow, brightest at the shelf.
	_disc(glow, Vector3(0.0, 0.62, -3.34), 1.75, Color(0.27, 0.21, 0.2))
	_disc(glow, Vector3(0.0, 0.62, -3.29), 1.15, Color(0.55, 0.34, 0.2))
	_disc(glow, Vector3(0.0, 0.62, -3.24), 0.6, Color(0.9, 0.63, 0.32))
	for i: int in 5:
		var at := Vector3(-0.8 + 0.4 * i, 0.5, -2.95 + 0.07 * (i % 2))
		var tall: float = 0.16 + 0.06 * float((i * 3) % 4)
		stone.block(Transform3D(Basis.IDENTITY, at), Vector3(0.08, tall, 0.08), Kit.PAPER, Kit.PAPER)
		glow.puff(at + Vector3(0.0, tall + 0.09, 0.0), Vector3(0.1, 0.2, 0.1), Kit.GOLD, Kit.SPARK, 4)
	rope(stone, Vector3(-2.2, 2.75, -0.35), Vector3(2.3, 2.7, -0.4), 0.4, 0.06, 5)


## First tier of the stone stack. Its top is the contract's (0, 0.5, 2).
static func plinth(stone: Facets) -> void:
	stone.block(_stand(0.0, -0.6, 2.0), Vector3(2.4, 0.9, 2.0), Kit.SHADE, Kit.STONE, 0.96)
	stone.block(_stand(0.0, 0.3, 2.0), Vector3(1.8, 0.2, 1.4), Kit.STONE, Kit.STONE, 0.94)


## The mountain lord's door. The capstone carries two ears, and three claw strokes
## cross the closed seam: a tiger's head without drawing one.
static func gate(stone: Facets) -> void:
	_crag(stone, Vector3(-6.7, -2.6, -2.4), Vector3(7.2, 16.6, 7.0), 8)
	_crag(stone, Vector3(6.9, -2.6, -2.8), Vector3(7.6, 15.2, 7.2), 8)
	_crag(stone, Vector3(0.2, 8.8, -2.6), Vector3(19.5, 5.8, 7.6), 9)
	_crag(stone, Vector3(-5.9, 12.6, -2.6), Vector3(4.6, 5.2, 3.4), 6)
	_crag(stone, Vector3(6.2, 12.4, -2.8), Vector3(4.8, 5.0, 3.4), 6)
	_crag(stone, Vector3(-11.4, -2.0, -0.6), Vector3(5.0, 5.4, 4.4))
	_crag(stone, Vector3(11.8, -2.0, -1.2), Vector3(4.4, 4.4, 4.2))
	stone.block(_stand(0.0, -1.5, -3.6), Vector3(8.0, 11.5, 1.0), Kit.INK, Kit.INK, 1.0)
	for side: float in PackedFloat32Array([-1.0, 1.0]):
		stone.block(_stand(side * 1.9, -1.2, -2.7), Vector3(3.66, 10.8, 1.1), Kit.SHADE.lerp(Kit.INK, 0.45), Kit.SHADE.lerp(Kit.INK, 0.15), 0.99)
	for i: int in 3:
		var from := Vector3(-1.9 + 1.15 * i, 6.9 - 0.35 * i, -2.1)
		var to: Vector3 = from + Vector3(1.5, -3.6, 0.0)
		var thick: Vector3 = from.lerp(to, 0.4)
		var half: Vector3 = (to - from).normalized().cross(Vector3.BACK) * 0.21
		stone.quad(from, thick + half, to, thick - half, thick + Vector3.FORWARD, Kit.INK)
	rope(stone, Vector3(-3.7, 8.3, 0.7), Vector3(3.8, 8.1, 0.6), 1.3, 0.17, 7)


## Twin crags on the summit. Paired ears make the peak its own signpost.
static func crown(stone: Facets) -> void:
	_crag(stone, Vector3(-15.0, -6.0, 0.0), Vector3(14.0, 21.0, 11.0), 8)
	_crag(stone, Vector3(16.0, -6.0, 1.5), Vector3(15.0, 19.5, 11.0), 8)
	_crag(stone, Vector3(0.5, -6.0, -2.0), Vector3(24.0, 10.4, 13.0), 9)
	_crag(stone, Vector3(-25.0, -7.0, 3.0), Vector3(11.0, 11.0, 9.0))
	_crag(stone, Vector3(26.0, -7.0, 3.0), Vector3(10.0, 10.0, 9.0))


## Straw rope hung between two rocks, with paper and one cinnabar strip.
static func rope(shape: Facets, a: Vector3, b: Vector3, sag: float, thick: float, strips: int) -> void:
	var line := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i: int in 9:
		var t: float = float(i) / 8.0
		line.append(a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t))
		radii.append(thick * (1.0 + 0.25 * float(i % 2)))
	shape.tube(line, radii, Kit.STRAW, 5)
	for i: int in strips:
		var t: float = (float(i) + 1.0) / (float(strips) + 1.0)
		var top: Vector3 = a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t) + Vector3(0.0, 0.0, thick)
		var wide := Vector3(thick * 1.3, 0.0, 0.0)
		var drop := Vector3(thick * 0.4, -thick * 7.5, thick)
		var color: Color = Kit.CINNABAR if i == strips >> 1 else Kit.PAPER
		shape.quad(top - wide, top + wide, top + wide + drop, top - wide + drop, top + Vector3.FORWARD, color)


# --- Farmyard --------------------------------------------------------------

## Village guardian pole with a wooden bird, marking where the yard becomes trail.
static func guardian(shape: Facets, tall: float) -> void:
	shape.tube(PackedVector3Array([Vector3(0.0, -0.4, 0.0), Vector3(0.07, tall * 0.5, 0.03), Vector3(0.0, tall, 0.0)]),
		PackedFloat32Array([0.085, 0.07, 0.05]), Kit.WOOD)
	shape.tube(PackedVector3Array([Vector3(0.0, tall * 0.8, 0.0), Vector3(0.0, tall * 0.8 + 0.22, 0.0)]),
		PackedFloat32Array([0.1, 0.1]), Kit.CINNABAR)
	shape.tube(PackedVector3Array([
		Vector3(0.0, tall + 0.02, -0.42), Vector3(0.0, tall + 0.08, -0.12), Vector3(0.0, tall + 0.12, 0.16),
		Vector3(0.0, tall + 0.34, 0.3), Vector3(0.0, tall + 0.36, 0.52)]),
		PackedFloat32Array([0.03, 0.14, 0.12, 0.07, 0.02]), Kit.WOOD)


## Seven onggi jars on a low stone terrace, tall ones behind.
static func jar_terrace(shape: Facets) -> void:
	shape.block(_stand(0.0, -0.4, 0.0), Vector3(3.4, 0.75, 2.4), Kit.SHADE, Kit.STONE)
	for i: int in 3:
		_jar(shape, Vector3(-1.1 + 1.05 * i, 0.34, -0.5), 1.0 - 0.09 * i)
	for i: int in 4:
		_jar(shape, Vector3(-1.2 + 0.78 * i, 0.34, 0.55), 0.48 + 0.12 * float(i % 2))


## Split logs stacked under the eaves, cut ends to the front.
static func firewood(shape: Facets) -> void:
	for row: int in 4:
		for i: int in 8 - row % 2:
			var x: float = -1.0 + 0.27 * i + 0.13 * float(row % 2)
			var y: float = 0.13 + 0.235 * row
			var end: float = 0.32 + 0.05 * sin(i * 2.3 + row)
			shape.tube(PackedVector3Array([Vector3(x, y, -0.3), Vector3(x, y, end)]),
				PackedFloat32Array([0.12, 0.13]), Kit.STRAW.lerp(Kit.WOOD, 0.35 + 0.2 * float((i + row) % 3)))


# --- Foliage ---------------------------------------------------------------

## Rounder, warmer tree for the folds and banks, so pine ridges stand apart.
static func broadleaf(seed_value: int) -> Facets:
	var shape := Facets.new(seed_value)
	var lean: float = shape.rng.randf_range(-0.5, 0.5)
	var fork := Vector3(lean, 2.7, 0.2)
	shape.tube(PackedVector3Array([Vector3(0.0, -0.3, 0.0), Vector3(lean * 0.3, 1.4, 0.0), fork]),
		PackedFloat32Array([0.26, 0.19, 0.15]), Kit.WOOD)
	for i: int in 3:
		var angle: float = TAU * float(i) / 3.0 + lean
		var tip: Vector3 = fork + Vector3(cos(angle) * 1.4, 1.5 + 0.4 * i, sin(angle) * 1.4)
		shape.tube(PackedVector3Array([fork, tip]), PackedFloat32Array([0.12, 0.05]), Kit.WOOD, 4)
		shape.puff(tip, Vector3(3.5, 2.3, 3.3), LEAF_LOW, LEAF_HIGH)
		shape.puff(tip + Vector3(cos(angle + 1.0) * 1.1, -0.45, sin(angle + 1.0) * 1.1), Vector3(2.1, 1.5, 2.0), LEAF_LOW, LEAF_HIGH, 5)
	shape.puff(fork + Vector3(0.0, 3.1, 0.0), Vector3(3.2, 2.2, 3.0), LEAF_LOW, LEAF_HIGH)
	return shape


static func shrub(seed_value: int) -> Facets:
	var shape := Facets.new(seed_value)
	for i: int in 3:
		var angle: float = TAU * float(i) / 3.0 + shape.rng.randf()
		var wide: float = shape.rng.randf_range(0.9, 1.3)
		shape.puff(Vector3(cos(angle) * 0.45, 0.32 + 0.12 * i, sin(angle) * 0.4), Vector3(wide, 0.75, wide), Kit.MOSS, LEAF_HIGH, 5)
	return shape


static func tuft(seed_value: int) -> Facets:
	var shape := Facets.new(seed_value)
	for i: int in 7:
		var out: Vector3 = _spoke(i, 7, shape.rng.randf() * 0.6)
		var root: Vector3 = out * shape.rng.randf_range(0.03, 0.14)
		var tip: Vector3 = root + out * shape.rng.randf_range(0.08, 0.26) + Vector3.UP * shape.rng.randf_range(0.28, 0.52)
		shape.blade(root, out.cross(Vector3.UP) * 0.045, tip, Kit.MOSS, LEAF_HIGH.lerp(Kit.STRAW, shape.rng.randf() * 0.6))
	return shape


# --- Far distance ----------------------------------------------------------

## Kit pine at a seventh of its triangles: same limbs, one flat pad for each.
static func distant_pine() -> Facets:
	var shape := Facets.new(4)
	shape.tube(PackedVector3Array([Vector3(0.0, -0.3, 0.0), Vector3(0.46, 2.0, 0.1), Vector3(1.0, 4.2, -0.1), Vector3(0.7, 7.2, 0.0)]),
		PackedFloat32Array([0.32, 0.24, 0.17, 0.06]), Kit.WOOD, 3)
	for pad: Vector4 in PADS:
		var tone: Color = Kit.MOSS.lerp(Kit.CELADON, pad.y / 11.0)
		shape.puff(Vector3(pad.x, pad.y, pad.z), Vector3(2.9, 0.85, 2.4) * pad.w, tone, tone, 5)
	return shape


static func distant_broadleaf() -> Facets:
	var shape := Facets.new(9)
	shape.puff(Vector3(0.7, 4.1, 0.3), Vector3(4.8, 3.0, 4.4), LEAF_LOW, LEAF_HIGH, 5)
	shape.puff(Vector3(-0.8, 5.0, -0.4), Vector3(4.0, 3.2, 3.9), LEAF_LOW, LEAF_HIGH, 5)
	return shape


static func distant_rock() -> Facets:
	var shape := Facets.new(3)
	shape.lump(Vector3(-0.35, 0.0, -0.3), Vector3(2.6, 3.0, 2.2), Kit.STONE, Kit.STONE)
	shape.lump(Vector3(0.95, 0.0, -0.05), Vector3(2.0, 2.05, 2.1), Kit.STONE, Kit.STONE)
	shape.lump(Vector3(-1.2, 0.0, 0.4), Vector3(1.6, 1.4, 1.8), Kit.STONE, Kit.STONE)
	return shape


## Kit reed as single triangles: straw blades with a few pale plumes.
static func distant_reed() -> Facets:
	var shape := Facets.new(2)
	for i: int in 10:
		var out: Vector3 = _spoke(i, 10, shape.rng.randf() * 0.5)
		var plumed: bool = i % 3 == 0
		var tall: float = 1.0 if plumed else shape.rng.randf_range(0.55, 0.8)
		var tip: Vector3 = out * shape.rng.randf_range(0.2, 0.42) + Vector3.UP * tall
		shape.blade(out * 0.08, out.cross(Vector3.UP) * 0.05, tip, Kit.MOSS.lerp(Kit.STRAW, 0.4), Kit.STRAW)
		if plumed:
			shape.blade(tip * 0.66, out.cross(Vector3.UP) * 0.07, tip, Kit.PAPER, Kit.PAPER)
	return shape


# --- Parts -----------------------------------------------------------------

static func _crag(shape: Facets, base: Vector3, size: Vector3, sides: int = 7) -> void:
	shape.boulder(base, size, Kit.SHADE, Kit.STONE, sides)


static func _stand(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


static func _spoke(i: int, count: int, drift: float) -> Vector3:
	var angle: float = TAU * float(i) / float(count) + drift
	return Vector3(cos(angle), 0.0, sin(angle))


static func _jar(shape: Facets, at: Vector3, tall: float) -> void:
	var rings: Array = []
	for step: Vector2 in PackedVector2Array([
			Vector2(0.0, 0.25), Vector2(0.45, 0.43), Vector2(0.72, 0.4), Vector2(0.86, 0.27),
			Vector2(0.88, 0.32), Vector2(0.97, 0.28), Vector2(1.0, 0.08)]):
		var loop := PackedVector3Array()
		for j: int in 8:
			var angle: float = TAU * float(j) / 8.0
			loop.append(at + Vector3(cos(angle) * step.y, step.x, sin(angle) * step.y) * tall)
		rings.append(loop)
	var glaze: Color = Kit.INK.lerp(Kit.CINNABAR, 0.28)
	shape.loft(rings, glaze, glaze.lightened(0.12))


static func _disc(shape: Facets, middle: Vector3, reach: float, color: Color) -> void:
	for i: int in 12:
		var a: float = TAU * float(i) / 12.0
		var b: float = TAU * float(i + 1) / 12.0
		shape.face(middle, middle + Vector3(cos(a), sin(a) * 0.9, 0.0) * reach,
			middle + Vector3(cos(b), sin(b) * 0.9, 0.0) * reach, middle + Vector3.FORWARD, color)
