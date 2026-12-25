extends CharacterBody3D
## Movement, climbing and the moves that touch the world. The body faces its own -Z and its
## origin is at the feet.
##
## On foot, the physics engine moves the body. On rock, the player chooses every ledge: the
## stick aims, a jump leaps to the marked edge, and pushing up climbs onto the one in hand.
## Each leap or climb is one short arc, and nothing chains without another press.

signal drew
signal kicked(pos: Vector3, dir: Vector3)
signal topped(cliff: String)

const Controls := preload("res://player/controls.gd")
const Figure := preload("res://player/figure.gd")
const View := preload("res://player/view.gd")

enum State { GROUND, AIR, DODGE, HANG, ARC }
enum Arc { LEAP, MANTLE, LOWER, HOP, VAULT }

# Metres and seconds. Run speed and dodge length are the design note's assumptions.
const JOG := 4.3
const RUN := 6.0
const LOADED := 2.9
const LEDGE_PACE := 1.6
const SPEEDUP := 32.0
const BRAKE := 40.0
const AIR_STEER := 13.0
const TURN := 13.0
const JUMP := 1.25  # height
const GRAVITY := 21.0
const FALL := 28.0
const TERMINAL := 24.0
const STEP := 0.42
const GRACE := 0.12  # a jump still counts this long after the ground ends
const DODGE_TIME := 0.46
const DODGE_FAST := 12.4  # start and end speeds that add up to 4 m
const DODGE_SLOW := 5.0
const KICK_TIME := 0.5
const KICK_HIT := 0.18
const CUT_TIME := 0.42

const RADIUS := 0.32
const TALL := 1.7
const HANG_DROP := 1.8  # lip above the feet
const HANG_OUT := 0.34  # body in front of the lip
const GRIP := 0.3  # hands stay this far from a ledge's end
const CRAWL := 1.35
const LOOK_UP := 0.25  # climb of the sight line that counts as looking up; on rock it rests at 0.1
const SOLID := 7  # world, ledge and prop layers

var mode: String:
	get:
		if state >= State.HANG:
			return "climb"
		return "air" if state == State.AIR else "ground"
var locked := false:
	set(value):
		if locked and not value:
			_hush = 0.15  # the press that closed the panel is not a move
		locked = value
		_hold_mouse()
var hand: Node3D:
	get:
		return figure.hand
var safe_pos := Vector3.ZERO

var state: State = State.GROUND
var figure: Figure = Figure.new()
var view: View = View.new()

var _terrain: Node3D
var _reach_up := 3.2
var _reach_side := 2.5
var _holds: Array = []
var _walls: Array = []
var _near: Array = []  # holds of the walls around the body

var _placed := false
var _stick := Vector2.ZERO
var _hush := 0.0
var _jump_wait := 0.0  # a press waiting for its chance
var _running := false
var _run_latch := false
var _run_held := 0.0
var _loaded := false

var _stand := false
var _grace := 0.0
var _stuck := 0.0
var _stagger := 0.0
var _base := 0.0  # height of the last ground below the rock
var _perch: Hold  # ledge or cliff edge underfoot
var _lean_out := 0.0
var _face := 0.0
var _face_goal := 0.0
var _bank := 0.0
var _way := Vector3.FORWARD  # dodge direction
var _act := ""  # "", "kick", "cut"
var _act_time := 0.0
var _cut := 0
var _rest := 9.0  # since the last cut

var _hold: Hold  # in hand, or where the arc leads
var _grip := 0.0  # along it
var _target: Hold  # what a jump would take now
var _target_at := 0.0
var _seen: Array = []  # higher ledges the camera has found from this grip
var _mirror := 1.0
var _crawl := 0.0
var _push := 0.0
var _fresh := false  # stick not released since the grab
var _skip: Hold
var _skip_time := 0.0
var _arc := PackedVector3Array()
var _arc_kind: Arc = Arc.LEAP
var _arc_time := 0.0
var _arc_span := 1.0
var _arc_edge := Vector3.ZERO  # where the hands go

var _was := Transform3D.IDENTITY
var _is := Transform3D.IDENTITY
var _step_lag := 0.0
var _mark := MeshInstance3D.new()
var _pin := MeshInstance3D.new()
var _ink := StandardMaterial3D.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _slim := PhysicsShapeQueryParameters3D.new()
var _hit := KinematicCollision3D.new()


func _init() -> void:
	collision_layer = 8
	collision_mask = 23
	floor_snap_length = 0.4
	floor_constant_speed = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var capsule := CapsuleShape3D.new()
	capsule.radius = RADIUS
	capsule.height = TALL
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position = Vector3.UP * TALL * 0.5
	add_child(shape)
	var slim := CapsuleShape3D.new()
	slim.radius = 0.27
	slim.height = 1.4
	_slim.shape = slim
	_slim.collision_mask = SOLID
	_ray.collision_mask = SOLID
	add_child(figure)
	add_child(view)
	_make_mark()


func setup(data: Dictionary, terrain: Node3D) -> void:
	Controls.register()
	Engine.physics_jitter_fix = 0.0  # the figure is interpolated here instead
	_terrain = terrain
	var rules: Dictionary = data.get("rules", {})
	floor_max_angle = deg_to_rad(float(rules.get("slope", 42.0)) + 0.5)
	_reach_up = rules.get("reach_up", _reach_up)
	_reach_side = rules.get("reach_side", _reach_side)
	_read_walls(terrain.get("ledges"))


func spawn(xf: Transform3D) -> void:
	var ahead: Vector3 = xf.basis.z
	_face = atan2(-ahead.x, -ahead.z)
	_face_goal = _face
	var spot := Transform3D(Basis(Vector3.UP, _face), xf.origin + Vector3.UP * 0.03)
	if is_inside_tree():
		global_transform = spot
	else:
		transform = spot
	velocity = Vector3.ZERO
	safe_pos = xf.origin
	state = State.GROUND
	_stand = false
	_grace = GRACE
	_base = xf.origin.y
	_perch = null
	_hold = null
	_target = null
	_skip = null
	_act = ""
	_jump_wait = 0.0
	_run_latch = false
	_stagger = 0.0
	_stuck = 0.0
	_step_lag = 0.0
	_was = spot
	_is = spot
	figure.armed = false
	view.snap(xf.origin, _face)
	_placed = true
	_hold_mouse()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_pressed() and not locked:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			_hush = 0.1
			_hold_mouse()


func _physics_process(dt: float) -> void:
	if not _placed:
		return
	_read(dt)
	_gather()
	_loaded = figure.hand.get_child_count() > 0
	if _loaded:
		figure.armed = false
	_target = null
	_skip_time = maxf(_skip_time - dt, 0.0)
	_stagger = maxf(_stagger - dt, 0.0)
	match state:
		State.GROUND, State.AIR:
			_move(dt)
		State.DODGE:
			_dodge(dt)
		State.HANG:
			_hang(dt)
		State.ARC:
			_ride(dt)
	var before: float = _face
	_face = lerp_angle(_face, _face_goal, 1.0 - exp(-TURN * dt))
	var pace: float = Vector2(velocity.x, velocity.z).length()
	_bank = lerpf(_bank, clampf(angle_difference(before, _face) / dt * pace * 0.012, -0.22, 0.22), 1.0 - exp(-9.0 * dt))
	rotation = Vector3(0, _face, 0)
	_was = _is
	_is = global_transform
	view.probe(global_position + Vector3.UP * 1.3)


func _process(dt: float) -> void:
	if not _placed:
		return
	var pose: Transform3D = _was.interpolate_with(_is, Engine.get_physics_interpolation_fraction())
	_step_lag = lerpf(_step_lag, 0.0, 1.0 - exp(-14.0 * dt))
	pose.origin.y += _step_lag
	figure.global_transform = pose
	_animate(dt, pose)
	figure.settle(dt)
	var motion := Vector3(velocity.x, 0, velocity.z)
	if state == State.GROUND:
		motion = get_real_velocity()
	var wall := Vector3.ZERO
	if state == State.HANG or (state == State.ARC and _arc_kind != Arc.VAULT):
		wall = _hold.out
	elif _on_ledge():
		wall = _perch.out
	view.follow(dt, pose.origin, motion, wall, not locked)
	figure.visible = not view.crowded()
	_show_mark()


# Input.

func _read(dt: float) -> void:
	_hush = maxf(_hush - dt, 0.0)
	_jump_wait = maxf(_jump_wait - dt, 0.0)
	_stick = Vector2.ZERO
	_running = false
	if locked:
		_run_latch = false
		return
	_stick = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if _tapped("jump"):
		_jump_wait = 0.16
	# Hold to run, or tap to keep running until the stick is let go.
	if _tapped("run"):
		_run_latch = not _run_latch
		_run_held = 0.0
	var pressed: bool = Input.is_action_pressed("run")
	if pressed:
		_run_held += dt
	elif _run_held > 0.3:
		_run_held = 0.0
		_run_latch = false
	if _stick.length() < 0.2:
		_run_latch = false
	_running = (pressed or _run_latch) and _stick.length() > 0.5


func _tapped(action: String) -> bool:
	return not locked and _hush <= 0.0 and Input.is_action_just_pressed(action)


## Where the stick points in the world, up to 1 long.
func _wish() -> Vector3:
	return Basis(Vector3.UP, view.yaw) * Vector3(_stick.x, 0, _stick.y)


## The stick against the wall: x along it, y up it, whichever side the camera is on.
func _aim() -> Vector2:
	var across: float = Vector3(cos(view.yaw), 0, -sin(view.yaw)).dot(_hold.side)
	if absf(across) > 0.25:
		_mirror = signf(across)
	return Vector2(_stick.x * _mirror, -_stick.y)


func _hold_mouse() -> void:
	if is_inside_tree() and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if locked else Input.MOUSE_MODE_CAPTURED


# On foot and in the air.

func _move(dt: float) -> void:
	var wish: Vector3 = _wish()
	_grace = GRACE if _stand else _grace - dt
	_perch = _edge_underfoot() if _stand else null
	if _stand and not _on_ledge():
		_base = global_position.y
	if _grace > 0.0:
		_aim_from_foot(wish)
		if _spring(wish):
			return
	elif _catch(wish):
		return
	_advance_act(dt, wish)
	if wish.length() > 0.15 and _act != "kick":
		_face_goal = atan2(-wish.x, -wish.z)

	var flat := Vector3(velocity.x, 0, velocity.z)
	if _grace > 0.0:
		var goal: Vector3 = wish * _pace(wish)
		var rate: float = SPEEDUP if goal.length_squared() > flat.length_squared() else BRAKE
		flat = flat.move_toward(goal, rate * dt)
		if _perch != null:
			flat = _mind_edge(flat, wish, dt)
			if state == State.ARC:
				return
	elif wish != Vector3.ZERO:
		flat = flat.move_toward(wish * maxf(JOG, flat.length()), AIR_STEER * dt)
	velocity = Vector3(flat.x, velocity.y, flat.z)
	if not _stand:
		var floaty: bool = velocity.y > 0.0 and not locked and Input.is_action_pressed("jump")
		velocity.y = maxf(velocity.y - (GRAVITY if floaty else FALL) * dt, -TERMINAL)
	if _stand and state == State.GROUND:
		_step_up(flat * dt)

	var before: Vector3 = global_position
	var sinking: float = velocity.y
	move_and_slide()
	_stand = is_on_floor()
	if _stand:
		if state == State.AIR:
			_touch_down(-sinking)
		state = State.GROUND
		safe_pos = global_position
		_stuck = 0.0
		return
	if _grace <= 0.0:
		state = State.AIR
	if is_on_wall():
		velocity.y = minf(velocity.y, sinking)  # leaning on a slope too steep to walk gives no lift
	# Wedged between slopes: neither falling nor standing, so let a jump out.
	var still: bool = state == State.AIR and global_position.distance_to(before) < 0.012
	_stuck = _stuck + dt if still else 0.0
	if _stuck > 0.2:
		_grace = GRACE
		velocity.y = maxf(velocity.y, -2.0)


## Starts a dodge or a jump. True when it has taken over the body.
func _spring(wish: Vector3) -> bool:
	if _tapped("dodge"):
		_act = ""
		if _on_ledge():
			velocity = _perch.out * 3.2 + Vector3.UP * 2.0
			_leave_ground()
			return false
		_way = wish.normalized() if wish.length() > 0.25 else _ahead(_face)
		_face_goal = atan2(-_way.x, -_way.z)
		_act_time = 0.0
		state = State.DODGE
		return true
	if _jump_wait <= 0.0:
		return false
	_jump_wait = 0.0
	_act = ""
	if _target != null and not _loaded:
		_leap()
		return true
	if _vault(wish):
		return true
	velocity.y = sqrt(2.0 * GRAVITY * JUMP)
	_leave_ground()
	return false


func _leave_ground() -> void:
	state = State.AIR
	_stand = false
	_grace = 0.0
	_stuck = 0.0


func _dodge(dt: float) -> void:
	_act_time += dt
	var t: float = minf(_act_time / DODGE_TIME, 1.0)
	var speed: float = lerpf(DODGE_FAST, DODGE_SLOW, t) * (0.5 if _loaded else 1.0)
	velocity = Vector3(_way.x * speed, 0.0 if _stand else maxf(velocity.y - FALL * dt, -TERMINAL), _way.z * speed)
	if _stand:
		_step_up(_way * speed * dt)
	move_and_slide()
	_stand = is_on_floor()
	if _stand:
		safe_pos = global_position
	if t >= 1.0:
		_grace = GRACE if _stand else 0.0
		state = State.GROUND if _stand else State.AIR


func _pace(wish: Vector3) -> float:
	var pace: float = RUN if _running else JOG
	if _loaded:
		pace = LOADED
	if _on_ledge():
		pace = LEDGE_PACE
	if _act != "":
		pace *= 0.3
	if _stagger > 0.0:
		pace *= 0.35
	if _stand and wish != Vector3.ZERO:
		pace *= clampf(1.0 - 0.38 * _grade(wish.normalized()), 0.68, 1.08)
	return pace


## Rise per metre along `way` on the floor underfoot.
func _grade(way: Vector3) -> float:
	var up: Vector3 = get_floor_normal()
	return -(up.x * way.x + up.z * way.z) / maxf(up.y, 0.3)


## Stops at a drop. Holding on past it climbs down to hang, or steps off when both hands are full.
func _mind_edge(flat: Vector3, wish: Vector3, dt: float) -> Vector3:
	if _perch.top and wish.length() > 0.7:
		return flat
	var from: Vector3 = global_position - _perch.lip
	var out: float = flat.dot(_perch.out)
	if out > 0.0 and -from.dot(_perch.out) < 0.22:
		if _lean_out > 0.32:
			if _loaded:
				return flat
			_lower()
			return Vector3.ZERO
		_lean_out += dt
		flat -= _perch.out * out
	else:
		_lean_out = 0.0
	if not _perch.top:
		var along: float = from.dot(_perch.side)
		var drift: float = flat.dot(_perch.side)
		if along * drift > 0.0 and absf(along) > _perch.half - 0.2:
			flat -= _perch.side * drift
	return flat


## Lifts the body over a low riser that a rounded capsule would catch on.
func _step_up(travel: Vector3) -> void:
	if travel.length_squared() < 0.00001 or not test_move(global_transform, travel, _hit):
		return
	var level: float = cos(floor_max_angle)
	if _hit.get_normal().y > level:
		return
	var beyond: Vector3 = global_position + travel.normalized() * (RADIUS + 0.1)
	var top: Dictionary = _cast(beyond + Vector3.UP * (STEP + 0.05), beyond + Vector3.UP * 0.02)
	if top.is_empty() or top["normal"].y < level:
		return
	var lift: float = top["position"].y - global_position.y + 0.02
	var raised: Transform3D = global_transform.translated(Vector3.UP * lift)
	if test_move(global_transform, Vector3.UP * lift) or test_move(raised, travel):
		return
	global_position.y += lift
	_is.origin.y += lift  # drawn as a jump cut, which the lag then smooths out
	_step_lag -= lift


## Swings over a chest-high wall or boulder in the way of a jump.
func _vault(wish: Vector3) -> bool:
	if _loaded:
		return false
	var way: Vector3 = wish.normalized() if wish.length() > 0.25 else _ahead(_face)
	var shin: Vector3 = global_position + Vector3.UP * 0.45
	var front: Dictionary = _cast(shin, shin + way * (RADIUS + 0.7))
	if front.is_empty() or front["normal"].y > 0.5:
		return false
	var beyond: Vector3 = front["position"] + way * 0.45
	beyond.y = global_position.y
	var top: Dictionary = _cast(beyond + Vector3.UP * 1.75, beyond + Vector3.UP * 0.55)
	if top.is_empty() or top["normal"].y < cos(floor_max_angle):
		return false
	var to: Vector3 = top["position"]
	if not _fits(to):
		return false
	_arc_edge = Vector3(front["position"].x, to.y, front["position"].z)
	_go(Arc.VAULT, to, Vector3(global_position.x, to.y + 0.25, global_position.z), to - way * 0.25 + Vector3.UP * 0.35, 0.44)
	_face_goal = atan2(-way.x, -way.z)
	return true


func _touch_down(speed: float) -> void:
	var force: float = clampf((speed - 3.0) / 15.0, 0.0, 1.0)
	figure.land(force)
	view.thump(force)
	if speed > 6.0:
		figure.puff(global_position)
		_buzz(0.3, force, 0.08 + 0.14 * force)
	if speed > 15.0:
		_stagger = 0.35


# Kick and sword. Only the signals leave this file; main decides what they do.

func _advance_act(dt: float, wish: Vector3) -> void:
	_rest += dt
	if (_act == "" or (_act == "cut" and _act_time > 0.24)) and _tapped("attack"):
		if not figure.armed:
			figure.armed = true
			drew.emit()
		_cut = (_cut + 1) % 3 if _rest < 0.9 else 0
		_rest = 0.0
		_begin("cut", wish)
	elif _act == "" and _grace > 0.0 and _tapped("kick"):
		_begin("kick", wish)
	if _act == "":
		if _rest > 5.0:
			figure.armed = false
		return
	var was: float = _act_time
	_act_time += dt
	if _act == "kick" and was < KICK_HIT and _act_time >= KICK_HIT:
		kicked.emit(global_position, _ahead(_face_goal))
		_buzz(0.2, 0.5, 0.1)
	if _act_time >= (KICK_TIME if _act == "kick" else CUT_TIME):
		_act = ""


func _begin(act: String, wish: Vector3) -> void:
	_act = act
	_act_time = 0.0
	if wish.length() > 0.25:
		_face_goal = atan2(-wish.x, -wish.z)


# On the rock.

func _hang(dt: float) -> void:
	velocity = Vector3.ZERO
	var aim: Vector2 = _aim()
	if _tapped("dodge"):
		_let_go()
		return
	if absf(aim.x) > 0.3 and absf(aim.x) > absf(aim.y) * 0.6:
		_crawl_by(clampf(aim.x * 1.2, -1.0, 1.0) * CRAWL * dt)
	else:
		_crawl = lerpf(_crawl, roundf(_crawl / PI) * PI, 1.0 - exp(-10.0 * dt))
	_aim_from_hang(aim)
	if _jump_wait > 0.0:
		_jump_wait = 0.0
		if _target != null:
			_leap()
			return
		if aim.y < -0.5:
			_let_go()
			return
		figure.land(0.3)  # nothing in reach that way: a tug, not a leap
		_buzz(0.25, 0.0, 0.08)

	var rest: Vector3 = _hang_spot(_hold, _grip)
	if aim.y > 0.55:
		_push += dt
		# A stick still held from the leap waits, so there is time to look up from here.
		var wait: float = 0.12 if _hold.top else (0.5 if _fresh else 0.16)
		if _push > wait:
			_push = -0.4
			if _climb_over():
				return
			figure.land(0.3)
	elif aim.y < -0.55:
		_push = minf(_push, 0.0) - dt
		if _push < -0.3 and not _cast(rest + Vector3.UP * 0.1, rest + Vector3.DOWN * 2.2).is_empty():
			_let_go()  # a short drop: step down
			return
	else:
		_push = 0.0
		if _stick.length() < 0.2:
			_fresh = false
	global_position = global_position.lerp(rest, 1.0 - exp(-20.0 * dt))
	_face_goal = atan2(_hold.out.x, _hold.out.z)


func _crawl_by(step: float) -> void:
	_grip += step
	_crawl += step * 7.0
	var way: float = signf(_grip)
	var next: int = _hold.right if way > 0.0 else _hold.left
	var end: float = _hold.half if next >= 0 else maxf(_hold.half - GRIP, 0.0)
	var over: float = absf(_grip) - end
	if over <= 0.0:
		return
	if next < 0:
		_grip = end * way
		return
	_hold = _holds[next]
	_grip = (over - _hold.half) * way


## Falls away from the rock. Steering back toward the wall catches the next edge on the way down.
func _let_go() -> void:
	_skip = _hold
	_skip_time = 0.5
	velocity = _hold.out * 1.5 + velocity.limit_length(3.0) * 0.5
	_leave_ground()


func _catch(wish: Vector3) -> bool:
	if _loaded or velocity.y > 3.0:
		return false
	for hold: Hold in _near:
		if hold == _skip and _skip_time > 0.0:
			continue
		if -wish.dot(hold.out) < 0.3 and _jump_wait <= 0.0:
			continue
		var s: float = hold.nearest(global_position)
		var from: Vector3 = global_position - hold.at(s)
		var off: float = from.dot(hold.out)
		var over: float = -from.y - HANG_DROP
		if off < -0.25 or off > 0.95 or absf(from.dot(hold.side)) > 0.45 or over > 0.3 or over < -0.5:
			continue
		_jump_wait = 0.0
		_hold = hold
		_grip = s
		_arc_edge = hold.at(s)
		var to: Vector3 = _hang_spot(hold, s)
		_go(Arc.LEAP, to, global_position.lerp(to, 0.4), to, 0.14)
		return true
	return false


## Leaps to `_target`, landing on it when it is about level with the feet and hanging when above.
func _leap() -> void:
	var from: Vector3 = global_position
	var hanging: bool = state == State.HANG
	_hold = _target
	_grip = _target_at
	var lip: Vector3 = _hold.at(_grip)
	_arc_edge = lip
	_face_goal = atan2(_hold.out.x, _hold.out.z)
	if not hanging and lip.y - from.y < 0.9:
		var landing: Vector3 = _footing(_hold, _grip)
		if landing.is_finite():
			var over: Vector3 = Vector3.UP * (maxf(landing.y - from.y, 0.0) + 0.9)
			_go(Arc.HOP, landing, from + over + _hold.out * 0.3, landing + Vector3.UP * 0.9 + _hold.out * 0.3, 0.5)
			return
	var to: Vector3 = _hang_spot(_hold, _grip)
	var rise: float = to.y - from.y
	# Swing out far enough to clear the rock that juts from under the edge.
	var clear: Vector3 = _hold.out * clampf(HANG_OUT + 0.45 - (from - lip).dot(_hold.out), 0.0, 1.7)
	var c1: Vector3 = from + clear + Vector3.UP * maxf(rise, 0.4) * 0.55
	var c2: Vector3 = to + _hold.out * 0.3 + Vector3.UP * 0.22
	if rise < -0.3:
		c1 = from + clear + Vector3.UP * 0.15
		c2 = to + _hold.out * 0.4 + Vector3.UP * maxf(-rise * 0.5, 0.4)
	_go(Arc.LEAP, to, c1, c2, clampf(0.22 + from.distance_to(to) * 0.1, 0.32, 0.62), 0.08)


func _climb_over() -> bool:
	if not _hold.top and _hold.deep < 0.8:
		return false
	var landing: Vector3 = _footing(_hold, _grip)
	if not landing.is_finite():
		return false
	var lip: Vector3 = _hold.at(_grip)
	_arc_edge = lip
	var peak: float = maxf(landing.y - lip.y, 0.0)
	_go(Arc.MANTLE, landing, lip + _hold.out * 0.42 + Vector3.UP * 0.3, lip + _hold.out * 0.1 + Vector3.UP * (peak + 0.55), 0.86 if _hold.top else 0.72)
	return true


func _lower() -> void:
	_hold = _perch
	_grip = _hold.nearest(global_position)
	var lip: Vector3 = _hold.at(_grip)
	_arc_edge = lip
	_go(Arc.LOWER, _hang_spot(_hold, _grip), lip + _hold.out * 0.1 + Vector3.UP * 0.55, lip + _hold.out * 0.42 + Vector3.UP * 0.3, 0.72)
	_face_goal = atan2(_hold.out.x, _hold.out.z)


func _go(kind: Arc, to: Vector3, c1: Vector3, c2: Vector3, span: float, windup := 0.0) -> void:
	_arc = PackedVector3Array([global_position, c1, c2, to])
	_arc_kind = kind
	_arc_time = -windup
	_arc_span = span
	_act = ""
	_push = 0.0
	_lean_out = 0.0
	_stand = false
	_perch = null
	figure.armed = false
	state = State.ARC


func _ride(dt: float) -> void:
	if _arc_kind == Arc.LEAP and _tapped("dodge"):
		_let_go()
		return
	_arc_time += dt
	var to: Vector3 = _arc[0].bezier_interpolate(_arc[1], _arc[2], _arc[3], _arc_share())
	velocity = (to - global_position) / dt
	global_position = to
	if _arc_time < _arc_span:
		return
	if _arc_kind == Arc.LEAP or _arc_kind == Arc.LOWER:
		state = State.HANG
		_fresh = true
		_seen.clear()  # every grip starts here, after a leap, a fall or a respawn alike
		_crawl = 0.0
		figure.puff(_arc_edge)
		_buzz(0.35, 0.2, 0.09)
		return
	state = State.GROUND
	velocity = _wish() * 1.5
	_stand = true
	_grace = GRACE
	if _arc_kind == Arc.MANTLE and _hold.top and _hold.at(_grip).y - _base > 2.0:
		topped.emit(_hold.cliff)


## How far along the arc the body is: leaps burst then slow into the grab, climbs ease both ways.
func _arc_share() -> float:
	var t: float = clampf(_arc_time / _arc_span, 0.0, 1.0)
	if _arc_kind == Arc.LEAP:
		return ease(t, 0.6 if _arc[3].y > _arc[0].y - 0.3 else 1.5)
	if _arc_kind == Arc.HOP:
		return t
	return ease(t, -1.4)


# Choosing a ledge.

func _aim_from_foot(wish: Vector3) -> void:
	var steering: bool = wish.length() > 0.25
	var ahead: Vector3 = wish.normalized() if steering else _ahead(_face)
	var on_ledge: bool = _on_ledge()
	# On open ground only a body facing the wall reaches for it. On a ledge, anything but
	# steering away from the wall does.
	var facing: float = 0.45
	if on_ledge:
		facing = -0.35 if steering else -2.0
	var best := 0.0
	for hold: Hold in _near:
		if hold == _perch or -ahead.dot(hold.out) < facing:
			continue
		var aim := Vector2(wish.dot(hold.side), maxf(-wish.dot(hold.out), 0.0))
		var s: float = hold.nearest(global_position + hold.side * aim.x * 0.8)
		var at: Vector3 = hold.at(s)
		var off: float = (global_position - at).dot(hold.out)
		if off < -1.4 or off > 2.2:
			continue
		var along: float = (at - global_position).dot(hold.side)
		if absf(along) > (_reach_side + GRIP * 2.0 + 0.1 if on_ledge else 1.7):
			continue
		# Reach is measured from the foot of the wall, since the ground falls away from it.
		var ground: float = global_position.y
		if not on_ledge:
			var foot: Vector3 = at + hold.out * 0.7
			var y: float = _terrain.height(foot.x, foot.z)
			ground = clampf(y, ground, ground + 1.2)
		var rise: float = at.y - ground
		if rise > _reach_up + 0.12 or rise < (-1.0 if on_ledge else 0.9):
			continue
		var score: float = _score(Vector2(along, rise - 1.0), aim)
		if score > best:
			best = score
			_target = hold
			_target_at = s


func _aim_from_hang(aim: Vector2) -> void:
	var from: Vector3 = _hold.at(_grip)
	var looking_up: bool = -view.camera.global_transform.basis.z.y > LOOK_UP
	var best := 0.0
	for hold: Hold in _near:
		if hold == _hold or hold.cliff != _hold.cliff:
			continue
		# A higher ledge opens once the camera has found it from this grip, wherever the stick
		# points. The cliff's top and anything level or lower need no look. A resting stick only
		# takes ledges more than 0.27 up, so the 0.25 here leaves it nothing to climb blind.
		var spot: Vector3 = hold.at(hold.nearest(from))
		if not hold.top and spot.y - from.y > 0.25 and not _seen.has(hold):
			if not looking_up or not view.camera.is_position_in_frustum(spot):
				continue
			_seen.append(hold)
		var s: float = hold.nearest(from + hold.side * aim.x * 0.8)
		var at: Vector3 = hold.at(s)
		var way := Vector2((at - from).dot(_hold.side), at.y - from.y)
		if absf(way.y) > _reach_up + 0.12 or absf(way.x) > _reach_side + GRIP * 2.0 + 0.1:
			continue
		if way.length() < 0.9:
			continue
		var score: float = _score(way, aim)
		if score > best:
			best = score
			_target = hold
			_target_at = s


## How well a ledge `way` off answers the stick. A resting stick means straight up.
func _score(way: Vector2, aim: Vector2) -> float:
	var want: Vector2 = aim.normalized() if aim.length() > 0.3 else Vector2(0, 1)
	var fit: float = want.dot(way.normalized())
	return fit - 0.05 * way.length() if fit > 0.3 else 0.0


func _on_ledge() -> bool:
	return _perch != null and not _perch.top


func _edge_underfoot() -> Hold:
	for hold: Hold in _near:
		var from: Vector3 = global_position - hold.lip
		var along: float = from.dot(hold.side)
		var inward: float = -from.dot(hold.out)
		if absf(along) > hold.half + 0.15 or inward < -0.3 or inward > (0.75 if hold.top else hold.deep + 0.1):
			continue
		if absf(global_position.y - hold.at(along).y) < 0.35:
			return hold
	return null


## Where the feet go when hanging at `s`. Knees bend if there is ground closer than that.
func _hang_spot(hold: Hold, s: float) -> Vector3:
	var spot: Vector3 = hold.at(s) + hold.out * HANG_OUT
	var feet: Vector3 = spot + Vector3.DOWN * HANG_DROP
	var ground: Dictionary = _cast(spot + Vector3.DOWN * 0.5, feet)
	return feet if ground.is_empty() else ground["position"]


## A clear place to stand past the edge, well back from a cliff's lip. INF when there is none.
func _footing(hold: Hold, s: float) -> Vector3:
	var insets: Array = [1.2, 0.85, 1.7] if hold.top else [clampf(hold.deep * 0.5, 0.36, 0.55)]
	for inset: float in insets:
		for shift: float in [0.0, 0.5, -0.5]:
			var at: Vector3 = hold.at(s + shift) - hold.out * inset
			var ground: Dictionary = _cast(at + Vector3.UP * 1.6, at + Vector3.DOWN * 1.2)
			if ground.is_empty() or ground["normal"].y < cos(floor_max_angle):
				continue
			if absf(ground["position"].y - at.y) < 1.2 and _fits(ground["position"]):
				return ground["position"]
	if not hold.top:
		return Vector3.INF
	# A summit is never refused; the physics engine eases the body out of any clutter.
	var summit: Vector3 = hold.at(s) - hold.out * 1.2
	var y: float = _terrain.height(summit.x, summit.z)
	summit.y = clampf(y, summit.y, summit.y + 1.2)
	return summit


func _gather() -> void:
	_near = []
	for wall: Wall in _walls:
		if wall.box.has_point(global_position):
			_near = wall.holds if _near.is_empty() else _near + wall.holds


func _read_walls(ledges: Array) -> void:
	var walls: Dictionary = {}
	_holds.clear()
	for raw: Dictionary in ledges:
		var xf: Transform3D = raw["xf"]
		var hold := Hold.new()
		hold.cliff = raw["cliff"]
		hold.lip = xf.origin
		hold.side = Vector3(xf.basis.x.x, 0, xf.basis.x.z).normalized()
		hold.out = Vector3(xf.basis.z.x, 0, xf.basis.z.z).normalized()
		hold.half = float(raw["w"]) * 0.5
		hold.deep = raw["d"]
		hold.top = raw["top"]
		if not walls.has(hold.cliff):
			var wall := Wall.new()
			wall.box = AABB(hold.lip, Vector3.ZERO)
			walls[hold.cliff] = wall
		var home: Wall = walls[hold.cliff]
		home.box = home.box.expand(hold.at(-hold.half)).expand(hold.at(hold.half))
		home.holds.append(hold)
		_holds.append(hold)
	_walls = walls.values()
	for wall: Wall in _walls:
		wall.box = wall.box.grow(4.5)
	# A cliff's top edge comes in level pieces. Join them so hands can pass from one to the
	# next, and tilt each toward its neighbours so hands stay on the sloping lip.
	for i in _holds.size():
		var a: Hold = _holds[i]
		for j in _holds.size():
			var b: Hold = _holds[j]
			if i == j or not a.top or not b.top or a.cliff != b.cliff:
				continue
			var gap: Vector3 = b.at(-b.half) - a.at(a.half)
			if Vector2(gap.x, gap.z).length() < 0.6 and absf(gap.y) < 2.0:
				a.right = j
				b.left = i
	for hold: Hold in _holds:
		var before: Hold = _holds[hold.left] if hold.left >= 0 else hold
		var after: Hold = _holds[hold.right] if hold.right >= 0 else hold
		if before != after:
			var span: Vector3 = after.lip - before.lip
			hold.slant = span.y / maxf(span.dot(hold.side), 0.5)


# Queries.

func _cast(from: Vector3, to: Vector3) -> Dictionary:
	_ray.from = from
	_ray.to = to
	return get_world_3d().direct_space_state.intersect_ray(_ray)


func _fits(feet: Vector3) -> bool:
	_slim.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * 0.9)
	return get_world_3d().direct_space_state.intersect_shape(_slim, 1).is_empty()


func _ahead(heading: float) -> Vector3:
	return Vector3(-sin(heading), 0, -cos(heading))


func _buzz(weak: float, strong: float, time: float) -> void:
	for pad: int in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, weak, strong, time)


# What the player sees.

func _animate(dt: float, pose: Transform3D) -> void:
	var sight: Vector3 = -view.camera.global_transform.basis.z
	var turn: float = wrapf(view.yaw - _face, -PI, PI)
	figure.look = Vector2(turn, asin(clampf(sight.y, -1.0, 1.0))) if absf(turn) < 1.7 else Vector2.ZERO
	var inside: Transform3D = pose.affine_inverse()
	match state:
		State.GROUND:
			_stride(dt)
			if _act == "kick":
				figure.kick(_act_time / KICK_TIME)
			elif _act == "cut":
				figure.swing(_cut, _act_time / CUT_TIME)
		State.AIR:
			figure.fly(velocity.y)
			if _act == "cut":
				figure.swing(_cut, _act_time / CUT_TIME)
		State.DODGE:
			if _loaded:
				_stride(dt)
			else:
				figure.dodge(_act_time / DODGE_TIME)
		State.HANG:
			var reach := Vector3.ZERO
			if _target != null and _stick.length() > 0.3:
				reach = inside * _target.at(_target_at) - Vector3.UP * 1.4
			figure.hang(inside * _hold.at(_grip), _crawl, reach, _hold.top)
		State.ARC:
			var edge: Vector3 = inside * _arc_edge
			var t: float = _arc_share()
			match _arc_kind:
				Arc.LEAP:
					figure.leap(-1.0 if _arc_time < 0.0 else t, edge)
				Arc.MANTLE:
					figure.mantle(t, edge)
				Arc.LOWER:
					figure.mantle(1.0 - t, edge)
				Arc.VAULT:
					figure.mantle(lerpf(0.4, 1.0, t), edge)
				Arc.HOP:
					figure.fly(lerpf(4.0, -4.0, t))


func _stride(dt: float) -> void:
	var ground := Vector2.ZERO
	if _stand:
		var ahead: Vector3 = _ahead(_face)
		ground = Vector2(_grade(ahead), _grade(Vector3(-ahead.z, 0, ahead.x))).clampf(-0.9, 0.9)
	figure.walk(dt, Vector2(velocity.x, velocity.z).length(), _bank, ground, _loaded)


func _make_mark() -> void:
	_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var line := BoxMesh.new()
	line.size = Vector3(1, 0.05, 0.05)
	line.material = _ink
	_mark.mesh = line
	var drop := CylinderMesh.new()
	drop.top_radius = 0.11
	drop.bottom_radius = 0.0
	drop.height = 0.2
	drop.radial_segments = 4
	drop.rings = 1
	drop.material = _ink
	_pin.mesh = drop
	for part: MeshInstance3D in [_mark, _pin]:
		part.top_level = true
		part.visible = false
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(part)


## Lines the edge a jump would take. Grey while a carried stone keeps the hands full.
func _show_mark() -> void:
	_mark.visible = _target != null
	_pin.visible = _mark.visible
	if _target == null:
		return
	var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006)
	_ink.albedo_color = Color(0.45, 0.43, 0.4, 0.55) if _loaded else Color(1.0, 0.84, 0.42, 0.7 + 0.3 * pulse)
	var half: float = minf(_target.half, 1.3)
	var middle: float = clampf(_target_at, half - _target.half, _target.half - half)
	var lift: Vector3 = _target.out * 0.05 + Vector3.UP * 0.03
	var line: Vector3 = _target.at(middle + half) - _target.at(middle - half)
	_mark.global_transform = Transform3D(Basis(line, Vector3.UP, _target.out), _target.at(middle) + lift)
	_pin.global_position = _target.at(_target_at) + lift + Vector3.UP * (0.24 + 0.05 * pulse)


## One edge to hang from: a ledge's front lip or a piece of a cliff's top.
class Hold:
	var cliff := ""
	var lip := Vector3.ZERO  # its middle
	var side := Vector3.RIGHT  # unit, flat, to the right when facing the wall
	var out := Vector3.BACK  # unit, flat, away from the wall
	var slant := 0.0  # rise per metre along `side`
	var half := 1.0
	var deep := 1.0
	var top := false
	var left := -1  # index of the edge that carries on past each end
	var right := -1

	func at(s: float) -> Vector3:
		return lip + side * s + Vector3.UP * slant * s

	## Where hands would go to be closest to `p`.
	func nearest(p: Vector3) -> float:
		var room: float = maxf(half - GRIP, 0.0)
		return clampf((p - lip).dot(side), -room, room)


class Wall:
	var box := AABB()
	var holds: Array = []
