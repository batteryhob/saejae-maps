extends RefCounted
## Flat-shaded, vertex-coloured shapes gathered into one mesh, so a marker costs one draw call.
## Tops lean to paper and undersides to ink, as in the kit. Glowing shapes keep their own colour.

const Kit := preload("res://stage/kit.gd")

const STONE_RINGS := 5

var _glows := false
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()


func _init(glows := false) -> void:
	_glows = glows


## Skin around `spine` with a radius and colour per point. The last colour covers any missing ones.
func tube(spine: PackedVector3Array, radii: PackedFloat32Array, colors: PackedColorArray, sides := 7) -> void:
	var last := spine.size() - 1
	var below := PackedVector3Array()
	for i: int in spine.size():
		var along := (spine[mini(i + 1, last)] - spine[maxi(i - 1, 0)]).normalized()
		var side := along.cross(Vector3.BACK if absf(along.z) < 0.9 else Vector3.RIGHT).normalized()
		var front := side.cross(along)
		var ring := PackedVector3Array()
		for k: int in sides:
			var a := TAU * k / sides
			ring.append(spine[i] + (side * cos(a) + front * sin(a)) * radii[i])
		if i > 0:
			_band(below, ring, colors[mini(i - 1, colors.size() - 1)], colors[mini(i, colors.size() - 1)])
		below = ring


## Straight bar with closed ends.
func rod(from: Vector3, to: Vector3, radius: float, color: Color, sides := 6) -> void:
	tube(PackedVector3Array([from, from.lerp(to, 0.01), from.lerp(to, 0.99), to]),
			PackedFloat32Array([0.0, radius, radius, 0.0]), PackedColorArray([color]), sides)


## Pebble centred on `at`; `size` holds its three radii.
func stone(at: Vector3, size: Vector3, color: Color, sides := 8) -> void:
	var below := PackedVector3Array()
	for i: int in STONE_RINGS + 1:
		var pitch := PI * i / STONE_RINGS - PI * 0.5
		var ring := PackedVector3Array()
		for k: int in sides:
			var a := TAU * k / sides
			ring.append(at + Vector3(cos(a) * cos(pitch), sin(pitch), sin(a) * cos(pitch)) * size)
		if i > 0:
			_band(below, ring, color, color)
		below = ring


func box(xf: Transform3D, size: Vector3, color: Color) -> void:
	for axis: int in 3:
		for way: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = way
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := n.cross(u)
			var p := PackedVector3Array()
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				p.append(xf * ((n + u * corner.x + v * corner.y) * size * 0.5))
			_face(p[0], p[2], p[1], color, color, color)
			_face(p[0], p[3], p[2], color, color, color)


func build() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _band(low: PackedVector3Array, high: PackedVector3Array, from: Color, to: Color) -> void:
	for k: int in low.size():
		var next := (k + 1) % low.size()
		_face(low[k], low[next], high[k], from, from, to)
		_face(low[next], high[next], high[k], from, to, to)


## Corners run clockwise seen from outside.
func _face(a: Vector3, b: Vector3, c: Vector3, at_a: Color, at_b: Color, at_c: Color) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	_vertices.append_array(PackedVector3Array([a, b, c]))
	_normals.append_array(PackedVector3Array([n, n, n]))
	for color: Color in [at_a, at_b, at_c]:
		if not _glows:
			color = color.lerp(Kit.PAPER, 0.24 * n.y) if n.y > 0.0 else color.lerp(Kit.INK, -0.4 * n.y)
		_colors.append(color.srgb_to_linear())  # Compatibility reads vertex colours as linear
