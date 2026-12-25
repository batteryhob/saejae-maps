extends Node3D
## Stream ribbons and waterfalls, solved from `data.water` and the ground.
##
## A ribbon marches out to its own shoreline, so pools fill their beds and narrow
## reaches stay narrow. Where a stream crosses a cliff foot it becomes a fall.
## Unshaded on purpose: water is the pale path through the valley, the part an
## ink painter leaves as bare paper.

const STEP := 3.0
const SPAN: Array[float] = [-1.0, -0.5, 0.0, 0.5, 1.0]
const CORE: Array[float] = [0.0, 0.75, 1.0, 0.75, 0.0]

# COLOR: r shore to midstream, g falling, b riffle. UV: metres across, downstream.
const WATER_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec3 shallow : source_color;
uniform vec3 deep : source_color;
uniform vec3 foam : source_color;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;

void fragment() {
	float core = COLOR.r;
	float drop = COLOR.g;
	float ripple = texture(grain, vec2(UV.x * 0.1, UV.y * 0.03 - TIME * 0.035)).r;
	float thread = texture(grain, vec2(UV.x * 0.4, UV.y * 0.03 - TIME * 0.5)).r;
	float rim = 1.0 - smoothstep(0.04, 0.2, core + (ripple - 0.5) * 0.3 + 0.04 * sin(TIME * 0.8 + UV.y * 0.5));
	float stroke = smoothstep(0.62, 0.66, ripple) * mix(0.3, 1.0, COLOR.b);
	float white = max(max(rim, stroke) * 0.6, drop * smoothstep(0.28, 0.58, thread));
	ALBEDO = mix(mix(shallow, deep, smoothstep(0.1, 0.9, core)), foam, white);
	ALPHA = mix(mix(0.5, 0.86, core), 0.95, max(drop * 0.8, white));
}
"""

## Every fall: {at, along, out: Vector2, foot, lip, width: float}. Dressing frames them.
var falls: Array[Dictionary] = []

var _terrain: Node3D
var _streams: Array = []
var _points := PackedVector3Array()
var _tones := PackedColorArray()
var _uvs := PackedVector2Array()
var _indices := PackedInt32Array()


func build(data: Dictionary, terrain: Node3D, grain: Texture2D) -> void:
	_terrain = terrain
	_streams = data.get("water", [])
	if _streams.is_empty():
		return
	# The authored fall wins. The second round reaches past the ends, for a stream
	# that stops at a wall and starts again above it.
	for reach: float in PackedFloat32Array([0.0, 10.0]):
		for item: Dictionary in _streams:
			_find_falls(_downstream(item), item.width, reach, data.get("cliffs", []))
	for item: Dictionary in _streams:
		_add_ribbon(_downstream(item), item.width)
	for fall: Dictionary in falls:
		_add_fall(fall)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_COLOR] = _tones
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_INDEX] = _indices
	var shape := ArrayMesh.new()
	shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var shader := Shader.new()
	shader.code = WATER_CODE
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.set_shader_parameter("shallow", Color(0.72, 0.84, 0.79))
	paint.set_shader_parameter("deep", Color(0.36, 0.58, 0.6))
	paint.set_shader_parameter("foam", Color(0.97, 0.97, 0.91))
	paint.set_shader_parameter("grain", grain)
	var node := MeshInstance3D.new()
	node.name = "Stream"
	node.mesh = shape
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _downstream(item: Dictionary) -> PackedVector3Array:
	var shared: PackedVector3Array = item.pts
	var pts: PackedVector3Array = shared.duplicate()
	if pts[0].y < pts[pts.size() - 1].y:
		pts.reverse()
	return pts


func _find_falls(pts: PackedVector3Array, width: float, reach: float, cliffs: Array) -> void:
	var last: int = pts.size() - 1
	var line := PackedVector2Array()
	for p: Vector3 in pts:
		line.append(_flat(p))
	line[0] += (line[0] - line[1]).normalized() * reach
	line[last] += (line[last] - line[last - 1]).normalized() * reach
	for cliff: Dictionary in cliffs:
		var foot: PackedVector3Array = cliff.foot
		var top: PackedFloat32Array = cliff.top
		for i: int in foot.size() - 1:
			var a: Vector2 = _flat(foot[i])
			var b: Vector2 = _flat(foot[i + 1])
			var along: Vector2 = (b - a).normalized()
			for j: int in last:
				# Overlap the wall's joints slightly, since a fall may land on one.
				var hit: Variant = Geometry2D.segment_intersects_segment(a - along * 0.05, b + along * 0.05, line[j], line[j + 1])
				if hit == null:
					continue
				var at: Vector2 = hit
				var t: float = clampf(a.distance_to(at) / maxf(a.distance_to(b), 0.01), 0.0, 1.0)
				var low: float = lerpf(foot[i].y, foot[i + 1].y, t)
				var lip: float = lerpf(top[i], top[i + 1], t)
				if lip - low < 3.0 or _near_fall(at, 6.0):
					continue
				falls.append({
					at = at, along = along, out = Vector2(-along.y, along.x),
					foot = low, lip = lip, width = minf(width, 5.0) * 0.9})


func _near_fall(at: Vector2, reach: float) -> bool:
	for fall: Dictionary in falls:
		var center: Vector2 = fall.at
		if center.distance_to(at) < reach:
			return true
	return false


func _add_ribbon(pts: PackedVector3Array, width: float) -> void:
	var half: float = width * 0.5
	var line: PackedVector3Array = _resample(pts, half)
	var travelled: float = 0.0
	var before: float = 0.0
	var was_covered: bool = false
	for i: int in line.size():
		var c: Vector2 = _flat(line[i])
		var ahead: Vector2 = _flat(line[mini(i + 1, line.size() - 1)]) - _flat(line[maxi(i - 1, 0)])
		var side: Vector2 = Vector2(-ahead.y, ahead.x).normalized()
		var y: float = _level(c, line[i].y)
		if i > 0:
			travelled += c.distance_to(_flat(line[i - 1]))
		var riffle: float = clampf((before - y) * 3.0, 0.0, 1.0) if i > 0 else 0.0
		var left: float = _shore(c, -side, y, half)
		var right: float = _shore(c, side, y, half)
		var here: int = _points.size()
		for k: int in 5:
			var across: float = SPAN[k] * (left if k < 2 else right)
			var at: Vector2 = c + side * across
			var surface: float = y
			if k == 0 or k == 4:
				# No bank to meet here: lie down on the ground instead of floating.
				surface = minf(y, _ground(at) + 0.04)
			_vertex(Vector3(at.x, surface, at.y), Color(CORE[k], 0.0, riffle), Vector2(across, travelled))
		var covered: bool = _inside_wider(c, y, width)
		if i > 0 and absf(before - y) < 1.6 and not (covered and was_covered):
			_strip(here - 5, here)
		before = y
		was_covered = covered


## Even steps along the line. A pool is shorter than it is wide, so its rounded
## ends are filled too, and the banks hide whatever overshoots.
func _resample(pts: PackedVector3Array, half: float) -> PackedVector3Array:
	var knots: PackedVector3Array = pts.duplicate()
	var last: int = pts.size() - 1
	if _flat(pts[0]).distance_to(_flat(pts[last])) < half * 3.0:
		var way: Vector3 = pts[last] - pts[0]
		way = Vector3(way.x, 0.0, way.z).normalized() * (half + 1.0)
		knots.insert(0, pts[0] - way)
		knots.append(pts[last] + way)
	var line := PackedVector3Array()
	for i: int in knots.size() - 1:
		var steps: int = maxi(1, ceili(knots[i].distance_to(knots[i + 1]) / STEP))
		for s: int in steps:
			line.append(knots[i].lerp(knots[i + 1], float(s) / float(steps)))
	line.append(knots[knots.size() - 1])
	return line


## True where a wider water at the same level already covers this spot, so two
## transparent sheets never lie on top of each other.
func _inside_wider(c: Vector2, y: float, width: float) -> bool:
	for body: Dictionary in _streams:
		var other: float = body.width
		if other <= width:
			continue
		var pts: PackedVector3Array = body.pts
		for i: int in pts.size() - 1:
			var a: Vector2 = _flat(pts[i])
			var b: Vector2 = _flat(pts[i + 1])
			var near: Vector2 = Geometry2D.get_closest_point_to_segment(c, a, b)
			var level: float = lerpf(pts[i].y, pts[i + 1].y, a.distance_to(near) / maxf(a.distance_to(b), 0.01))
			if near.distance_to(c) < other * 0.5 - 1.5 and absf(level - y) < 1.5:
				return true
	return false


## Surface height, kept within wading depth of the ground beside a fall, where the
## authored line may ramp straight through the wall.
func _level(c: Vector2, authored: float) -> float:
	var ground: float = _ground(c)
	if _near_fall(c, 16.0):
		return clampf(authored, ground + 0.12, ground + 0.55)
	return minf(authored, ground + 1.2)


func _shore(c: Vector2, side: Vector2, y: float, half: float) -> float:
	var d: float = half * 0.4
	while d < half + 5.0:
		if _ground(c + side * d) > y:
			return d + 0.4
		d += 0.8
	return half


## A sheet that shoots over the lip and hangs just clear of the rock, then an
## apron of foam on the pool.
func _add_fall(fall: Dictionary) -> void:
	var at: Vector2 = fall.at
	var along: Vector2 = fall.along
	var out: Vector2 = fall.out
	var foot: float = fall.foot
	var half: float = float(fall.width) * 0.5
	var start: int = _points.size()
	var crest := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
	var clear := PackedFloat32Array([0.2, 0.2, 0.2, 0.2, 0.2])
	# Two rows on the shelf above, nine in the air, two on the water below.
	for r: int in 13:
		for k: int in 5:
			var spread: float = 0.84 + 0.12 * sin(float(r) * 1.7 + float(k) * 2.1) + 0.012 * float(r)
			var base: Vector2 = at + along * SPAN[k] * half * spread
			var tone := Color(CORE[k], 1.0, 1.0)
			var spot: Vector2
			var y: float
			if r < 2:
				spot = base - out * (5.0 if r == 0 else 2.4)
				y = _ground(spot) + 0.14
				crest[k] = maxf(y, foot + 2.0)
				tone.g = 0.5 * float(r)
			elif r < 11:
				var t: float = float(r - 2) / 8.0
				y = lerpf(crest[k], foot + 0.3, t)
				while clear[k] < 6.0 and _ground(base + out * clear[k]) > y - 0.1:
					clear[k] += 0.3
				spot = base + out * (clear[k] + 0.2 + 0.7 * sqrt(t))
			else:
				spot = base + out * (clear[k] + (3.0 if r == 11 else 6.4))
				y = _ground(spot) + 0.56
				tone.g = 0.8 if r == 11 else 0.0
			_vertex(Vector3(spot.x, y, spot.y), tone, Vector2(SPAN[k] * half, 1.8 * float(r)))
		if r > 0:
			_strip(start + (r - 1) * 5, start + r * 5)


func _strip(from: int, to: int) -> void:
	for k: int in 4:
		_indices.append_array(PackedInt32Array([
			from + k, from + k + 1, to + k + 1, from + k, to + k + 1, to + k]))


func _vertex(at: Vector3, tone: Color, uv: Vector2) -> void:
	_points.append(at)
	_tones.append(tone)
	_uvs.append(uv)


func _ground(at: Vector2) -> float:
	return _terrain.height(at.x, at.y)


func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)
