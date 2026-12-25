extends Node3D
## Looks and motion of every marker. Rules and state stay in main.gd; this file draws what it is told.
## Stones, tails and fires are kit shapes. The rest is modelled here in the kit's colours.

const Clay := preload("res://game/clay.gd")
const Kit := preload("res://stage/kit.gd")

const EMBER := Color(1.0, 0.47, 0.13)
const PROP := 4

const STONE_TALL := 0.28  # the kit's wish stone, flat above and below so it stacks
const LYING := 1.2
const CARRIED := 0.85  # fits between the figure's hands
const CAIRN := [1.8, 1.5, 1.2, 0.95]  # scale of the four layers on the plinth
const TAIL := 1.5  # clears the reeds around it
const REKINDLE := 2.5
const DAZE := 4.0
const AIM_DOTS := 16


class Fire:
	var hearth: MeshInstance3D
	var flames := 0  # surface index of the flames, which the kit commits last
	var light: OmniLight3D
	var heat := 1.0  # drops to 0 when kicked; kickable again at 1
	var body: MeshInstance3D
	var stars: MeshInstance3D
	var mark := Vector3.ZERO
	var dazed := 0.0


var _terrain: Node3D
var _solid: StandardMaterial3D
var _cold: StandardMaterial3D
var _bright: StandardMaterial3D
var _veil: StandardMaterial3D
var _ghost: StandardMaterial3D
var _unseen: StandardMaterial3D  # covers the flames of a kicked fire
var _aim_paint: StandardMaterial3D
var _beam_mesh: ArrayMesh
var _flame_mesh: ArrayMesh
var _ember_mesh: ArrayMesh

var _roots: Dictionary = {}
var _homes: Dictionary = {}
var _stones: Dictionary = {}
var _beams: Dictionary = {}
var _tweens: Dictionary = {}
var _tails: Dictionary = {}
var _fires: Dictionary = {}
var _lamps: Dictionary = {}  # prayer id -> its flames
var _torches: Array = []
var _altar: Node3D
var _ghosts: Array = []
var _glow: OmniLight3D  # on the carried stone, which the body hides from the camera behind it
var _embers: Node3D
var _burst: CPUParticles3D
var _aim: MultiMeshInstance3D
var _time := 0.0


func build(data: Dictionary, terrain: Node3D) -> void:
	_terrain = terrain
	_make_shared()
	for raw: Dictionary in data.points:
		var id: String = raw.id
		var root := Node3D.new()
		root.name = id
		root.transform = terrain.place(raw)
		add_child(root)
		_roots[id] = root
		_homes[id] = root.transform
		match raw.kind:
			"wish":
				_beams[id] = _part(root, _beam_mesh, _veil, 420.0)
				_stones[id] = _part(root, Kit.mesh_of("wish", _stones.size()), null, 260.0)
			"fox":
				_tails[id] = _part(root, Kit.mesh_of("tail", _tails.size()), null, 220.0)
			"fire":
				_make_fire(id, root, raw.target)
			"prayer":
				_make_prayer(id, root, raw.get("altar", false))
			"artisan":
				_make_artisan(root)
			"boss":
				_make_gate(root)


## Back to how a new game looks. main applies saved progress on top.
func reset() -> void:
	for tween: Tween in _tweens.values():
		tween.kill()
	for ember: Node in _embers.get_children():
		ember.queue_free()
	for id: String in _stones:
		var root: Node3D = _roots[id]
		root.transform = _homes[id]
		_lay(id, 0.0)
	for tail: MeshInstance3D in _tails.values():
		tail.transform = _pose(Vector3.ZERO, TAIL)
		tail.show()
	for f: Fire in _fires.values():
		_burn(f, 1.0)
		f.dazed = 0.0
	for ghost: MeshInstance3D in _ghosts:
		ghost.show()
	hide_aim()


# --- Wish stones ---


func carry(id: String, hand: Node3D) -> void:
	_move(id, hand, _pose(Vector3.DOWN * STONE_TALL * CARRIED * 0.5, CARRIED), 0.25)
	_glow.reparent(_stones[id], false)
	_glow.show()


func drop(id: String, at: Vector3, animate := true) -> void:
	var root: Node3D = _roots[id]
	root.global_position = at
	_lay(id, 0.45 if animate else 0.0)


func stack(id: String, level: int, animate: bool) -> void:
	var ghost: MeshInstance3D = _ghosts[level]
	ghost.hide()
	_move(id, _altar, _slot(level), 0.6 if animate else 0.0)
	if animate:
		burst(_altar.to_global(_slot(level).origin), Kit.GOLD)


func _lay(id: String, time: float) -> void:
	_move(id, _roots[id], _pose(Vector3.ZERO, LYING), time)
	var beam: MeshInstance3D = _beams[id]
	beam.show()


func _move(id: String, parent: Node3D, to: Transform3D, time: float) -> void:
	if _tweens.has(id):
		var old: Tween = _tweens[id]
		old.kill()
	var beam: MeshInstance3D = _beams[id]
	beam.hide()
	_glow.hide()
	var stone: MeshInstance3D = _stones[id]
	stone.reparent(parent)
	if time <= 0.0:
		stone.transform = to
		return
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(stone, "transform", to, time)
	_tweens[id] = tween


static func _slot(level: int) -> Transform3D:
	var y := 0.0
	for i: int in level:
		y += STONE_TALL * CAIRN[i]
	return _pose(Vector3.UP * y, CAIRN[level], level * 1.1)


static func _pose(at: Vector3, size: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), at)


# --- Foxes and lamps ---


func hide_fox(id: String) -> void:
	var tail: MeshInstance3D = _tails[id]
	tail.hide()


## The tail bolts out of the reeds toward the place it is telling about.
func flee(id: String, toward: Vector3) -> void:
	var tail: MeshInstance3D = _tails[id]
	var from := tail.global_position
	var way := Vector3(toward.x - from.x, 0.0, toward.z - from.z).normalized()
	burst(from + Vector3.UP * 0.8, Kit.PAPER)
	var tween := tail.create_tween()
	tween.tween_method(_run.bind(tail, from, way), 0.0, 1.0, 1.4)
	tween.tween_callback(tail.hide)
	_tweens[id] = tween


func _run(t: float, tail: MeshInstance3D, from: Vector3, way: Vector3) -> void:
	var at := from + way * t * 14.0
	var y: float = _terrain.height(at.x, at.z)
	tail.global_position = Vector3(at.x, y + absf(sin(t * TAU * 2.0)) * 0.7, at.z)
	tail.scale = Vector3.ONE * TAIL * (1.15 - t * 0.9)


func light(checkpoint: String) -> void:
	for id: String in _lamps:
		for flame: MeshInstance3D in _lamps[id]:
			flame.visible = id == checkpoint


func open_gate(open: bool) -> void:
	for flame: MeshInstance3D in _torches:
		flame.visible = open


# --- Fires and their targets ---


func is_lit(id: String) -> bool:
	var f: Fire = _fires[id]
	return f.heat >= 1.0


func target(id: String) -> Vector3:
	var f: Fire = _fires[id]
	return f.mark


## The flames stay gone from the kick until the fire has fully rekindled.
func _burn(f: Fire, heat: float) -> void:
	f.heat = heat
	f.hearth.set_surface_override_material(f.flames, null if heat >= 1.0 else _unseen)


func launch(id: String, arc: PackedVector3Array, landed: Callable) -> void:
	var f: Fire = _fires[id]
	_burn(f, 0.0)
	var ember := _part(_embers, _ember_mesh, _bright, 200.0)
	ember.global_position = arc[0]
	burst(arc[0], EMBER)
	var time := 0.25 + arc[0].distance_to(arc[arc.size() - 1]) * 0.045
	var tween := ember.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_method(_fly.bind(ember, arc), 0.0, 1.0, time)
	tween.tween_callback(_land.bind(ember, landed))


func _fly(t: float, ember: MeshInstance3D, arc: PackedVector3Array) -> void:
	ember.global_position = _along(arc, t)
	ember.rotation = Vector3(t * 11.0, t * 6.0, 0.0)


func _land(ember: MeshInstance3D, landed: Callable) -> void:
	burst(ember.global_position, EMBER)
	ember.queue_free()
	landed.call()


func stun(id: String) -> void:
	var f: Fire = _fires[id]
	f.dazed = DAZE


func show_aim(arc: PackedVector3Array, hot: bool) -> void:
	_aim.show()
	_aim_paint.albedo_color = Kit.SPARK if hot else Color(Kit.PAPER, 0.55)
	for i: int in AIM_DOTS:
		var size := Vector3.ONE * (1.3 if hot else 1.0)
		if i == AIM_DOTS - 1:
			size = Vector3(5.0, 0.8, 5.0)
		_aim.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(size), _along(arc, float(i + 1) / AIM_DOTS)))


func hide_aim() -> void:
	_aim.hide()


func burst(at: Vector3, color: Color) -> void:
	_burst.global_position = at
	_burst.color = color.srgb_to_linear()
	_burst.restart()


static func _along(arc: PackedVector3Array, t: float) -> Vector3:
	var at := t * (arc.size() - 1)
	var i := mini(int(at), arc.size() - 2)
	return arc[i].lerp(arc[i + 1], at - i)


# --- Every frame ---


func _process(delta: float) -> void:
	_time += delta
	for tail: MeshInstance3D in _tails.values():
		if tail.visible and tail.position.is_zero_approx():
			tail.rotation = Vector3(sin(_time * 1.7) * 0.1, sin(_time * 0.9) * 0.5, sin(_time * 2.6) * 0.22)
	for f: Fire in _fires.values():
		if f.heat < 1.0:
			_burn(f, minf(1.0, f.heat + delta / REKINDLE))
		f.light.light_energy = f.heat * (1.3 + sin(_time * 11.0 + f.mark.x) * 0.1 + sin(_time * 17.0) * 0.08)
		f.dazed = maxf(0.0, f.dazed - delta)
		var dizzy := f.dazed > 0.0
		if dizzy != f.stars.visible:
			f.stars.visible = dizzy
			f.body.material_override = _cold if dizzy else _solid
			f.body.rotation = Vector3.ZERO
		if dizzy:
			f.body.rotation = Vector3(-0.3 + sin(_time * 5.0) * 0.1, 0.0, sin(_time * 3.7) * 0.14)
			f.stars.rotation.y = _time * 4.0


# --- Shapes ---


func _make_shared() -> void:
	_solid = _paint(Color.WHITE)
	_cold = _paint(Color(0.62, 0.72, 0.95))
	_bright = _paint(Color.WHITE, true)
	_veil = _paint(Color.WHITE, true, true)
	_unseen = _paint(Color.TRANSPARENT, true, true)
	_aim_paint = _paint(Kit.PAPER, true, true)
	_ghost = _paint(Color(Kit.GOLD, 0.25), true, true)
	_ghost.vertex_color_use_as_albedo = false

	var beam := Clay.new(true)
	beam.tube(PackedVector3Array([Vector3(0, 0.05, 0), Vector3(0, 1.4, 0), Vector3(0, 7.0, 0)]),
			PackedFloat32Array([0.5, 0.3, 0.1]),
			PackedColorArray([Color(Kit.SPARK, 0.5), Color(Kit.SPARK, 0.26), Color(Kit.SPARK, 0.0)]), 10)
	_beam_mesh = beam.build()

	var flame := Clay.new(true)
	flame.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 0.3, 0), Vector3(0.05, 0.75, 0), Vector3(-0.02, 1.25, 0)]),
			PackedFloat32Array([0.16, 0.36, 0.2, 0.0]), PackedColorArray([Kit.SPARK, Kit.SPARK, EMBER, Kit.CINNABAR]))
	_flame_mesh = flame.build()

	var ember := Clay.new(true)
	ember.rod(Vector3(-0.35, 0, 0), Vector3(0.35, 0.05, 0.05), 0.09, EMBER)
	ember.rod(Vector3(0, -0.05, -0.3), Vector3(0.06, 0.08, 0.3), 0.07, Kit.GOLD)
	ember.stone(Vector3.ZERO, Vector3(0.2, 0.18, 0.2), Kit.SPARK)
	_ember_mesh = ember.build()

	_glow = OmniLight3D.new()
	_glow.name = "Glow"
	_glow.light_color = Kit.GOLD
	_glow.light_energy = 2.0
	_glow.omni_range = 5.0
	_glow.hide()
	add_child(_glow)

	_embers = Node3D.new()
	_embers.name = "Embers"
	add_child(_embers)

	_burst = CPUParticles3D.new()
	_burst.name = "Burst"
	_burst.emitting = false
	_burst.one_shot = true
	_burst.explosiveness = 1.0
	_burst.amount = 26
	_burst.lifetime = 0.8
	_burst.mesh = _dot(_paint(Color.WHITE, true))
	_burst.direction = Vector3.UP
	_burst.spread = 75.0
	_burst.gravity = Vector3(0.0, -9.0, 0.0)
	_burst.initial_velocity_min = 2.0
	_burst.initial_velocity_max = 5.5
	_burst.scale_amount_min = 0.5
	_burst.scale_amount_max = 1.4
	add_child(_burst)

	_aim = MultiMeshInstance3D.new()
	_aim.name = "Aim"
	_aim.multimesh = MultiMesh.new()
	_aim.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_aim.multimesh.mesh = _dot(_aim_paint)
	_aim.multimesh.instance_count = AIM_DOTS
	_aim.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	_aim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aim.hide()
	add_child(_aim)


func _make_fire(id: String, root: Node3D, aim: Vector3) -> void:
	var f := Fire.new()
	var mesh: ArrayMesh = Kit.mesh_of("fire", _fires.size())
	f.hearth = _part(root, mesh, null, 320.0)
	f.flames = mesh.get_surface_count() - 1
	# Mostly buried, so the player slides around the fire instead of standing on it.
	var dome := SphereShape3D.new()
	dome.radius = 0.9
	_block(root, dome, -0.35)
	f.light = OmniLight3D.new()
	f.light.light_color = Color(1.0, 0.66, 0.34)
	f.light.omni_range = 9.0
	f.light.position.y = 1.1
	f.light.distance_fade_enabled = true
	f.light.distance_fade_begin = 60.0
	f.light.distance_fade_length = 20.0
	root.add_child(f.light)

	# The scarecrow a kick should hit: straw on a post, no creature.
	var ground: float = _terrain.height(aim.x, aim.z)
	var stand := Node3D.new()
	stand.name = id + "_target"
	add_child(stand)
	stand.position = Vector3(aim.x, ground, aim.z)
	var face := root.position - stand.position
	stand.rotation.y = atan2(face.x, face.z)
	f.mark = stand.position + Vector3.UP * 0.9
	var body := Clay.new()
	body.stone(Vector3(0, 0.02, 0), Vector3(0.5, 0.14, 0.5), Kit.SHADE)
	body.rod(Vector3.ZERO, Vector3(0, 1.95, 0), 0.08, Kit.WOOD)
	body.rod(Vector3(-0.75, 1.42, 0), Vector3(0.75, 1.42, 0), 0.06, Kit.WOOD)
	for x: float in [-0.62, 0.62]:
		body.stone(Vector3(x, 1.42, 0), Vector3(0.2, 0.13, 0.13), Kit.STRAW)
	body.tube(PackedVector3Array([Vector3(0, 0.42, 0), Vector3(0, 0.5, 0), Vector3(0, 1.0, 0), Vector3(0, 1.5, 0), Vector3(0, 1.6, 0)]),
			PackedFloat32Array([0.0, 0.29, 0.35, 0.27, 0.0]), PackedColorArray([Kit.STRAW]), 10)
	for y: float in [0.72, 1.28]:
		body.tube(PackedVector3Array([Vector3(0, y - 0.07, 0), Vector3(0, y - 0.06, 0), Vector3(0, y + 0.06, 0), Vector3(0, y + 0.07, 0)]),
				PackedFloat32Array([0.28, 0.37, 0.37, 0.28]), PackedColorArray([Kit.CINNABAR]), 10)
	f.body = _part(stand, body.build(), _solid, 200.0)
	var stars := Clay.new(true)
	for i: int in 3:
		var a := TAU * i / 3.0
		stars.stone(Vector3(cos(a) * 0.5, 2.2, sin(a) * 0.5), Vector3.ONE * 0.11, Kit.SPARK, 4)
	f.stars = _part(stand, stars.build(), _bright, 200.0)
	f.stars.hide()
	var trunk := CapsuleShape3D.new()
	trunk.radius = 0.38
	trunk.height = 1.8
	_block(stand, trunk, 0.9)
	_fires[id] = f


## Two lamps beside the plinth. They burn at the cave the player last saved at.
func _make_prayer(id: String, root: Node3D, altar: bool) -> void:
	var flames: Array = []
	for x: float in [-1.7, 1.7]:
		var foot := _grounded(root, Vector3(x, 0.0, 2.2))
		var lamp := Clay.new()
		lamp.stone(foot + Vector3(0, 0.08, 0), Vector3(0.3, 0.16, 0.3), Kit.SHADE)
		lamp.rod(foot, foot + Vector3(0, 0.75, 0), 0.11, Kit.STONE)
		lamp.stone(foot + Vector3(0, 0.78, 0), Vector3(0.26, 0.1, 0.26), Kit.STONE)
		_part(root, lamp.build(), _solid, 160.0)
		flames.append(_torch(root, foot + Vector3(0, 0.82, 0), 0.42))
	_lamps[id] = flames
	if not altar:
		return
	_altar = Node3D.new()
	_altar.name = "Altar"
	_altar.position = Vector3(0.0, 0.5, 2.0)
	root.add_child(_altar)
	for level: int in CAIRN.size():
		var empty := _part(_altar, Kit.mesh_of("wish", level), _ghost, 90.0)
		empty.transform = _slot(level)
		_ghosts.append(empty)


## An empty workplace. It marks the site and does nothing yet.
func _make_artisan(root: Node3D) -> void:
	var shed := Clay.new()
	for corner: Vector3 in [Vector3(-1.5, 2.5, -1.1), Vector3(1.5, 2.5, -1.1), Vector3(-1.5, 2.0, 1.2), Vector3(1.5, 2.0, 1.2)]:
		shed.rod(_grounded(root, Vector3(corner.x, 0.0, corner.z)) + Vector3.DOWN * 0.2, corner, 0.07, Kit.WOOD)
	shed.box(Transform3D(Basis(Vector3.RIGHT, 0.21), Vector3(0, 2.3, 0)), Vector3(3.5, 0.07, 2.8), Kit.INDIGO)
	shed.rod(Vector3(0, -0.2, 0), Vector3(0, 0.55, 0), 0.32, Kit.WOOD, 9)
	shed.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.64, 0)), Vector3(0.75, 0.18, 0.3), Kit.INK)
	shed.stone(Vector3(-1.0, 0.25, -0.6), Vector3(0.5, 0.45, 0.45), Kit.STONE)
	shed.stone(Vector3(1.05, 0.15, -0.5), Vector3(0.35, 0.3, 0.35), Kit.SHADE)
	_part(root, shed.build(), _solid, 220.0)


## Torches beside the door. They catch fire once it can be entered, readable from down the slope.
func _make_gate(root: Node3D) -> void:
	for x: float in [-3.8, 3.8]:
		var foot := _grounded(root, Vector3(x, 0.0, 1.2))
		var stand := Clay.new()
		stand.rod(foot + Vector3.DOWN * 0.3, foot + Vector3(0, 2.5, 0), 0.13, Kit.WOOD)
		stand.stone(foot + Vector3(0, 2.52, 0), Vector3(0.42, 0.18, 0.42), Kit.SHADE)
		_part(root, stand.build(), _solid, 260.0)
		_torches.append(_torch(root, foot + Vector3(0, 2.6, 0), 1.0))


func _torch(root: Node3D, at: Vector3, size: float) -> MeshInstance3D:
	var flame := _part(root, _flame_mesh, _bright, 400.0)
	flame.position = at
	flame.scale = Vector3.ONE * size
	flame.hide()
	return flame


# --- Parts and paint ---


func _grounded(root: Node3D, local: Vector3) -> Vector3:
	var at := root.transform * local
	var y: float = _terrain.height(at.x, at.z)
	return Vector3(local.x, y - root.position.y, local.z)


## Kit shapes bring their own materials, so they pass no paint.
func _part(parent: Node3D, mesh: Mesh, paint: StandardMaterial3D, far: float) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = paint
	part.visibility_range_end = far
	if paint != null and paint.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


func _dot(paint: StandardMaterial3D) -> SphereMesh:
	var dot := SphereMesh.new()
	dot.radius = 0.07
	dot.height = 0.14
	dot.radial_segments = 6
	dot.rings = 3
	dot.material = paint
	return dot


func _block(parent: Node3D, shape: Shape3D, y: float) -> void:
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = y
	var body := StaticBody3D.new()
	body.collision_layer = PROP
	body.collision_mask = 0
	body.add_child(collider)
	parent.add_child(body)


static func _paint(color: Color, unshaded := false, clear := false) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = 1.0
	paint.metallic_specular = 0.0
	paint.vertex_color_use_as_albedo = true
	if unshaded:
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if clear:
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	return paint
