extends Node3D
## Light, sky, paper grade, and everything beyond the playable terrain.
##
## Depth is painted in steps that each turn lighter and warmer: terrain haze, a
## wooded skirt, four paper-cut ridge bands, mist, then parchment sky. The bands
## are unshaded colour, so distance reads the same whichever way the sun falls.
## Nothing here collides. The farthest band needs camera far >= 3000.

# Compatibility adds shadowed sunlight over the ambient pass in sRGB, so the two
# stack brighter than their sum. Tune them together.
const SUN_ENERGY := 0.62
const AMBIENT_ENERGY := 0.5
const FILL_ENERGY := 0.14
## South-west afternoon sun: rakes the south and west walls so ledges throw shadows.
const SUN_ANGLES := Vector3(-38.0, -50.0, 0.0)

const PARCHMENT := Color(0.95, 0.91, 0.81)
const HAZE := Color(0.67, 0.78, 0.78)

## Near to far. Heights are metres, `folds` sets how many summits fit the circle.
const BANDS: Array[Dictionary] = [
	{radius = 1040.0, low = 60.0, high = 146.0, folds = 3.1, crest = Color(0.36, 0.50, 0.49), foot = Color(0.64, 0.76, 0.74)},
	{radius = 1420.0, low = 128.0, high = 250.0, folds = 2.5, crest = Color(0.46, 0.61, 0.62), foot = Color(0.74, 0.83, 0.80)},
	{radius = 1900.0, low = 225.0, high = 385.0, folds = 2.0, crest = Color(0.58, 0.71, 0.73), foot = Color(0.83, 0.87, 0.82)},
	{radius = 2460.0, low = 350.0, high = 550.0, folds = 1.6, crest = Color(0.71, 0.80, 0.80), foot = Color(0.90, 0.89, 0.81)},
]
const BAND_STEPS := 960

## Distances of the skirt's rings beyond the terrain edge.
const SKIRT: Array[float] = [-3.0, 30.0, 80.0, 160.0, 280.0, 440.0, 640.0]

const SKY_CODE := "
shader_type sky;

uniform vec3 horizon : source_color;
uniform vec3 middle : source_color;
uniform vec3 zenith : source_color;
uniform vec3 cloud : source_color;
uniform sampler2D grain : repeat_enable, filter_linear;

void sky() {
	float up = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 col = mix(horizon, middle, smoothstep(0.02, 0.26, up));
	col = mix(col, zenith, smoothstep(0.2, 0.8, up));
	// Dry-brush cloud: long strokes, kept to one belt so the zenith stays bare.
	float turn = atan(EYEDIR.x, -EYEDIR.z) / TAU;
	float broad = textureLod(grain, vec2(turn * 3.0, up * 2.6), 0.0).r;
	float fine = textureLod(grain, vec2(turn * 8.0, up * 9.0 + 0.37), 0.0).r;
	float belt = smoothstep(0.08, 0.2, up) * (1.0 - smoothstep(0.32, 0.62, up));
	col = mix(col, cloud, smoothstep(0.54, 0.76, broad * 0.68 + fine * 0.32) * belt * 0.6);
	COLOR = col;
}
"

const MIST_CODE := "
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color;
uniform sampler2D grain : repeat_enable, filter_linear;

void fragment() {
	float drift = TIME * 0.0018;
	float n = texture(grain, vec2(UV.x * 0.8 + drift, UV.y * 0.3)).r * 0.68;
	n += texture(grain, vec2(UV.x * 2.3 - drift, UV.y * 0.7 + 0.4)).r * 0.32;
	float body = smoothstep(0.0, 0.4, UV.y) * (1.0 - smoothstep(0.45, 1.0, UV.y));
	// Gone before anyone can walk into it.
	float near = smoothstep(110.0, 260.0, length(VERTEX));
	ALBEDO = tint;
	ALPHA = smoothstep(0.34, 0.72, n) * body * COLOR.a * near * 0.78;
}
"

const PAPER_CODE := "
shader_type canvas_item;
render_mode blend_mul, unshaded;

uniform sampler2D grain : repeat_enable, filter_linear;

void fragment() {
	vec2 at = FRAGCOORD.xy / 240.0;
	float fibre = texture(grain, at * vec2(0.9, 3.4)).r + texture(grain, at.yx * vec2(1.2, 4.6) + 0.31).r;
	float corner = smoothstep(0.34, 0.8, length(UV - 0.5));
	vec3 paper = mix(vec3(0.945, 0.915, 0.86), vec3(1.0, 0.995, 0.975), smoothstep(0.55, 1.25, fibre));
	COLOR = vec4(paper * mix(vec3(1.0), vec3(0.88, 0.85, 0.79), corner), 1.0);
}
"

## Tree footings on the skirt, for the caller to plant.
var belt := PackedVector3Array()
## Highest authored point, the peak every map looks up to.
var summit := Vector3.ZERO

var _noise := FastNoiseLite.new()
var _center := Vector2.ZERO
var _mouth := Vector2.DOWN  # where the stream leaves the valley, seen from the centre


func build(data: Dictionary, terrain: Node3D, grain: Texture2D) -> void:
	_noise.seed = 71
	_noise.frequency = 1.0
	_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	var bounds: Rect2 = data.bounds
	_center = bounds.get_center()
	_mouth = _find_mouth(data)
	summit = _find_summit(data)
	_add_light()
	_add_sky(grain)
	_add_bands()
	_add_skirt(bounds, terrain)
	_add_mist(grain)
	_add_paper(grain)


func _add_light() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = SUN_ANGLES
	sun.light_color = Color(1.0, 0.9, 0.74)
	sun.light_energy = SUN_ENERGY
	sun.light_specular = 0.0
	sun.shadow_enabled = true
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.4
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.2
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 190.0
	add_child(sun)
	# Cool bounce from the north-east keeps form in shaded walls, K6 above all.
	var fill := DirectionalLight3D.new()
	fill.name = "Fill"
	fill.rotation_degrees = Vector3(-52.0, 130.0, 0.0)
	fill.light_color = Color(0.72, 0.85, 0.92)
	fill.light_energy = FILL_ENERGY
	fill.light_specular = 0.0
	add_child(fill)


func _add_sky(grain: Texture2D) -> void:
	var env := Environment.new()
	# Blockout paints a flat background instead, and a Sky it discards leaks its GL cubemaps.
	if OS.get_cmdline_user_args().has("--proxies") or not has_node("../../Blockout"):
		var paint := _shader(SKY_CODE)
		paint.set_shader_parameter("horizon", PARCHMENT)
		paint.set_shader_parameter("middle", Color(0.84, 0.88, 0.83))
		paint.set_shader_parameter("zenith", Color(0.58, 0.72, 0.76))
		paint.set_shader_parameter("cloud", Color(0.98, 0.96, 0.9))
		paint.set_shader_parameter("grain", grain)
		var sky := Sky.new()
		sky.sky_material = paint
		sky.radiance_size = Sky.RADIANCE_SIZE_32
		sky.process_mode = Sky.PROCESS_MODE_QUALITY
		env.background_mode = Environment.BG_SKY
		env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.79, 0.8)
	env.ambient_light_energy = AMBIENT_ENERGY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	# Haze starts past a fight's length and never closes, so far walls stay legible.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = HAZE
	env.fog_density = 0.6
	env.fog_depth_begin = 120.0
	env.fog_depth_end = 1700.0
	env.fog_depth_curve = 0.9
	env.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)


## Paper-cut ridges: dark crest, paler foot, so each dissolves behind the next.
func _add_bands() -> void:
	var points := PackedVector3Array()
	var tones := PackedColorArray()
	var indices := PackedInt32Array()
	for b: int in BANDS.size():
		var band: Dictionary = BANDS[b]
		var radius: float = band.radius
		var crest: Color = band.crest
		var foot: Color = band.foot
		var start: int = points.size()
		for i: int in BAND_STEPS:
			var heading := Vector2.from_angle(TAU * float(i) / float(BAND_STEPS))
			var top: float = _crest(b, heading)
			var at: Vector2 = _center + heading * radius
			# Vertical tone drift reads as ravines without any extra geometry.
			var ravine: float = 1.0 + 0.09 * _noise.get_noise_2dv(heading * 30.0 + Vector2(b * 9.0, 4.0))
			var rows: Array[Color] = [crest, crest.lerp(foot, 0.3) * ravine, foot, foot]
			var levels: Array[float] = [top, top * 0.8, top * 0.42, -120.0]
			for r: int in 4:
				points.append(Vector3(at.x, levels[r], at.y))
				var tone: Color = rows[r]
				tone.a = 1.0
				tones.append(tone)
			var here: int = start + i * 4
			var next: int = start + ((i + 1) % BAND_STEPS) * 4
			for r: int in 3:
				indices.append_array(PackedInt32Array([
					here + r, next + r, next + r + 1, here + r, next + r + 1, here + r + 1]))
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.disable_fog = true
	_add_mesh("Ridges", _surface(points, PackedVector3Array(), tones, PackedVector2Array(), indices), paint)


func _crest(index: int, heading: Vector2) -> float:
	var band: Dictionary = BANDS[index]
	var low: float = band.low
	var high: float = band.high
	var folds: float = band.folds
	var at: Vector2 = heading * folds + Vector2(31.7, -12.4) * float(index + 1)
	var swell: float = 0.5 + 0.5 * _noise.get_noise_2dv(at)
	var spur: float = 1.0 - absf(_noise.get_noise_2dv(at * 2.7))
	var rise: float = clampf(swell * 0.66 + spur * spur * 0.42 - 0.1, 0.0, 1.0)
	# The massif stands to the north. To the south alternate spurs cross the valley
	# mouth, so it closes in overlapping Vs instead of one gap.
	var mass: float = lerpf(0.74, 1.08, 0.5 - 0.5 * heading.y)
	var lean: float = 0.17 if index % 2 == 0 else -0.17
	var off: float = (heading.angle_to(_mouth) - lean) / 0.3
	var notch: float = 1.0 - 0.52 * exp(-off * off)
	var treeline: float = _noise.get_noise_2dv(at * 23.0) * 5.0 / (1.0 + 0.6 * float(index))
	return lerpf(low, high, rise) * mass * notch + treeline


## Foothills that carry the terrain's own edge out under the first band.
func _add_skirt(bounds: Rect2, terrain: Node3D) -> void:
	var rim := PackedVector2Array()
	var corners := PackedVector2Array([
		bounds.position, Vector2(bounds.end.x, bounds.position.y),
		bounds.end, Vector2(bounds.position.x, bounds.end.y)])
	for i: int in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var steps: int = ceili(a.distance_to(b) / 24.0)
		for s: int in steps:
			rim.append(a.lerp(b, float(s) / float(steps)))
	var inner: Rect2 = bounds.grow(-3.0)
	var columns: int = rim.size()
	var rows: int = SKIRT.size()
	var points := PackedVector3Array()
	var tones := PackedColorArray()
	for p: Vector2 in rim:
		var outward: Vector2 = (p - _center).normalized()
		var held: Vector2 = p.clamp(inner.position, inner.end)
		var edge_y: float = terrain.height(held.x, held.y)
		for r: int in rows:
			var at: Vector2 = held if r == 0 else p + outward * SKIRT[r]
			var y: float = lerpf(edge_y - 0.5, _hill(at), smoothstep(0.0, 280.0, SKIRT[r]))
			points.append(Vector3(at.x, y, at.y))
			var patch: float = 0.5 + 0.5 * _noise.get_noise_2dv(at / 95.0)
			tones.append(Color(0.37, 0.47, 0.38).lerp(Color(0.52, 0.57, 0.41), patch))
	var normals := PackedVector3Array()
	for i: int in columns:
		for r: int in rows:
			var along: Vector3 = points[((i + 1) % columns) * rows + r] - points[((i + columns - 1) % columns) * rows + r]
			var out: Vector3 = points[i * rows + mini(r + 1, rows - 1)] - points[i * rows + maxi(r - 1, 0)]
			var n: Vector3 = along.cross(out).normalized()
			normals.append(n if n.y >= 0.0 else -n)
	var indices := PackedInt32Array()
	for i: int in columns:
		var next: int = (i + 1) % columns
		for r: int in rows - 1:
			var quad := PackedInt32Array([i * rows + r, next * rows + r, next * rows + r + 1, i * rows + r + 1])
			for t: int in 2:
				var a: int = quad[0]
				var b: int = quad[1 + t]
				var c: int = quad[2 + t]
				if (points[c] - points[a]).cross(points[b] - points[a]).y < 0.0:
					indices.append_array(PackedInt32Array([a, c, b]))
				else:
					indices.append_array(PackedInt32Array([a, b, c]))
			if r < 3:
				_plant(points, quad)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 1.0
	paint.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_add_mesh("Skirt", _surface(points, normals, tones, PackedVector2Array(), indices), paint)


func _hill(at: Vector2) -> float:
	var heading: Vector2 = (at - _center) / 900.0
	var north: float = clampf(0.5 - heading.y * 0.6, 0.0, 1.0)
	var swell: float = _noise.get_noise_2dv(at / 270.0 + Vector2(5.0, 9.0))
	return lerpf(2.0, 84.0, north) + 36.0 * swell * lerpf(0.45, 1.0, north)


## Woods on one skirt quad: thick in some folds, absent in others.
func _plant(points: PackedVector3Array, quad: PackedInt32Array) -> void:
	var middle: Vector3 = (points[quad[0]] + points[quad[2]]) * 0.5
	var wood: float = _noise.get_noise_2d(middle.x / 130.0, middle.z / 130.0)
	for k: int in clampi(roundi(2.0 + wood * 5.0), 0, 5):
		var u: float = fposmod(sin(middle.x * 12.9 + k * 78.2) * 437.5, 1.0)
		var v: float = fposmod(sin(middle.z * 39.3 + k * 11.1) * 437.5, 1.0)
		var low: Vector3 = points[quad[0]].lerp(points[quad[1]], u)
		var high: Vector3 = points[quad[3]].lerp(points[quad[2]], u)
		belt.append(low.lerp(high, v))


## Three wisps wrap the peak's waist, the rest settle between the ridge bands.
func _add_mist(grain: Texture2D) -> void:
	var points := PackedVector3Array()
	var tones := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var peak := Vector2(summit.x, summit.z)
	for i: int in 3:
		var from: float = 1.05 + float(i) * TAU / 3.0
		_wisp(points, tones, uvs, indices, peak, 150.0 + 12.0 * i, summit.y * (0.7 + 0.05 * i), 24.0, from, 1.3)
	for i: int in 12:
		var band: Dictionary = BANDS[1 + i % 3]
		var radius: float = band.radius
		var low: float = band.low
		var from: float = TAU * (float(i) + 0.35 * sin(i * 5.1)) / 12.0
		_wisp(points, tones, uvs, indices, _center, radius - 70.0, low * 0.42, low * 0.5, from, 0.55)
	var paint := _shader(MIST_CODE)
	paint.set_shader_parameter("tint", PARCHMENT.lerp(Color.WHITE, 0.35))
	paint.set_shader_parameter("grain", grain)
	_add_mesh("Mist", _surface(points, PackedVector3Array(), tones, uvs, indices), paint)


## A strip of cylinder. Alpha dies at both ends, the shader feathers the rest.
func _wisp(points: PackedVector3Array, tones: PackedColorArray, uvs: PackedVector2Array, indices: PackedInt32Array, middle: Vector2, radius: float, y: float, tall: float, from: float, sweep: float) -> void:
	var steps: int = 20
	for i: int in steps + 1:
		var t: float = float(i) / float(steps)
		var at: Vector2 = middle + Vector2.from_angle(from + sweep * t) * radius
		var here: int = points.size()
		for up: int in 2:
			points.append(Vector3(at.x, y + tall * float(up), at.y))
			tones.append(Color(1.0, 1.0, 1.0, sin(PI * t)))
			uvs.append(Vector2(from + sweep * t * radius / 420.0, float(up)))
		if i < steps:
			indices.append_array(PackedInt32Array([here, here + 1, here + 2, here + 1, here + 3, here + 2]))


## Hanji fibre and a warm edge, multiplied over the 3D view and under the HUD.
func _add_paper(grain: Texture2D) -> void:
	var paint := _shader(PAPER_CODE)
	paint.set_shader_parameter("grain", grain)
	var sheet := ColorRect.new()
	sheet.material = paint
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	var layer := CanvasLayer.new()
	layer.name = "Paper"
	layer.layer = 1
	layer.add_child(sheet)
	add_child(layer)


func _find_mouth(data: Dictionary) -> Vector2:
	var lowest := Vector3(0.0, INF, 0.0)
	for item: Dictionary in data.get("water", []):
		var pts: PackedVector3Array = item.pts
		for p: Vector3 in pts:
			if p.y < lowest.y:
				lowest = p
	if is_inf(lowest.y):
		return Vector2.DOWN
	return (Vector2(lowest.x, lowest.z) - _center).normalized()


func _find_summit(data: Dictionary) -> Vector3:
	var highest := Vector3(_center.x, 0.0, _center.y)
	for item: Dictionary in data.get("land", []):
		var pts: PackedVector3Array = item.pts
		for p: Vector3 in pts:
			if p.y > highest.y:
				highest = p
	return highest


func _surface(points: PackedVector3Array, normals: PackedVector3Array, tones: PackedColorArray, uvs: PackedVector2Array, indices: PackedInt32Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = tones
	arrays[Mesh.ARRAY_INDEX] = indices
	if not normals.is_empty():
		arrays[Mesh.ARRAY_NORMAL] = normals
	if not uvs.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = uvs
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


func _add_mesh(label: String, shape: Mesh, paint: Material) -> void:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = shape
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _shader(code: String) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var paint := ShaderMaterial.new()
	paint.shader = shader
	return paint
