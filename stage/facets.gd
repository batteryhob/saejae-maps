extends RefCounted
## Flat-shaded, vertex-coloured mesh builder for the dressing files.
## Solids are star-shaped around their own middle, so callers never think about
## winding: every face is turned to point away from it.

const Kit = preload("res://stage/kit.gd")

var rng := RandomNumberGenerator.new()
var verts := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()


func _init(seed_value: int = 0) -> void:
	rng.seed = seed_value


## One face turned away from `inside`. Tone wavers a little, like uneven ink.
func face(a: Vector3, b: Vector3, c: Vector3, inside: Vector3, color: Color) -> void:
	var n: Vector3 = (c - a).cross(b - a)
	if n.length_squared() < 0.0000001:
		return
	n = n.normalized()
	var second: Vector3 = b
	var third: Vector3 = c
	if n.dot((a + b + c) / 3.0 - inside) < 0.0:
		n = -n
		second = c
		third = b
	var tone: Color = color * rng.randf_range(0.95, 1.04)
	tone.a = 1.0
	verts.append_array(PackedVector3Array([a, second, third]))
	normals.append_array(PackedVector3Array([n, n, n]))
	colors.append_array(PackedColorArray([tone, tone, tone]))


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, inside: Vector3, color: Color) -> void:
	face(a, b, c, inside, color)
	face(a, c, d, inside, color)


## Skin between matching rings, bottom to top, closed at both ends.
func loft(rings: Array, low: Color, high: Color) -> void:
	var last: int = rings.size() - 1
	for i: int in last:
		var lower: PackedVector3Array = rings[i]
		var upper: PackedVector3Array = rings[i + 1]
		var inside: Vector3 = (_middle(lower) + _middle(upper)) * 0.5
		var color: Color = low.lerp(high, (float(i) + 0.5) / float(last))
		var count: int = lower.size()
		for j: int in count:
			var k: int = (j + 1) % count
			quad(lower[j], lower[k], upper[k], upper[j], inside, color)
	var floor_ring: PackedVector3Array = rings[0]
	var above_floor: PackedVector3Array = rings[1]
	var under_roof: PackedVector3Array = rings[last - 1]
	var roof_ring: PackedVector3Array = rings[last]
	_cap(floor_ring, _middle(above_floor), low)
	_cap(roof_ring, _middle(under_roof), high)


## Bedded crag standing on `base`: flat strata, notched, leaning one way.
func boulder(base: Vector3, size: Vector3, low: Color, high: Color, sides: int = 7) -> void:
	_turned(base, size, PackedVector2Array([
		Vector2(0.0, 1.0), Vector2(0.3, 1.04), Vector2(0.35, 0.92),
		Vector2(0.7, 0.88), Vector2(0.76, 0.72), Vector2(1.0, 0.46)]), low, high, sides, 0.12)


## The same stone with the strata left out, for the far distance.
func lump(base: Vector3, size: Vector3, low: Color, high: Color) -> void:
	_turned(base, size, PackedVector2Array([Vector2(0.0, 1.04), Vector2(0.62, 0.86), Vector2(1.0, 0.5)]), low, high, 5, 0.05)


## Flattened cloud of foliage centred on `center`.
func puff(center: Vector3, size: Vector3, low: Color, high: Color, sides: int = 6) -> void:
	_turned(center + Vector3.DOWN * size.y * 0.5, size,
		PackedVector2Array([Vector2(0.0, 0.42), Vector2(0.38, 1.0), Vector2(1.0, 0.4)]), low, high, sides, 0.0)


## Limb through `points`, one radius per point.
func tube(points: PackedVector3Array, radii: PackedFloat32Array, color: Color, sides: int = 5) -> void:
	var rings: Array = []
	for i: int in points.size():
		var ahead: Vector3 = points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
		var axis: Vector3 = ahead.normalized()
		var side: Vector3 = axis.cross(Vector3.FORWARD if absf(axis.y) > 0.7 else Vector3.UP).normalized()
		var other: Vector3 = axis.cross(side)
		var loop := PackedVector3Array()
		for j: int in sides:
			var angle: float = TAU * float(j) / float(sides)
			loop.append(points[i] + (side * cos(angle) + other * sin(angle)) * radii[i])
		rings.append(loop)
	loft(rings, color, color)


## Tapered block. `xf` places its bottom centre, `taper` narrows the top.
func block(xf: Transform3D, size: Vector3, low: Color, high: Color, taper: float = 0.92) -> void:
	var rings: Array = []
	for step: Vector2 in PackedVector2Array([Vector2(0.0, 1.0), Vector2(1.0, taper)]):
		var x: float = size.x * 0.5 * step.y
		var z: float = size.z * 0.5 * step.y
		var y: float = size.y * step.x
		rings.append(PackedVector3Array([
			xf * Vector3(-x, y, -z), xf * Vector3(x, y, -z), xf * Vector3(x, y, z), xf * Vector3(-x, y, z)]))
	loft(rings, low, high)


## Grass blade, dark at the root. Needs a double-sided material.
func blade(root: Vector3, half: Vector3, tip: Vector3, low: Color, high: Color) -> void:
	verts.append_array(PackedVector3Array([root - half, tip, root + half]))
	normals.append_array(PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP]))
	colors.append_array(PackedColorArray([low, high, low]))


## Commits in the kit's convention: linear vertex colour and, when `washed`, tops
## bleached toward paper and undersides sunk toward ink.
func mesh(washed: bool = true) -> ArrayMesh:
	var tones := PackedColorArray()
	for i: int in colors.size():
		var tone: Color = colors[i]
		var up: float = normals[i].y
		if washed:
			tone = tone.lerp(Kit.PAPER, 0.24 * up) if up > 0.0 else tone.lerp(Kit.INK, -0.4 * up)
		tones.append(tone.srgb_to_linear())
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = tones
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## Lathe with one irregular outline. `profile` is (height, radius) from 0 to 1.
func _turned(base: Vector3, size: Vector3, profile: PackedVector2Array, low: Color, high: Color, sides: int, tilt: float) -> void:
	var turn: float = rng.randf() * TAU
	var lean := Vector3(rng.randf_range(-tilt, tilt) * size.x, 0.0, rng.randf_range(-tilt, tilt) * size.z)
	var outline := PackedFloat32Array()
	for j: int in sides:
		outline.append(rng.randf_range(0.85, 1.12))
	var rings: Array = []
	for bed: Vector2 in profile:
		var loop := PackedVector3Array()
		for j: int in sides:
			var angle: float = turn + TAU * float(j) / float(sides)
			var reach: float = bed.y * outline[j] * rng.randf_range(0.96, 1.04) * 0.5
			var lift: float = size.y * (bed.x + rng.randf_range(-0.03, 0.03))
			loop.append(base + lean * bed.x + Vector3(cos(angle) * size.x * reach, lift, sin(angle) * size.z * reach))
		rings.append(loop)
	loft(rings, low, high)


func _cap(loop: PackedVector3Array, inside: Vector3, color: Color) -> void:
	var middle: Vector3 = _middle(loop)
	for j: int in loop.size():
		face(middle, loop[j], loop[(j + 1) % loop.size()], inside, color)


func _middle(loop: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for p: Vector3 in loop:
		sum += p
	return sum / float(loop.size())
