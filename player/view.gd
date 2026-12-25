extends Node3D
## Gameplay camera. The player calls `probe` on physics ticks and `follow` on frames.
##
## Above level, the view tilts further than the boom drops. Looking up a wall then slides the
## body to the bottom of the frame instead of pushing the lens into the ground behind it.

const WORLD := 1
const MOUSE_RATE := 0.0024  # radians per pixel
const PAD_RATE := Vector2(2.9, 2.0)  # radians per second at full stick
const FOV := 60.0
const REST := -0.1  # pitch in radians, positive looks up
const LOWEST := -1.15
const HIGHEST := 1.0
const GAZE := 0.74  # where holding gaze points before the stick adjusts it
const LEVEL := 0.06  # boom follows the pitch up to here
const TUCK := 0.42  # and by this share of it beyond
const LENS := 0.28  # radius kept clear of terrain
const SHORTEST := 0.55

var yaw := 0.0
var pitch := REST
var gaze := 0.0  # 0 to 1
var camera := Camera3D.new()

var _focus := Vector3.ZERO
var _boom := Vector3.BACK  # unit, focus to lens
var _want := 5.0  # boom length with nothing in the way
var _room := 5.0  # longest boom that stays clear
var _arm := 5.0  # boom length on screen
var _lift := 0.0  # pitch steered while gazing, forgotten on release
var _idle := 9.0  # seconds since the view was steered
var _by_mouse := false
var _dip := 0.0
var _ball := PhysicsShapeQueryParameters3D.new()
var _ray := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.fov = FOV
	camera.near = 0.12
	camera.far = 3600.0
	camera.current = true
	add_child(camera)
	var sphere := SphereShape3D.new()
	sphere.radius = LENS
	_ball.shape = sphere
	_ball.collision_mask = WORLD
	_ray.collision_mask = WORLD


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var travel: Vector2 = (event as InputEventMouseMotion).screen_relative
		yaw -= travel.x * MOUSE_RATE
		_tilt(-travel.y * MOUSE_RATE)
		_by_mouse = true


## Cuts behind the body, for a spawn.
func snap(feet: Vector3, heading: float) -> void:
	yaw = heading
	pitch = REST
	gaze = 0.0
	_lift = 0.0
	_idle = 9.0
	_dip = 0.0
	_focus = feet + Vector3.UP * 1.45
	_want = 5.0
	_room = 5.0
	_arm = 5.0
	_place(pitch)


## Dips the frame on a heavy landing.
func thump(strength: float) -> void:
	_dip = maxf(_dip, strength * 0.22)


## Finds how long the boom may be. `head` is a point on the body, known to be in the open.
func probe(head: Vector3) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	_ball.transform = Transform3D(Basis.IDENTITY, _focus)
	_ball.motion = _boom * _want
	var swept: PackedFloat32Array = space.cast_motion(_ball)
	_room = _want * swept[0]
	# The sweep ignores ground it starts inside of, so a plain ray backs it up.
	_ray.from = head
	_ray.to = _focus + _boom * (_want + LENS)
	var hit: Dictionary = space.intersect_ray(_ray)
	if not hit.is_empty():
		var at: Vector3 = hit["position"]
		_room = minf(_room, (at - _focus).dot(_boom) - LENS)
	_room = maxf(_room, SHORTEST)


## `motion` is the body's velocity, with y only while it is on the ground.
## `wall` points away from the wall being climbed, or is zero.
func follow(dt: float, feet: Vector3, motion: Vector3, wall: Vector3, steerable: bool) -> void:
	var climbing: bool = wall != Vector3.ZERO
	var gazing: bool = steerable and Input.is_action_pressed("gaze")
	var look := Vector2.ZERO
	_idle += dt
	if steerable:
		look = Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look != Vector2.ZERO:
		look *= look.length()
		yaw -= look.x * PAD_RATE.x * dt
		_tilt(-look.y * PAD_RATE.y * dt)
		_by_mouse = false

	var speed: float = Vector2(motion.x, motion.z).length()
	if climbing:
		if _idle > 0.9:
			yaw = lerp_angle(yaw, atan2(wall.x, wall.z), _ease(2.6, dt))
			pitch = lerpf(pitch, 0.1, _ease(1.6, dt))
	elif not _by_mouse and _idle > 1.1 and speed > 1.0:
		# Running across the frame swings it along; slopes tip it toward what lies ahead.
		var across: float = motion.x * cos(yaw) - motion.z * sin(yaw)
		yaw -= across * 0.1 * dt
		pitch = lerpf(pitch, REST + clampf(motion.y / speed, -0.7, 0.7) * 0.36, _ease(1.0, dt))
	yaw = wrapf(yaw, -PI, PI)

	if gazing and gaze < 0.02:
		_lift = 0.0
	gaze = lerpf(gaze, 1.0 if gazing else 0.0, _ease(8.0, dt))
	if gaze < 0.001:
		gaze = 0.0
	var tilt: float = lerpf(pitch, clampf(maxf(pitch, 0.0) + GAZE + _lift, LOWEST, HIGHEST), gaze)

	var length: float = lerpf(4.3 if climbing else 5.0, 3.5, gaze)
	_want = lerpf(_want, length, _ease(5.0, dt))
	var aim: Vector3 = feet + Vector3.UP * (1.3 if climbing else 1.45)
	var flat: float = _ease(16.0, dt)
	_focus.x = lerpf(_focus.x, aim.x, flat)
	_focus.z = lerpf(_focus.z, aim.z, flat)
	# Steps and hops barely move the frame; a long fall still keeps up.
	_focus.y = lerpf(_focus.y, aim.y, _ease(8.0 + minf(absf(aim.y - _focus.y), 2.0) * 7.0, dt))
	_arm = _room if _room < _arm else lerpf(_arm, _room, _ease(3.5, dt))
	_dip = lerpf(_dip, 0.0, _ease(7.0, dt))
	var wide: float = FOV + 7.0 * gaze + 4.0 * smoothstep(4.8, 6.2, speed)
	camera.fov = lerpf(camera.fov, wide, _ease(5.0, dt))
	_place(tilt)


## True when the lens is so close that the body would fill the frame.
func crowded() -> bool:
	return _arm < 0.95


func _place(tilt: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var drop: float = minf(tilt, LEVEL) + maxf(tilt - LEVEL, 0.0) * TUCK
	_boom = turn * Basis(Vector3.RIGHT, drop) * Vector3.BACK
	var spot: Vector3 = _focus + _boom * _arm + Vector3.DOWN * _dip
	var pose := Transform3D(turn * Basis(Vector3.RIGHT, tilt), spot)
	if camera.is_inside_tree():
		camera.global_transform = pose
	else:
		camera.transform = pose


func _tilt(amount: float) -> void:
	_idle = 0.0
	if gaze > 0.3:
		_lift = clampf(_lift + amount, -0.9, 0.5)
	else:
		pitch = clampf(pitch + amount, LOWEST, HIGHEST)


static func _ease(rate: float, dt: float) -> float:
	return 1.0 - exp(-rate * dt)
