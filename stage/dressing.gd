extends Node3D
## Stage dressing: places the kit proxies, raises the landmarks, batches it all.
##
## Nothing is scattered evenly. Each pass walks one feature of the map data and
## dresses it for a reason: pines hold ridges and crags, broadleaves fill the
## folds, boulders gather at stream bends and wall ends, grass follows trails.
## The emptiness is authored too. `_reserve` claims fights, points, and climbing
## fronts before anything grows, and every tall thing must clear `views`.
##
## Colliders come from the kit and stay. Art replaces only the picture, through `looks`.

const Kit = preload("res://stage/kit.gd")
const Facets = preload("res://stage/facets.gd")
const Landmarks = preload("res://stage/landmarks.gd")
const Backdrop = preload("res://stage/backdrop.gd")
const Water = preload("res://stage/water.gd")
const Looks = preload("res://stage/looks.gd")

const WORLD := 1
const PROP := 4
const BOUND := 16

# What a reserved cell refuses. Trees need the widest berth, because the camera
# trails 5 m behind and does not collide with props.
const TREE := 1
const ROCK := 2
const SOFT := 4
const CELL := 1.5

## Height of the kit rock at scale 1. It is 4 m wide.
const ROCK_TALL := 3.0
## The gate stands this far behind its point, clear of the trail in from K6.
const GATE_SETBACK := 6.0
const FLANKS: Array[float] = [-1.0, 1.0]
## Trails the design closes in: the cleft S1, and D7's wood that hides its own end.
const HEMMED: Dictionary = {"S1": "rock", "m2_B2_B3": "wood"}

# Three tones, like a woodblock: shade, half light, full light.
const SOLID_CODE := """
shader_type spatial;
render_mode specular_disabled;

uniform vec3 moss : source_color;
uniform float cover;

void fragment() {
	//FADE
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	ALBEDO = mix(COLOR.rgb, moss, cover * smoothstep(0.7, 0.92, up));
	ROUGHNESS = 1.0;
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	float tone = 0.48 * smoothstep(-0.02, 0.12, facing) + 0.32 * smoothstep(0.42, 0.6, facing);
	DIFFUSE_LIGHT += tone * ATTENUATION * LIGHT_COLOR / PI;
}
"""

# Lit as if it were the ground beneath it, so meadows read as one wash.
const SWAY_CODE := """
shader_type spatial;
render_mode specular_disabled, cull_disabled;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = sin(TIME * 1.1 + at.x * 0.16 + at.z * 0.11) + 0.4 * sin(TIME * 2.7 + at.x * 0.7);
	VERTEX += transpose(mat3(MODEL_MATRIX)) * vec3(0.09, 0.0, -0.04) * gust * VERTEX.y * VERTEX.y;
}

void fragment() {
	//FADE
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void light() {
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION * LIGHT_COLOR / PI;
}
"""

# Props between the camera and the player dissolve instead of blocking the shot.
const FADE_CODE := """
	float keep = smoothstep(1.6, 4.4, length(VERTEX));
	if (keep < fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))))) {
		discard;
	}
"""

## Swaps placeholder visuals once `build` has run. Usage: docs/replacement.md
var looks := Looks.new()

var _terrain: Node3D
var _edge := PackedVector2Array()
var _views: Array = []
var _rng := RandomNumberGenerator.new()
var _patches := FastNoiseLite.new()
var _solid_paint: ShaderMaterial
var _groups: Dictionary = {}  # label -> see _make_groups
var _cells: Dictionary = {}  # label -> {Vector2i: [[variant, xf, tint]]}
var _corners: Array = []  # hull points per rock variant
var _trunks: Dictionary = {}  # size in tenths -> shape
var _bodies: Dictionary = {}  # Vector3i(cell x, cell z, layer) -> body
var _mask := PackedByteArray()
var _origin := Vector2.ZERO
var _wide := 0
var _deep := 0


func build(data: Dictionary, terrain: Node3D) -> void:
	_terrain = terrain
	_edge = data.edge
	_views = data.get("views", [])
	_rng.seed = 1318
	_patches.seed = 23
	_patches.frequency = 1.0
	_patches.fractal_type = FastNoiseLite.FRACTAL_NONE
	var grain: ImageTexture = _make_grain()
	var backdrop := Backdrop.new()
	backdrop.name = "Backdrop"
	add_child(backdrop)
	backdrop.build(data, terrain, grain)
	var water := Water.new()
	water.name = "Water"
	add_child(water)
	water.build(data, terrain, grain)
	_make_groups()
	_reserve(data)
	# Authored things first, then what grows in the room they leave.
	var points: Array = data.get("points", [])
	var paths: Array = data.get("paths", [])
	_place_props(data.get("props", []))
	_raise_points(points)
	_raise_crown(backdrop.summit, points)
	_mark_trailhead(paths, points)
	_dress_cliffs(data.get("cliffs", []))
	_dress_ledges(data.get("rules", {}))
	_dress_falls(water.falls)
	_dress_streams(data.get("water", []))
	_dress_zones(data.get("zones", []))
	_dress_trails(paths)
	_plant_ridges(data.get("land", []))
	_plant_rim()
	_plant_slopes(data.bounds)
	for p: Vector3 in backdrop.belt:
		_put("belt", (_rng.randi() % 3) >> 1, Transform3D(_turned(_rng.randf_range(0.85, 1.35)), p + Vector3.DOWN), _tint(p.y))
	_flush()
	_fence()


# --- Reservation -----------------------------------------------------------

func _reserve(data: Dictionary) -> void:
	var bounds: Rect2 = data.bounds
	_origin = bounds.position
	_wide = ceili(bounds.size.x / CELL) + 1
	_deep = ceili(bounds.size.y / CELL) + 1
	_mask.resize(_wide * _deep)
	_mask.fill(0)
	for item: Dictionary in data.get("water", []):
		_block_line(item.pts, float(item.width) * 0.5 + 1.5, TREE)
	for item: Dictionary in data.get("zones", []):
		var kind: String = item.kind
		var r: float = item.r
		if kind == "combat":
			_block(_flat(item.pos), r + 4.5, TREE)
			_block(_flat(item.pos), r + 2.0, ROCK)
			_block(_flat(item.pos), r, SOFT)
		elif kind == "clear":
			_block(_flat(item.pos), r, TREE | ROCK)
	for item: Dictionary in data.get("points", []):
		var r: float = item.get("r", 2.5)
		_block(_flat(item.pos), r + 4.5, TREE)
		_block(_flat(item.pos), r + 2.0, ROCK)
		_block(_flat(item.pos), r * 0.7, SOFT)
		if item.has("target"):
			_block_line(PackedVector3Array([item.pos, item.target]), 5.0, TREE | ROCK)
	for item: Dictionary in _views:
		_block(_flat(item.pos), 7.0, TREE)
		if item.id == "V1_pine":
			# The lone pine is a landmark only while it stands alone.
			_block(_flat(item.look), 24.0, TREE)
	for item: Dictionary in data.get("cliffs", []):
		_reserve_wall(item)


## Keeps the routes readable from below and the topping-out spots bare. Only the
## stretch that carries ledges is held, so the rest of the wall can be dressed.
func _reserve_wall(cliff: Dictionary) -> void:
	var foot: PackedVector3Array = cliff.foot
	var ledges: PackedVector4Array = cliff.ledges
	var from: float = INF
	var to: float = -INF
	for ledge: Vector4 in ledges:
		from = minf(from, ledge.x - ledge.z * 0.5)
		to = maxf(to, ledge.x + ledge.z * 0.5)
	var u: float = from - 3.0
	while u < to + 3.0:
		var spot: PackedVector2Array = _along(foot, u)
		_block(spot[0] + spot[1] * 6.0, 8.0, TREE)
		_block(spot[0] + spot[1] * 2.5, 4.0, ROCK)
		_block(spot[0] - spot[1] * 3.0, 4.5, TREE | ROCK)
		u += 3.0


func _block(at: Vector2, reach: float, bits: int) -> void:
	var x0: int = maxi(ceili((at.x - reach - _origin.x) / CELL), 0)
	var x1: int = mini(floori((at.x + reach - _origin.x) / CELL), _wide - 1)
	var z0: int = maxi(ceili((at.y - reach - _origin.y) / CELL), 0)
	var z1: int = mini(floori((at.y + reach - _origin.y) / CELL), _deep - 1)
	for iz: int in range(z0, z1 + 1):
		var dz: float = _origin.y + iz * CELL - at.y
		for ix: int in range(x0, x1 + 1):
			var dx: float = _origin.x + ix * CELL - at.x
			if dx * dx + dz * dz <= reach * reach:
				_mask[iz * _wide + ix] |= bits


func _block_line(pts: PackedVector3Array, reach: float, bits: int) -> void:
	for i: int in pts.size() - 1:
		var a: Vector2 = _flat(pts[i])
		var b: Vector2 = _flat(pts[i + 1])
		var steps: int = maxi(1, ceili(a.distance_to(b) / (reach * 0.7)))
		for s: int in steps + 1:
			_block(a.lerp(b, float(s) / float(steps)), reach, bits)


func _open(at: Vector2, bits: int) -> bool:
	var ix: int = roundi((at.x - _origin.x) / CELL)
	var iz: int = roundi((at.y - _origin.y) / CELL)
	if ix < 1 or iz < 1 or ix >= _wide - 1 or iz >= _deep - 1:
		return false
	return (_mask[iz * _wide + ix] & bits) == 0


## True when something reaching `top` at `at` would cut an authored sightline.
func _crosses_view(at: Vector2, top: float, reach: float) -> bool:
	for view: Dictionary in _views:
		var from: Vector3 = view.pos
		var to: Vector3 = view.look
		var line: Vector2 = _flat(to) - _flat(from)
		var length: float = line.length()
		if length < 1.0:
			continue
		var gone: float = (at - _flat(from)).dot(line) / length
		if gone < 0.5 or gone > length - 12.0:
			continue
		var off: float = absf((at - _flat(from)).cross(line)) / length
		if off > reach + 1.5 + gone * 0.035:
			continue
		if top > lerpf(from.y, to.y, gone / length) - 1.0:
			return true
	return false


# --- Authored placements ---------------------------------------------------

func _place_props(items: Array) -> void:
	for i: int in items.size():
		var item: Dictionary = items[i]
		var kind: String = item.kind
		var size: float = item.get("scale", 1.0)
		var spot: Transform3D = _terrain.place(item)
		var at: Vector2 = _flat(spot.origin)
		if not item.has("yaw") and (kind == "pine" or kind == "rock" or kind == "reed"):
			spot.basis = Basis(Vector3.UP, _rng.randf() * TAU)
		match kind:
			"pine":
				_put("pine", i % 3, spot.scaled_local(Vector3.ONE * size), _tint(spot.origin.y))
				_add_trunk(spot.origin, size)
				_block(at, 3.0 * size, TREE | ROCK)
			"rock":
				spot.origin.y -= 0.35 * size
				_put_stone("rock", i % 3, spot.basis, Vector3.ONE * size, spot.origin, true)
				_block(at, 2.4 * size + 0.5, TREE | ROCK | SOFT)
			"reed":
				_put("reed", 0, spot.scaled_local(Vector3.ONE * size), _tint(spot.origin.y))
			"cairn":
				_put("cairn", 0, spot.scaled_local(Vector3.ONE * size), Color.WHITE)
				var post := CylinderShape3D.new()
				post.radius = 0.55 * size
				post.height = 1.7 * size
				_add_solid(post, Transform3D(Basis.IDENTITY, spot.origin + Vector3.UP * 0.85 * size), PROP)
				_block(at, 1.6 * size, TREE | ROCK | SOFT)
			_:
				_place_building(kind, spot, size, i)


func _place_building(kind: String, spot: Transform3D, size: float, seed_value: int) -> void:
	var xf: Transform3D = spot.scaled_local(Vector3.ONE * size)
	var root: Node3D = Kit.make(kind, seed_value)
	root.transform = xf
	add_child(root)
	var body := root.get_node_or_null("Mesh") as MeshInstance3D
	if body != null:
		looks.add(kind, body, looks.count(kind))
	if kind != "house" and kind != "pavilion":
		return
	_add_faces(Kit.mesh_of(kind, seed_value).get_faces(), xf, WORLD)
	var at: Vector2 = _flat(spot.origin)
	_block(at, 9.0 * size, TREE)
	_block(at, 5.5 * size, ROCK | SOFT)
	if kind == "house":
		_furnish_yard(spot)


## Jar terrace, firewood, and a straw-capped wall around the back. The wall skips
## anywhere a trail or point needs through, which leaves its gates by itself.
func _furnish_yard(house: Transform3D) -> void:
	for flank: float in FLANKS:
		var at: Vector3 = house * Vector3(flank * 7.6, 0.0, 0.8)
		if not _open(_flat(at), ROCK) or _path_gap(_flat(at)) < 2.0:
			continue
		var jars := Facets.new(31)
		Landmarks.jar_terrace(jars)
		_raise(jars, Transform3D(house.basis, _rest(at)), PROP)
		_block(_flat(at), 3.0, TREE | ROCK | SOFT)
		break
	var logs := Facets.new(12)
	Landmarks.firewood(logs)
	_raise(logs, Transform3D(house.basis * Basis(Vector3.UP, PI * -0.5), _rest(house * Vector3(-4.6, 0.0, -0.6))), PROP)
	var wall := Facets.new(17)
	var built := PackedVector3Array()
	for i: int in 21:
		var angle: float = PI * (0.94 + 1.12 * float(i) / 20.0)
		var at: Vector3 = house * Vector3(cos(angle) * 11.0, 0.0, sin(angle) * 8.0)
		if _path_gap(_flat(at)) < 1.6 or not _open(_flat(at), ROCK) or _slope(_flat(at)).length() > 0.8:
			continue
		var yaw: float = -atan2(cos(angle) * 8.0, -sin(angle) * 11.0)
		var stand := Transform3D(house.basis * Basis(Vector3.UP, yaw), _rest(at) + Vector3.DOWN * 0.3)
		wall.block(stand, Vector3(1.95, 1.25, 0.7), Kit.SHADE, Kit.STONE, 0.94)
		wall.block(stand.translated_local(Vector3.UP * 1.25), Vector3(2.0, 0.2, 1.0), Kit.STRAW, Kit.STRAW, 0.6)
		built.append(at)
	# Held back until now, or each stone would refuse the one beside it.
	for at: Vector3 in built:
		_block(_flat(at), 1.6, TREE | ROCK | SOFT)
	if not built.is_empty():
		_raise(wall, Transform3D.IDENTITY, PROP)


func _raise_points(points: Array) -> void:
	for i: int in points.size():
		var item: Dictionary = points[i]
		var kind: String = item.kind
		if kind == "prayer":
			_raise_grotto(_face(item), item.get("altar", false), 100 + i)
		elif kind == "boss":
			var anchor: Transform3D = _face(item).translated_local(Vector3(0.0, 0.0, -GATE_SETBACK))
			anchor.origin = _rest(anchor.origin)
			var stone := Facets.new(100 + i)
			Landmarks.gate(stone)
			_raise(stone, anchor, WORLD)
			_flank(anchor, 16.5, -3.0, 1.45)
		elif kind == "fox":
			_hide_fox(_flat(item.pos))


func _raise_grotto(xf: Transform3D, altar: bool, seed_value: int) -> void:
	var stone := Facets.new(seed_value)
	var glow := Facets.new(1)
	Landmarks.grotto(stone, glow)
	if altar:
		Landmarks.plinth(stone)
	_raise(stone, xf, WORLD)
	var ember := StandardMaterial3D.new()
	ember.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember.vertex_color_use_as_albedo = true
	_show(glow.mesh(false), ember, xf, false)
	_flank(xf, 8.6, -5.5, 1.1)


## Reeds close around a fox so only the tail shows, open toward the nearest trail.
func _hide_fox(at: Vector2) -> void:
	var opening: float = 0.0
	var nearest: float = INF
	for i: int in 12:
		var angle: float = TAU * float(i) / 12.0
		var gap: float = _path_gap(at + Vector2.from_angle(angle) * 6.0)
		if gap < nearest:
			nearest = gap
			opening = angle
	for i: int in 22:
		var angle: float = TAU * float(i) / 22.0
		if absf(angle_difference(angle, opening)) < 0.5:
			continue
		var spot: Vector2 = at + Vector2.from_angle(angle) * _rng.randf_range(0.9, 2.6)
		_put("reed", 0, _planted(spot, _rng.randf_range(0.8, 1.1), 0.05), _tint(_ground(spot)))


## A tall pine either side, so a landmark is framed from its approach.
func _flank(xf: Transform3D, x: float, z: float, size: float) -> void:
	for side: float in FLANKS:
		_tree("pine", _flat(xf * Vector3(side * x, 0.0, z)), size)


func _raise_crown(summit: Vector3, points: Array) -> void:
	var start := Vector2(summit.x, summit.z + 1.0)
	for item: Dictionary in points:
		if item.kind == "start":
			start = _flat(item.pos)
	var toward: Vector2 = start - _flat(summit)
	var xf := Transform3D(Basis(Vector3.UP, atan2(toward.x, toward.y)), _rest(summit))
	var stone := Facets.new(77)
	Landmarks.crown(stone)
	_raise(stone, xf, WORLD)
	for spot: Vector3 in PackedVector3Array([Vector3(-6.0, 0.0, 9.0), Vector3(-23.0, 0.0, 10.0), Vector3(24.0, 0.0, 11.0), Vector3(8.0, 0.0, -11.0)]):
		_tree("pine", _flat(xf * spot), _rng.randf_range(0.75, 1.05))


## Three guardian poles where the first trail leaves the yard.
func _mark_trailhead(paths: Array, points: Array) -> void:
	for point: Dictionary in points:
		if point.kind != "start":
			continue
		var home: Vector2 = _flat(point.pos)
		for path: Dictionary in paths:
			var pts: PackedVector3Array = path.pts
			for i: int in pts.size() - 1:
				var near: Vector2 = _flat(pts[i])
				var far: Vector2 = _flat(pts[i + 1])
				if near.distance_to(home) > 25.0 or far.distance_to(home) < 25.0:
					continue
				var way: Vector2 = (far - near).normalized()
				var exit: Vector2 = near + way * (25.0 - near.distance_to(home))
				var side: Vector2 = way.orthogonal() * (float(path.width) * 0.5 + 1.8)
				for k: int in 3:
					var pole := Facets.new(6 + k)
					Landmarks.guardian(pole, 4.1 + 0.7 * k)
					var spot: Vector2 = exit + side * (1.0 + 0.32 * k) + way * (1.1 * k)
					_raise(pole, Transform3D(Basis(Vector3.UP, atan2(way.x, way.y) + 0.3 * k), _rest(_lift(spot))), PROP)
				return


# --- Features --------------------------------------------------------------

## Off the climb a wall gets rock slumps, trees at its foot, and pines along the
## lip. The bare stretch between them is then the one that invites climbing.
func _dress_cliffs(cliffs: Array) -> void:
	for cliff: Dictionary in cliffs:
		var foot: PackedVector3Array = cliff.foot
		var total: float = 0.0
		for i: int in foot.size() - 1:
			total += _flat(foot[i]).distance_to(_flat(foot[i + 1]))
		var climb: Vector2 = cliff.get("climb", Vector2(8.0, total - 8.0))
		var beat: int = 0
		var u: float = 2.0
		while u < total:
			if u < climb.x - 3.0 or u > climb.y + 3.0:
				var spot: PackedVector2Array = _along(foot, u)
				if beat % 2 == 0:
					_formation(spot[0] + spot[1] * 3.8, _rng.randf_range(0.8, 1.35), false)
				else:
					var kind: String = "leaf" if beat % 4 == 1 else "pine"
					_cluster(kind, spot[0] + spot[1] * _rng.randf_range(6.0, 9.0), 3, 5.0, _rng.randf_range(0.85, 1.15))
				_tree("pine", spot[0] - spot[1] * _rng.randf_range(3.2, 6.5), _rng.randf_range(0.7, 1.15))
				beat += 1
			u += _rng.randf_range(10.0, 18.0)


## Grass marks ledges that lead on and stops where the climber should look up
## again. Dead ends stay bare. D9
func _dress_ledges(rules: Dictionary) -> void:
	var ledges: Array = _terrain.ledges
	var up: float = rules.get("reach_up", 3.2)
	var side: float = rules.get("reach_side", 2.5)
	for here: Dictionary in ledges:
		if here.top:
			continue
		var xf: Transform3D = here.xf
		var w: float = here.w
		var d: float = here.d
		for other: Dictionary in ledges:
			if other.cliff != here.cliff or other.id == here.id:
				continue
			var lip: Transform3D = other.xf
			var away: Vector3 = xf.affine_inverse() * lip.origin
			if away.y > 0.3 and away.y <= up and absf(away.x) - (w + float(other.w)) * 0.5 <= side:
				for flank: float in FLANKS:
					var spot: Vector3 = xf * Vector3(flank * w * 0.36, 0.0, -d * 0.7)
					_put("tuft", _pick("tuft"), Transform3D(_turned(0.8), spot), _tint(spot.y))
				break


func _dress_falls(falls: Array[Dictionary]) -> void:
	for fall: Dictionary in falls:
		var at: Vector2 = fall.at
		var along: Vector2 = fall.along
		var out: Vector2 = fall.out
		for flank: float in FLANKS:
			_tree("pine", at + along * flank * 9.0 - out * 8.5, 1.15)


## Pools and shelves alternate down the stream. Bends cut rock on the outside and
## silt up into reeds on the inside. D5
func _dress_streams(streams: Array) -> void:
	for item: Dictionary in streams:
		var pts: PackedVector3Array = item.pts
		var half: float = float(item.width) * 0.5
		var beat: int = 0
		for i: int in pts.size() - 1:
			var a: Vector2 = _flat(pts[i])
			var b: Vector2 = _flat(pts[i + 1])
			var way: Vector2 = (b - a).normalized()
			var outer: Vector2 = way.orthogonal()
			if i + 2 < pts.size() and way.cross(_flat(pts[i + 2]) - b) < 0.0:
				outer = -outer
			var length: float = a.distance_to(b)
			var walked: float = 4.0
			while walked < length:
				var level: float = lerpf(pts[i].y, pts[i + 1].y, walked / length)
				_dress_bank(a + way * walked, way, outer, half, level, beat)
				beat += 1
				walked += _rng.randf_range(6.5, 10.5)


func _dress_bank(at: Vector2, way: Vector2, outer: Vector2, half: float, level: float, beat: int) -> void:
	match beat % 4:
		0:
			# Pale shelves step down the inner bank into the water.
			for k: int in 3:
				var spot: Vector2 = at - outer * half * (1.15 - 0.42 * k) + way * _rng.randf_range(-1.6, 1.6)
				_slab(spot, _rng.randf_range(0.7, 1.15), way, level)
		1:
			_formation(at + outer * (half + 2.4), _rng.randf_range(0.5, 0.95), false)
		2:
			for k: int in 9:
				var spot: Vector2 = at - outer * (half + _rng.randf_range(-0.2, 2.2)) + way * _rng.randf_range(-3.0, 3.0)
				_soft("reed", spot, _rng.randf_range(0.75, 1.2))
			_soft("shrub", at - outer * (half + 3.4), _rng.randf_range(0.9, 1.4))
		3:
			for k: int in 3:
				var spot: Vector2 = at + outer * half * _rng.randf_range(-0.5, 0.6) + way * _rng.randf_range(-2.0, 2.0)
				_slab(spot, _rng.randf_range(0.28, 0.5), way, level)
			_tree("leaf", at + outer * (half + _rng.randf_range(4.0, 7.0)), _rng.randf_range(0.8, 1.15))


func _dress_zones(zones: Array) -> void:
	for item: Dictionary in zones:
		var kind: String = item.kind
		var at: Vector2 = _flat(item.pos)
		var r: float = item.r
		if kind == "grove":
			# Sunflower order with drift: full, but never in rows.
			var count: int = roundi(r * r / 13.0)
			for i: int in count:
				var spot: Vector2 = at + Vector2.from_angle(2.4 * i) * r * sqrt((i + 0.5) / count)
				spot += Vector2(_rng.randf_range(-2.2, 2.2), _rng.randf_range(-2.2, 2.2))
				if i % 11 == 5:
					_formation(spot, _rng.randf_range(0.55, 0.95), false)
				elif _patch(spot, 16.0) > -0.35:
					_tree("pine", spot, _rng.randf_range(0.7, 1.3))
				_soft("tuft", spot + Vector2(1.6, 0.7), _rng.randf_range(0.8, 1.4))
		elif kind == "reeds":
			var step: float = 1.55
			var cells: int = ceili(r / step)
			for iz: int in range(-cells, cells + 1):
				for ix: int in range(-cells, cells + 1):
					var off := Vector2(ix + _rng.randf_range(-0.45, 0.45), iz + _rng.randf_range(-0.45, 0.45)) * step
					var fringe: float = off.length() / r + 0.3 * _patch(at + off, 9.0)
					if fringe < 0.95:
						_soft("reed", at + off, _rng.randf_range(0.95, 1.3) * lerpf(1.0, 0.75, fringe))


## One verge at a time is lush, so a trail always has a soft side and a bare one.
func _dress_trails(paths: Array) -> void:
	for item: Dictionary in paths:
		var pts: PackedVector3Array = item.pts
		var half: float = float(item.width) * 0.5
		var hem: String = HEMMED.get(item.id, "")
		var until_stone: float = 9.0
		var until_hem: float = 6.0
		for i: int in pts.size() - 1:
			var a: Vector2 = _flat(pts[i])
			var b: Vector2 = _flat(pts[i + 1])
			var way: Vector2 = (b - a).normalized()
			var length: float = a.distance_to(b)
			var walked: float = 1.3
			while walked < length:
				var at: Vector2 = a + way * walked
				var lush: float = _patch(at, 26.0)
				var side: Vector2 = way.orthogonal() * (1.0 if lush > 0.0 else -1.0)
				until_hem -= 2.6
				if hem != "" and until_hem < 0.0:
					until_hem = _rng.randf_range(9.0, 14.0)
					_hem_in(at, way.orthogonal(), half, hem)
				until_stone -= 2.6
				if until_stone < 0.0:
					until_stone = _rng.randf_range(13.0, 24.0)
					_dress_verge(at - side * (half + 0.9), way, side)
				for k: int in 1 + roundi(absf(lush) * 5.0):
					var spot: Vector2 = at + side * (half + _rng.randf_range(0.2, 3.2)) + way * _rng.randf_range(-1.3, 1.3)
					_soft("tuft", spot, _rng.randf_range(0.7, 1.5))
				walked += 2.6


func _hem_in(at: Vector2, side: Vector2, half: float, hem: String) -> void:
	for flank: float in FLANKS:
		if hem == "rock":
			_formation(at + side * flank * (half + 3.5), _rng.randf_range(0.95, 1.5), _rng.randf() < 0.4)
		else:
			_cluster("pine", at + side * flank * (half + _rng.randf_range(6.0, 9.0)), 4, 5.0, _rng.randf_range(0.9, 1.2))


func _dress_verge(at: Vector2, way: Vector2, inward: Vector2) -> void:
	for k: int in 3:
		var size: float = 0.34 / (1.0 + 0.7 * k)
		var spot: Vector2 = at + way * (0.95 * k) - inward * (0.2 * (k % 2))
		if _open(spot, ROCK) and _path_gap(spot) > 0.3:
			_put_stone("chip", 0, Basis(Vector3.UP, _rng.randf() * TAU), Vector3.ONE * size, _rest(_lift(spot)) + Vector3.DOWN * 0.3 * size, false)
	_soft("shrub", at - inward * 1.7 - way * 1.2, _rng.randf_range(0.7, 1.2))


## Pines keep the spines and leave gaps between, broadleaves pool in the folds.
func _plant_ridges(land: Array) -> void:
	for item: Dictionary in land:
		var pts: PackedVector3Array = item.pts
		for i: int in pts.size() - 1:
			var a: Vector2 = _flat(pts[i])
			var b: Vector2 = _flat(pts[i + 1])
			var side: Vector2 = (b - a).normalized().orthogonal()
			var length: float = a.distance_to(b)
			var walked: float = _rng.randf_range(5.0, 18.0)
			while walked < length:
				var at: Vector2 = a.lerp(b, walked / length) + side * _rng.randf_range(-5.0, 5.0)
				var relief: float = _relief(at)
				if relief > 0.4:
					if _rng.randf() < 0.32:
						_formation(at, _rng.randf_range(0.9, 1.7), true)
					else:
						_cluster("pine", at, _rng.randi_range(3, 7), 9.0, _rng.randf_range(0.9, 1.25))
				elif relief < -0.4:
					_cluster("leaf", at + side * _rng.randf_range(10.0, 18.0), _rng.randi_range(3, 5), 8.0, _rng.randf_range(0.85, 1.15))
				walked += _rng.randf_range(24.0, 48.0)


## The boundary explains itself as closing woods and rock, not as a wall.
func _plant_rim() -> void:
	for i: int in _edge.size():
		var a: Vector2 = _edge[i]
		var b: Vector2 = _edge[(i + 1) % _edge.size()]
		var out: Vector2 = _outward(a, b)
		var length: float = a.distance_to(b)
		var walked: float = _rng.randf_range(2.0, 7.0)
		while walked < length:
			var at: Vector2 = a.lerp(b, walked / length) + out * _rng.randf_range(3.0, 11.0)
			if _patch(at, 40.0) > 0.3:
				_formation(at, _rng.randf_range(0.9, 1.8), true)
				walked += 9.0
			else:
				_tree("leaf" if _relief(at) < -0.5 else "pine", at, _rng.randf_range(0.8, 1.3))
			walked += _rng.randf_range(4.5, 9.0)


## Woods in drifts with real clearings. Steep ground breaks into outcrops.
func _plant_slopes(bounds: Rect2) -> void:
	var step: float = 24.0
	for iz: int in floori(bounds.size.y / step):
		for ix: int in floori(bounds.size.x / step):
			var at: Vector2 = bounds.position + Vector2(ix + _rng.randf_range(0.1, 0.9), iz + _rng.randf_range(0.1, 0.9)) * step
			var wood: float = _patch(at, 95.0) + (0.0 if _inside(at) else 0.38)
			if _slope(at).length() > 0.7 and _patch(at + Vector2(500.0, 0.0), 55.0) > 0.05:
				_formation(at, _rng.randf_range(1.0, 2.2), true)
			elif wood > 0.1:
				var damp: float = _relief(at) + 1.6 * _patch(at, 50.0)
				_cluster("leaf" if damp < -0.7 else "pine", at, 2 + roundi(wood * 5.0), 8.5, _rng.randf_range(0.8, 1.2))


# --- Compositions ----------------------------------------------------------

## A master tree with lesser ones stepping away along the contour.
func _cluster(kind: String, at: Vector2, count: int, reach: float, size: float) -> void:
	var strike: Vector2 = _strike(at)
	var turn: float = _rng.randf() * TAU
	for i: int in count:
		var angle: float = turn + 2.4 * float(i)
		var r: float = reach * sqrt(float(i) / float(count))
		var spot: Vector2 = at + strike * cos(angle) * r * 1.4 + strike.orthogonal() * sin(angle) * r * 0.75
		_tree(kind, spot, size * (1.15 if i == 0 else _rng.randf_range(0.5, 0.92)))


## One master stone, two that lean on it, chips in its lee. They share a strike
## and a dip, so the group reads as one outcrop breaking the surface.
func _formation(at: Vector2, size: float, with_pine: bool) -> void:
	var strike: Vector2 = _strike(at)
	var down: Vector2 = strike.orthogonal()
	if down.dot(_slope(at)) > 0.0:
		down = -down
	var dip: float = deg_to_rad(_rng.randf_range(5.0, 12.0))
	if not _boulder(at, Vector3(1.0, 1.1, 0.95) * size, strike, dip):
		return
	var lee: Vector2 = strike * (1.0 if _rng.randf() < 0.5 else -1.0)
	_boulder(at + (lee * 2.5 + down * 0.4) * size, Vector3(0.68, 0.62, 0.72) * size, strike, dip)
	_boulder(at + (lee * -2.1 + down * 0.8) * size, Vector3(0.52, 0.4, 0.6) * size, strike, dip)
	_boulder(at + (lee * 1.1 + down * 2.0) * size, Vector3(0.3, 0.24, 0.34) * size, strike, dip)
	_boulder(at + (lee * 3.7 + down * 1.6) * size, Vector3(0.2, 0.17, 0.22) * size, strike, dip)
	if with_pine:
		_tree("pine", at + (lee * 1.2 - down * 2.4) * size, clampf(0.62 * size, 0.55, 1.1))
	_soft("shrub", at + (down * 1.9 - lee) * size, _rng.randf_range(0.7, 1.1))
	_block(at, 3.4 * size, TREE | ROCK)


func _boulder(at: Vector2, bulk: Vector3, strike: Vector2, dip: float) -> bool:
	var reach: float = 2.0 * maxf(bulk.x, bulk.z)
	if not _open(at, ROCK) or _path_gap(at) < reach + 0.4:
		return false
	var y: float = _ground(at) - 0.55 * bulk.y - minf(_slope(at).length(), 1.2) * reach * 0.45
	if bulk.y > 0.7 and _crosses_view(at, y + ROCK_TALL * bulk.y, reach):
		return false
	var turn: Basis = Basis(Vector3.UP, -strike.angle() + _rng.randf_range(-0.2, 0.2)) * Basis(Vector3.RIGHT, dip)
	var base := Vector3(at.x, y, at.y)
	if bulk.y > 0.3:
		_put_stone("rock", _pick("rock"), turn, bulk, base, _inside(at))
	else:
		_put_stone("chip", 0, turn, bulk, base, false)
	return true


## Flat bedrock shelf whose top just clears the water, broad enough to stand on.
func _slab(at: Vector2, size: float, way: Vector2, level: float) -> void:
	if not _open(at, ROCK) or _path_gap(at) < 2.0 * size + 0.3:
		return
	var bulk := Vector3(size * 1.25, 0.32, size)
	var top: float = maxf(_ground(at) + 0.22, level + _rng.randf_range(0.08, 0.2))
	var turn := Basis(Vector3.UP, -way.angle() + _rng.randf_range(-0.35, 0.35))
	_put_stone("rock", _pick("rock"), turn, bulk, Vector3(at.x, top - ROCK_TALL * bulk.y, at.y), true)


func _tree(kind: String, at: Vector2, wanted: float) -> void:
	var size: float = wanted
	if not _open(at, TREE) or _path_gap(at) < 2.6 + 1.2 * size:
		return
	var steep: float = _slope(at).length()
	if steep > 0.84:
		# Only stunted pines grip a crag, and nothing grips a wall.
		if kind != "pine" or steep > 1.35:
			return
		size = minf(size, 0.6)
	var y: float = _ground(at)
	if _crosses_view(at, y + 8.6 * size, 3.0 * size):
		size = 0.34
		if _crosses_view(at, y + 8.6 * size, 1.2):
			return
	_put(kind, _pick(kind), _planted(at, size, 0.16), _tint(y))
	_block(at, 1.3 + 1.1 * size, TREE | ROCK)
	if _inside(at):
		_add_trunk(Vector3(at.x, y, at.y), size)


func _soft(kind: String, at: Vector2, size: float) -> void:
	if _open(at, SOFT) and _path_gap(at) > 0.15 and _slope(at).length() < 1.1:
		_put(kind, _pick(kind), _planted(at, size, 0.05), _tint(_ground(at)))


# --- Batching --------------------------------------------------------------

## Each group draws `meshes` out to `reach`, then `distant` beyond it. A group
## without `distant` simply ends, and a reach of 0 never does. Kit proxies are
## 350 to 1450 triangles, so the distant forms carry most of the view.
func _make_groups() -> void:
	_solid_paint = _paint(SOLID_CODE)
	var near: ShaderMaterial = _paint(SOLID_CODE.replace("//FADE", FADE_CODE))
	var stone: ShaderMaterial = _paint(SOLID_CODE.replace("//FADE", FADE_CODE), 0.5)
	var far_stone: ShaderMaterial = _paint(SOLID_CODE, 0.5)
	var sway: ShaderMaterial = _paint(SWAY_CODE.replace("//FADE", FADE_CODE))
	var far_sway: ShaderMaterial = _paint(SWAY_CODE)
	var rocks: Array = _kit("rock", 3)
	var pine_far: ArrayMesh = Landmarks.distant_pine().mesh()
	var leaf_far: ArrayMesh = Landmarks.distant_broadleaf().mesh()
	var rock_far: ArrayMesh = Landmarks.distant_rock().mesh()
	var reed_far: ArrayMesh = Landmarks.distant_reed().mesh(false)
	var leaves: Array = [Landmarks.broadleaf(3).mesh(), Landmarks.broadleaf(8).mesh(), Landmarks.broadleaf(14).mesh()]
	var reeds: Array = [Kit.mesh_of("reed", 0), reed_far, reed_far]
	_groups = {
		"pine": {meshes = _kit("pine", 3), paint = near, distant = pine_far, far_paint = _solid_paint, cell = 48.0, reach = 100.0, shadow = true},
		"leaf": {meshes = leaves, paint = near, distant = leaf_far, far_paint = _solid_paint, cell = 48.0, reach = 90.0, shadow = true},
		"rock": {meshes = rocks, paint = stone, distant = rock_far, far_paint = far_stone, cell = 48.0, reach = 80.0, shadow = true},
		"reed": {meshes = reeds, paint = sway, distant = reed_far, far_paint = far_sway, cell = 24.0, reach = 40.0, shadow = false},
		"belt": {meshes = [pine_far, leaf_far], paint = _solid_paint, distant = null, far_paint = null, cell = 160.0, reach = 0.0, shadow = false},
		"chip": {meshes = [rock_far], paint = stone, distant = null, far_paint = null, cell = 40.0, reach = 90.0, shadow = false},
		"cairn": {meshes = _kit("cairn", 1), paint = near, distant = null, far_paint = null, cell = 64.0, reach = 320.0, shadow = true},
		"shrub": {meshes = [Landmarks.shrub(4).mesh(), Landmarks.shrub(7).mesh()], paint = near, distant = null, far_paint = null, cell = 48.0, reach = 170.0, shadow = true},
		"tuft": {meshes = [Landmarks.tuft(5).mesh(false), Landmarks.tuft(6).mesh(false)], paint = sway, distant = null, far_paint = null, cell = 32.0, reach = 75.0, shadow = false},
	}
	for label: String in _groups:
		_cells[label] = {}
	for rock: Mesh in rocks:
		_corners.append(_hull(rock))


func _kit(kind: String, count: int) -> Array:
	var out: Array = []
	for i: int in count:
		out.append(Kit.mesh_of(kind, i))
	return out


func _pick(label: String) -> int:
	var meshes: Array = _groups[label].meshes
	return _rng.randi() % meshes.size()


func _put(label: String, variant: int, xf: Transform3D, tint: Color) -> void:
	var cell: float = _groups[label].cell
	var key := Vector2i(floori(xf.origin.x / cell), floori(xf.origin.z / cell))
	var cells: Dictionary = _cells[label]
	if not cells.has(key):
		cells[key] = []
	var list: Array = cells[key]
	list.append([variant, xf, tint])


func _put_stone(label: String, variant: int, turn: Basis, bulk: Vector3, base: Vector3, solid: bool) -> void:
	_put(label, variant, Transform3D(turn * Basis.from_scale(bulk), base), _tint(base.y))
	if not solid:
		return
	var points := PackedVector3Array()
	for corner: Vector3 in _corners[variant]:
		points.append(turn * (corner * bulk))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	_add_solid(shape, Transform3D(Basis.IDENTITY, base), PROP)


func _flush() -> void:
	for label: String in _cells:
		var spec: Dictionary = _groups[label]
		var meshes: Array = spec.meshes
		var reach: float = spec.reach
		var shadow: bool = spec.shadow
		var cells: Dictionary = _cells[label]
		for key: Vector2i in cells:
			var list: Array = cells[key]
			# Both detail levels share one box, so they swap at the same distance.
			var box: AABB = _box(list, meshes)
			var sorted: Array = []
			for variant: int in meshes.size():
				sorted.append([])
			for entry: Array in list:
				var variant: int = entry[0]
				(sorted[variant] as Array).append(entry)
			for variant: int in meshes.size():
				_add_batch(label, variant, meshes[variant], spec.paint, sorted[variant], box, 0.0, reach, shadow)
			if spec.distant != null:
				_add_batch(label, Looks.FAR, spec.distant, spec.far_paint, list, box, reach, 0.0, shadow)
	_cells.clear()


func _box(list: Array, meshes: Array) -> AABB:
	var wide: float = 0.0
	var tall: float = 0.0
	for shape: Mesh in meshes:
		var local: AABB = shape.get_aabb()
		wide = maxf(wide, maxf(maxf(-local.position.x, local.end.x), maxf(-local.position.z, local.end.z)))
		tall = maxf(tall, local.end.y)
	var box := AABB()
	for i: int in list.size():
		var xf: Transform3D = list[i][1]
		var size: Vector3 = xf.basis.get_scale()
		var reach: float = wide * maxf(size.x, size.z) + 0.5
		var one := AABB(xf.origin - Vector3(reach, 1.0, reach), Vector3(reach * 2.0, tall * size.y + 2.0, reach * 2.0))
		box = one if i == 0 else box.merge(one)
	return box


func _add_batch(label: String, variant: int, shape: Mesh, paint: Material, list: Array, box: AABB, from: float, to: float, shadow: bool) -> void:
	if list.is_empty():
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = shape
	batch.instance_count = list.size()
	for i: int in list.size():
		batch.set_instance_transform(i, list[i][1])
		batch.set_instance_color(i, list[i][2])
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.material_override = paint
	node.custom_aabb = box
	node.visibility_range_begin = from
	node.visibility_range_end = to
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	looks.add(label, node, variant)


# --- Bodies ----------------------------------------------------------------

func _raise(shape: Facets, xf: Transform3D, layer: int) -> void:
	_show(shape.mesh(), _solid_paint, xf, true)
	_add_faces(shape.verts, xf, layer)


func _show(shape: Mesh, paint: Material, xf: Transform3D, shadow: bool) -> void:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = paint
	node.transform = xf
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _add_faces(faces: PackedVector3Array, xf: Transform3D, layer: int) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(xf * faces)
	_add_solid(shape, Transform3D.IDENTITY, layer)


func _add_trunk(foot: Vector3, size: float) -> void:
	var tenth: int = maxi(roundi(size * 10.0), 2)
	if not _trunks.has(tenth):
		var made := CylinderShape3D.new()
		made.radius = 0.032 * tenth
		made.height = 0.42 * tenth
		_trunks[tenth] = made
	var shape: CylinderShape3D = _trunks[tenth]
	_add_solid(shape, Transform3D(Basis.IDENTITY, foot + Vector3.UP * shape.height * 0.45), PROP)


func _add_solid(shape: Shape3D, xf: Transform3D, layer: int) -> void:
	var key := Vector3i(floori(xf.origin.x / 96.0), floori(xf.origin.z / 96.0), layer)
	if not _bodies.has(key):
		var made := StaticBody3D.new()
		made.collision_layer = layer
		made.collision_mask = 0
		add_child(made)
		_bodies[key] = made
	var body: StaticBody3D = _bodies[key]
	var slot: int = body.create_shape_owner(body)
	body.shape_owner_set_transform(slot, xf)
	body.shape_owner_add_shape(slot, shape)


## Invisible walls just outside the playable boundary.
func _fence() -> void:
	for i: int in _edge.size():
		var a: Vector2 = _edge[i]
		var b: Vector2 = _edge[(i + 1) % _edge.size()]
		var length: float = a.distance_to(b)
		if length < 0.01:
			continue
		var at: Vector2 = (a + b) * 0.5 + _outward(a, b)
		var shape := BoxShape3D.new()
		shape.size = Vector3(length + 0.2, 700.0, 2.0)
		_add_solid(shape, Transform3D(Basis(Vector3.UP, -(b - a).angle()), Vector3(at.x, 100.0, at.y)), BOUND)


# --- Reading the ground ----------------------------------------------------

func _ground(at: Vector2) -> float:
	return _terrain.height(at.x, at.y)


func _path_gap(at: Vector2) -> float:
	return _terrain.path_dist(at.x, at.y)


func _inside(at: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(at, _edge)


## Uphill direction, rise per metre.
func _slope(at: Vector2) -> Vector2:
	return Vector2(
		_ground(at + Vector2(2.0, 0.0)) - _ground(at - Vector2(2.0, 0.0)),
		_ground(at + Vector2(0.0, 2.0)) - _ground(at - Vector2(0.0, 2.0))) * 0.25


## Direction of the contour, or any direction on level ground.
func _strike(at: Vector2) -> Vector2:
	var slope: Vector2 = _slope(at)
	if slope.length() < 0.05:
		return Vector2.from_angle(_rng.randf() * TAU)
	return slope.normalized().orthogonal()


## Positive on spines, negative in folds.
func _relief(at: Vector2) -> float:
	var around: float = 0.0
	for i: int in 4:
		around += _ground(at + Vector2.from_angle(TAU * float(i) / 4.0 + 0.4) * 14.0)
	return _ground(at) - around * 0.25


func _patch(at: Vector2, size: float) -> float:
	return _patches.get_noise_2dv(at / size)


## Point at `u` metres along a wall's foot, and the way the wall faces.
func _along(foot: PackedVector3Array, u: float) -> PackedVector2Array:
	var left: float = u
	for i: int in foot.size() - 1:
		var a: Vector2 = _flat(foot[i])
		var b: Vector2 = _flat(foot[i + 1])
		var length: float = a.distance_to(b)
		if left <= length or i == foot.size() - 2:
			var way: Vector2 = (b - a).normalized()
			return PackedVector2Array([a + way * left, Vector2(-way.y, way.x)])
		left -= length
	return PackedVector2Array([_flat(foot[0]), Vector2.DOWN])


func _outward(a: Vector2, b: Vector2) -> Vector2:
	var out: Vector2 = (b - a).normalized().orthogonal()
	return -out if _inside((a + b) * 0.5 + out * 0.5) else out


## Contract placement. Without a yaw a landmark faces downhill, except the altar,
## whose stones main.gd stacks in the unturned frame.
func _face(item: Dictionary) -> Transform3D:
	var xf: Transform3D = _terrain.place(item)
	if not item.has("yaw") and not item.get("altar", false):
		var down: Vector2 = -_slope(_flat(xf.origin))
		xf.basis = Basis(Vector3.UP, atan2(down.x, down.y))
	return xf


func _planted(at: Vector2, size: float, sunk: float) -> Transform3D:
	return Transform3D(_turned(size), Vector3(at.x, _ground(at) - sunk * size, at.y))


func _turned(size: float) -> Basis:
	return Basis(Vector3.UP, _rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * size)


## Low ground is warmer and high ground cooler, the same ramp the haze follows.
func _tint(y: float) -> Color:
	var tone: Color = Color(1.08, 1.0, 0.86).lerp(Color(0.88, 1.0, 1.04), clampf(y / 150.0, 0.0, 1.0))
	return tone * _rng.randf_range(0.9, 1.08)


func _rest(at: Vector3) -> Vector3:
	return Vector3(at.x, _ground(_flat(at)), at.z)


func _lift(at: Vector2) -> Vector3:
	return Vector3(at.x, 0.0, at.y)


func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func _paint(code: String, cover: float = 0.0) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var paint := ShaderMaterial.new()
	paint.shader = shader
	if code.contains("uniform float cover"):
		paint.set_shader_parameter("moss", Color(0.46, 0.55, 0.45))
		paint.set_shader_parameter("cover", cover)
	return paint


## Extreme points of a mesh, enough for a stable convex collider.
func _hull(shape: Mesh) -> PackedVector3Array:
	var points: PackedVector3Array = shape.get_faces()
	var out := PackedVector3Array()
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			for z: int in range(-1, 2):
				var way := Vector3(x, y, z)
				if way == Vector3.ZERO:
					continue
				var best: Vector3 = points[0]
				for p: Vector3 in points:
					if p.dot(way) > best.dot(way):
						best = p
				if not out.has(best):
					out.append(best)
	return out


## One tileable brush texture feeds the sky, mist, water, and paper.
func _make_grain() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.022
	noise.fractal_octaves = 4
	var image: Image = noise.get_seamless_image(256, 256)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
