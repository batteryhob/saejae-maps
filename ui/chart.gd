extends RefCounted
## What both maps are painted from: relief sampled off the terrain, the fog, and what is known so far.

const Cliff := preload("res://stage/terrain_cliff.gd")

const STEP: float = 5.0  # metres per relief sample
const SLICE_USEC: int = 2500  # sampling budget per frame
const FOG_CELL: float = 4.0
const FOG_FADE: float = 0.4


class Spot extends RefCounted:
	var id: String
	var kind: String
	var title: String
	var home: Vector2
	var at: Vector2  # home, or where a dropped stone lies
	var altar: bool


class Wall extends RefCounted:
	var foot: PackedVector2Array
	var lip: PackedVector2Array
	var middle: Vector2  # on the foot line under the first hold; the climb badge and its fog check use it
	var outward: Vector2  # away from the rock at that point
	var climbable: bool


var data: Dictionary
var bounds: Rect2
var walls: Array = []  # Wall
var known: Array = []  # Spot, only those on the map now
var goal: Spot  # where to go next, if that is settled

var _spots: Array = []
var _terrain: Node3D
var _state: Dictionary
var _materials: Array = []
var _grid: Vector2i
var _heights: PackedFloat32Array = PackedFloat32Array()
var _sampled: int = 0
var _relief: ImageTexture
var _relief_mix: float = 0.0
var _fog: Array = []  # ImageTexture, older first
var _fog_rev: int = -1
var _fog_mix: float = 1.0
var _held: String = ""
var _beat: float = 0.0


func _init(world: Dictionary, terrain: Node3D, state: Dictionary) -> void:
	data = world
	_terrain = terrain
	_state = state
	bounds = world.get("bounds", Rect2(-400, -600, 800, 1000))
	_grid = Vector2i((bounds.size / STEP).ceil())
	_heights.resize(_grid.x * _grid.y)
	for point: Dictionary in entries("points"):
		var spot: Spot = Spot.new()
		spot.id = point["id"]
		spot.kind = point["kind"]
		spot.title = point.get("name", "")
		spot.home = flat_point(point["pos"])
		spot.at = spot.home
		spot.altar = point.get("altar", false)
		_spots.append(spot)
	for cliff: Dictionary in entries("cliffs"):
		walls.append(_wall(cliff))


func entries(key: String) -> Array:
	return data.get(key, [])


## Name of the map the player stands in.
func place() -> String:
	var here: String = _state.get("map", "")
	for region: Dictionary in entries("maps"):
		if region["id"] == here:
			return region["name"]
	return ""


## Keeps a map material fed with relief and fog.
func adopt(material: ShaderMaterial) -> void:
	_materials.append(material)
	material.set_shader_parameter("relief_rect", Vector4(bounds.position.x, bounds.position.y, _grid.x * STEP, _grid.y * STEP))
	material.set_shader_parameter("relief_size", Vector2(_grid))


func tick(delta: float) -> void:
	if _relief == null:
		_sample()
	elif _relief_mix < 1.0:
		_relief_mix = minf(1.0, _relief_mix + delta * 1.5)
		_share("relief_mix", _relief_mix)
	if _fog_mix < 1.0:
		_fog_mix = minf(1.0, _fog_mix + delta / FOG_FADE)
		_share("fog_mix", _fog_mix)
	else:
		_take_fog()
	_beat -= delta
	if _beat <= 0.0 or _held != str(_state.get("carried", "")):
		_beat = 0.25
		_recall()


func seen(at: Vector2) -> bool:
	var fog: Image = _state.get("fog") as Image
	if fog == null:
		return false
	var cell: Vector2i = Vector2i(((at - bounds.position) / FOG_CELL).floor())
	return Rect2i(Vector2i.ZERO, fog.get_size()).has_point(cell) and fog.get_pixelv(cell).r > 0.5


static func flat_point(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


static func flat(pts: PackedVector3Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for at: Vector3 in pts:
		out.append(Vector2(at.x, at.z))
	return out


# Which marks the player has earned, and which of them to head for.
func _recall() -> void:
	var found: Dictionary = _state.get("found", {})
	var placed: Array = _state.get("placed", [])
	var dropped: Dictionary = _state.get("dropped", {})
	var done: Dictionary = _state.get("done", {})
	var carried: String = _state.get("carried", "")
	var gate_open: bool = done.get("climb", false) and done.get("stun", false)
	_held = carried
	known.clear()
	goal = null
	for spot: Spot in _spots:
		var spent: bool = spot.id == carried or placed.has(spot.id) or done.has(spot.id)
		if spent or spot.kind == "tip":
			continue
		if spot.altar and carried != "" or spot.kind == "boss" and carried == "" and gate_open:
			goal = spot
		if spot == goal or found.has(spot.id) or spot.kind == "start" and seen(spot.home):
			spot.at = flat_point(dropped[spot.id]) if dropped.has(spot.id) else spot.home
			known.append(spot)


func _wall(cliff: Dictionary) -> Wall:
	var out: Wall = Wall.new()
	var foot: PackedVector3Array = cliff["foot"]
	var top: PackedFloat32Array = cliff["top"]
	var ledges: PackedVector4Array = cliff.get("ledges", PackedVector4Array())
	out.climbable = not ledges.is_empty()
	out.foot = flat(foot)
	var last: int = out.foot.size() - 1
	for i: int in last + 1:
		var along: Vector2 = (out.foot[mini(i + 1, last)] - out.foot[maxi(i - 1, 0)]).normalized()
		var outward: Vector2 = Vector2(-along.y, along.x)
		out.lip.append(out.foot[i] - outward * (0.6 + maxf(0.0, top[i] - foot[i].y) * 0.34))
	# The foot line runs on past the climb, so the badge goes by the hold lowest above its ground,
	# found along the wall the way stage/terrain.gd hangs it.
	var body: Cliff = Cliff.new(cliff)
	var lowest: float = INF
	for ledge: Vector4 in ledges:  # u, lip Y, width, depth
		var ground: Vector3 = body.base(ledge.x)
		if ledge.y - ground.y < lowest:
			lowest = ledge.y - ground.y
			out.middle = flat_point(ground)
			out.outward = flat_point(body.outward(ledge.x))
	return out


func _sample() -> void:
	var stop: int = Time.get_ticks_usec() + SLICE_USEC
	var total: int = _heights.size()
	while _sampled < total and Time.get_ticks_usec() < stop:
		for i: int in mini(32, total - _sampled):
			var row: int = floori(float(_sampled) / _grid.x)
			var x: float = bounds.position.x + (_sampled - row * _grid.x + 0.5) * STEP
			_heights[_sampled] = _terrain.height(x, bounds.position.y + (row + 0.5) * STEP)
			_sampled += 1
	if _sampled < total:
		return
	var image: Image = Image.create_from_data(_grid.x, _grid.y, false, Image.FORMAT_RF, _heights.to_byte_array())
	image.convert(Image.FORMAT_RH)  # half floats filter on every GLES3 driver
	_relief = ImageTexture.create_from_image(image)
	_share("relief", _relief)


func _take_fog() -> void:
	var rev: int = _state.get("fog_rev", 0)
	var fog: Image = _state.get("fog") as Image
	if fog == null or rev == _fog_rev:
		return
	_fog_rev = rev
	if _fog.is_empty():
		_fog = [ImageTexture.create_from_image(fog), ImageTexture.create_from_image(fog)]
		var span: Vector2 = Vector2(fog.get_size()) * FOG_CELL
		_share("fog_rect", Vector4(bounds.position.x, bounds.position.y, span.x, span.y))
	else:
		_fog.reverse()
		(_fog[1] as ImageTexture).update(fog)
		_fog_mix = 0.0
	_share("fog_was", _fog[0])
	_share("fog_now", _fog[1])
	_share("fog_mix", _fog_mix)


func _share(param: String, value: Variant) -> void:
	for material: ShaderMaterial in _materials:
		material.set_shader_parameter(param, value)
