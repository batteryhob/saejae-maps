extends Node3D
## The climber on screen. Faces -Z, feet at the origin.
##
## A pose is eight vectors: where the hands and ankles are, plus hip, trunk and head offsets.
## Each frame one stance function writes `goal`, then `settle` eases `now` to it and bends
## the limbs to fit, so hands land on the real lip whatever the height of the ledge.

enum { HIP, TRUNK, HEAD, HAND_R, HAND_L, FOOT_R, FOOT_L, TOES, SLOTS }

const IVORY := Color(0.93, 0.89, 0.79)
const INDIGO := Color(0.17, 0.26, 0.37)
const LINEN := Color(0.8, 0.74, 0.62)
const PERSIMMON := Color(0.83, 0.35, 0.18)
const INK := Color(0.12, 0.1, 0.11)
const SKIN := Color(0.94, 0.76, 0.6)
const STRAW := Color(0.69, 0.55, 0.32)
const WOOD := Color(0.52, 0.35, 0.2)

const HIPS := Vector3(0, 0.9, 0)
const SHOULDER := Vector3(0.18, 0.45, 0)  # from the hips, right side
const NECK := Vector3(0, 0.52, 0)
const ARM := 0.29  # both halves
const LEG := 0.42  # both halves
const ANKLE := 0.08
const BALL := [
	Vector2(0, -1), Vector2(0.38, -0.92), Vector2(0.71, -0.71), Vector2(0.92, -0.38), Vector2(1, 0),
	Vector2(0.92, 0.38), Vector2(0.71, 0.71), Vector2(0.38, 0.92), Vector2(0, 1),
]
const TAIL := 6  # points along the headband's loose end
const LINK := 0.085

## Yaw and pitch of the head away from the body's heading.
var look := Vector2.ZERO
## Holds whatever is being carried.
var hand := Node3D.new()
var armed := false

var goal := PackedVector3Array()
var now := PackedVector3Array()

var _model := Node3D.new()
var _torso: MeshInstance3D
var _head: MeshInstance3D
var _sword: MeshInstance3D
var _arms: Array[Node3D] = []
var _forearms: Array[Node3D] = []
var _thighs: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _skirt: Array[Node3D] = []  # front right, front left, back right, back left
var _silk := ImmediateMesh.new()
var _dust := CPUParticles3D.new()
var _blade := Vector3.DOWN  # where the drawn sword points
var _stance := ""
var _since := 9.0
var _beat := 0.0  # stride, right foot furthest forward at 0
var _clock := 0.0
var _sink := 0.0  # landing give, metres
var _spin := 0.0  # forward roll, radians
var _tail := PackedVector3Array()
var _tail_speed := PackedVector3Array()


func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	goal.resize(SLOTS)
	now.resize(SLOTS)
	add_child(_model)
	_model.add_child(hand)
	_build()
	walk(0.0, 0.0, 0.0, Vector2.ZERO, false)
	now = goal.duplicate()
	_solve(0.0)


# Stances. Call one per frame, then optionally one of the overlays, then `settle`.

## `ground` is the rise per metre ahead and to the right.
func walk(dt: float, speed: float, bank: float, ground: Vector2, loaded: bool) -> void:
	_enter("walk")
	var move: float = clampf(speed / 1.5, 0.0, 1.0)
	var run: float = smoothstep(2.4, 5.8, speed)
	var cycle: float = 0.9 + 0.34 * speed  # metres per two steps
	_beat = fposmod(_beat + TAU * speed / cycle * dt, TAU)
	var stride: float = cycle / TAU * move  # planted feet then match the ground's speed
	var sway: float = cos(_beat) * move
	var breath: float = sin(_clock * 1.8) * (1.0 - move)
	goal[HIP] = Vector3(0, -0.02 - 0.05 * run + 0.026 * move * cos(_beat * 2.0) + 0.006 * breath, 0)
	goal[TRUNK] = Vector3(-0.03 - 0.22 * run - ground.x * 0.3 * move, -0.15 * sway, bank)
	for side in 2:
		var out: float = 1.0 - 2.0 * side
		var a: float = _beat + PI * side
		var ahead: float = cos(a)
		var lift: float = maxf(-sin(a), 0.0)
		var z: float = -stride * ahead + (1.0 - move) * 0.05 * -out
		var x: float = lerpf(0.12, 0.08, run) * out
		var y: float = ANKLE + lift * move * (0.09 + 0.1 * run + 0.24 * run * maxf(-ahead, 0.0))
		goal[FOOT_R + side] = Vector3(x, y - z * ground.x + x * ground.y, z)
		goal[TOES][side] = atan(ground.x) + move * (0.25 * maxf(ahead, 0.0) - lift * maxf(-ahead, 0.0) * (0.4 + 0.8 * run))
		var easy := Vector3(0.26 * out, 0.83, -0.04 + 0.17 * ahead * move)
		var pump: Vector3 = Vector3(0.17 * out, 1.2, -0.35).lerp(Vector3(0.28 * out, 0.98, 0.2), ahead * 0.5 + 0.5)
		goal[HAND_R + side] = easy.lerp(pump, run)
		if loaded:
			goal[HAND_R + side] = Vector3(0.17 * out, 1.06 + goal[HIP].y, -0.36)
	if loaded:
		goal[TRUNK].x += 0.1
	_face_look()


func fly(vy: float) -> void:
	_enter("fly")
	var up: float = clampf(vy / 10.0 + 0.5, 0.0, 1.0)
	goal[HIP] = Vector3(0, 0.02, 0)
	goal[TRUNK] = Vector3(lerpf(-0.12, -0.2, up), 0, 0)
	for side in 2:
		var out: float = 1.0 - 2.0 * side
		goal[HAND_R + side] = Vector3(0.5 * out, 1.5, 0.02).lerp(Vector3(0.36 * out, 1.2, -0.2), up)
	goal[FOOT_R] = Vector3(0.12, 0.2, -0.14).lerp(Vector3(0.1, 0.42, -0.2), up)
	goal[FOOT_L] = Vector3(-0.14, 0.12, 0.14).lerp(Vector3(-0.1, 0.12, 0.24), up)
	goal[TOES] = Vector3(-0.35, -0.6, 0)
	_face_look()


## `lip` is the held edge in body space. `crawl` is the hand-over-hand phase.
## `reach` points at the ledge a jump would take, or is zero. `flush` means wall under the lip.
func hang(lip: Vector3, crawl: float, reach: Vector3, flush: bool) -> void:
	_enter("hang")
	goal[HIP] = Vector3(0, clampf(lip.y - 1.8, -0.35, 0.0) + 0.012 * sin(_clock * 1.7), -0.08)
	goal[TRUNK] = Vector3(0.06, 0, 0)
	for side in 2:
		var out: float = 1.0 - 2.0 * side
		var a: float = crawl + PI * side
		# Hands lift only mid-pass, so they lie on the rock whenever the crawl stops.
		var lift: float = 0.14 * maxf(cos(a), 0.0) * absf(sin(a))
		goal[HAND_R + side] = lip + Vector3(0.2 * out + 0.11 * sin(a), 0.03 + lift, -0.05)
		var foot := Vector3(0.12 * out, lip.y - 1.52 - 0.14 * side, lip.z + 0.07)
		if not flush:
			foot = Vector3(0.1 * out + 0.03 * sin(crawl), lip.y - 1.6 - 0.1 * side, -0.02 + 0.08 * side)
		foot.y = maxf(foot.y, ANKLE)
		goal[FOOT_R + side] = foot
	goal[TOES] = Vector3(0.5, 0.5, 0) if flush else Vector3(-0.6, -0.7, 0)
	_face_look()
	if reach != Vector3.ZERO:
		var way: Vector3 = reach.normalized()
		var side: int = 0 if way.x >= 0.0 else 1
		var out: float = 1.0 - 2.0 * side
		var shoulder: Vector3 = HIPS + goal[HIP] + Vector3(SHOULDER.x * out, SHOULDER.y, 0)
		goal[HIP] += Vector3(way.x * 0.08, 0.04, 0)
		goal[TRUNK].z = -way.x * 0.22
		goal[HAND_R + side] = shoulder + way * ARM * 1.9
		goal[HEAD] = Vector3(0.35 + way.y * 0.45, -way.x * 0.7, 0)


## `t` runs from 0 to 1 over the flight and is negative while crouching for it.
func leap(t: float, lip: Vector3) -> void:
	_enter("leap")
	if t < 0.0:
		goal[HIP] = Vector3(0, -0.24, 0.05)
		goal[TRUNK].x = -0.35
		goal[HEAD].x = 0.6
		return
	var near: float = smoothstep(0.35, 0.85, t)
	goal[HIP] = Vector3(0, 0.04 * (1.0 - near), 0)
	goal[TRUNK] = Vector3(-0.1, 0, 0)
	goal[HEAD] = Vector3(0.65, 0, 0)
	for side in 2:
		var out: float = 1.0 - 2.0 * side
		goal[HAND_R + side] = Vector3(0.24 * out, 1.72, -0.16).lerp(lip + Vector3(0.2 * out, 0.03, -0.05), near)
	goal[FOOT_R] = Vector3(0.1, 0.1, 0.2).lerp(Vector3(0.12, 0.3, -0.12), near)
	goal[FOOT_L] = Vector3(-0.1, 0.34, -0.12).lerp(Vector3(-0.12, 0.14, -0.04), near)
	goal[TOES] = Vector3(-0.8, -0.3, 0)


## Over the edge and onto the feet. Played backwards to climb down.
func mantle(t: float, lip: Vector3) -> void:
	_enter("mantle")
	var press: float = smoothstep(0.1, 0.5, t)
	var stand: float = smoothstep(0.62, 1.0, t)
	var bow: float = press * (1.0 - stand)
	goal[HIP] = Vector3(0, -0.16 * bow, 0.02 * bow)
	goal[TRUNK] = Vector3(0.05 - 0.65 * bow, 0, 0)
	goal[HEAD] = Vector3(0.45 * bow, 0, 0)
	for side in 2:
		var out: float = 1.0 - 2.0 * side
		var held: Vector3 = lip + Vector3(0.22 * out, 0.03, -0.08)
		goal[HAND_R + side] = held.lerp(Vector3(0.26 * out, 0.86, -0.06), smoothstep(0.6, 0.85, t))
	var planted: Vector3 = lip + Vector3(0.12, ANKLE, -0.16)
	goal[FOOT_R] = Vector3(0.12, 0.22, -0.16).lerp(planted, smoothstep(0.25, 0.55, t)).lerp(Vector3(0.12, ANKLE, -0.04), stand)
	goal[FOOT_L] = Vector3(-0.12, 0.12, 0.04).lerp(Vector3(-0.12, 0.3, 0.14), press).lerp(Vector3(-0.12, ANKLE, 0.05), stand)
	goal[TOES] = Vector3(0.2 * bow, -0.8 * (1.0 - stand), 0)


func dodge(t: float) -> void:
	_enter("dodge")
	_spin = TAU * smoothstep(0.02, 0.86, t)
	var tuck: float = smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.72, 1.0, t))
	goal[HIP] = Vector3(0, -0.4 * tuck, 0)
	goal[TRUNK] = Vector3(-0.2 - 0.9 * tuck, 0, 0)
	goal[HEAD] = Vector3(-0.4 * tuck, 0, 0)
	for side in 2:
		var out: float = 1.0 - 2.0 * side
		goal[HAND_R + side] = Vector3(0.26 * out, 0.9, -0.2).lerp(Vector3(0.17 * out, 0.48, -0.36), tuck)
		goal[FOOT_R + side] = Vector3(0.11 * out, ANKLE, 0.12 * out).lerp(Vector3(0.1 * out, 0.2, -0.14), tuck)
	goal[TOES] = Vector3.ZERO


# Overlays, drawn on top of `walk`.

func kick(t: float) -> void:
	var wind: float = smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(0.3, 0.42, t))
	var drive: float = smoothstep(0.3, 0.42, t) * (1.0 - smoothstep(0.6, 1.0, t))
	goal[HIP] += Vector3(0, -0.04 * wind, 0.05 * drive)
	goal[TRUNK] += Vector3(0.3 * drive - 0.12 * wind, 0.25 * wind - 0.3 * drive, 0)
	goal[FOOT_R] = goal[FOOT_R].lerp(Vector3(0.12, 0.46, 0.34), wind).lerp(Vector3(0.05, 0.62, -0.78), drive)
	goal[FOOT_L] = goal[FOOT_L].lerp(Vector3(-0.1, ANKLE, 0.02), maxf(wind, drive))
	goal[TOES].x = lerpf(goal[TOES].x, 0.9, drive)
	goal[HAND_R] = goal[HAND_R].lerp(Vector3(0.42, 1.08, 0.18), maxf(wind, drive))
	goal[HAND_L] = goal[HAND_L].lerp(Vector3(-0.4, 1.25, -0.2), maxf(wind, drive))
	_since = maxf(_since, 0.2)


## One of three cuts: across, back across, then down.
func swing(cut: int, t: float) -> void:
	var from: Vector3 = [Vector3(0.9, 0.35, 0.15), Vector3(-0.85, 0.3, -0.1), Vector3(0.12, 0.95, 0.3)][cut]
	var to: Vector3 = [Vector3(-0.75, -0.2, -0.5), Vector3(0.85, 0.05, -0.4), Vector3(0.0, -0.5, -0.85)][cut]
	var turn: float = smoothstep(0.12, 0.5, t)
	var way: Vector3 = from.normalized().slerp(to.normalized(), turn)
	var hold: float = 1.0 - smoothstep(0.7, 1.0, t)
	goal[HAND_R] = goal[HAND_R].lerp(Vector3(0.04, 1.2, -0.1) + way * 0.42, hold)
	goal[HAND_L] = goal[HAND_L].lerp(Vector3(-0.3, 1.0, 0.1), hold)
	goal[TRUNK] += Vector3(-0.12, -way.x * 0.45, 0) * hold
	goal[HIP] += Vector3(0, -0.05, -0.04) * hold
	_blade = _blade.slerp(way, hold).normalized()
	_since = maxf(_since, 0.2)


func land(strength: float) -> void:
	_sink = maxf(_sink, strength * 0.34)


## Dust where hands or feet meet rock.
func puff(at: Vector3) -> void:
	_dust.global_position = at
	_dust.restart()


func settle(dt: float) -> void:
	_clock += dt
	_since += dt
	_sink = lerpf(_sink, 0.0, 1.0 - exp(-8.0 * dt))
	goal[HIP].y -= _sink
	goal[TRUNK].x -= _sink * 0.8
	if _stance != "dodge":
		_spin = 0.0
	# Ease in on a change of stance, then track closely so strides keep their length.
	var ease_in: float = 1.0 - exp(-lerpf(12.0, 60.0, clampf(_since / 0.25, 0.0, 1.0)) * dt)
	for i in SLOTS:
		now[i] = now[i].lerp(goal[i], ease_in)
	var rest := Vector3(0.2, -0.75, -0.55)
	_blade = _blade.slerp(rest.normalized(), 1.0 - exp(-5.0 * dt)).normalized()
	_solve(dt)


func _enter(stance: String) -> void:
	if stance != _stance:
		_stance = stance
		_since = 0.0


func _face_look() -> void:
	goal[HEAD] = Vector3(clampf(look.y, -0.6, 0.85) - goal[TRUNK].x * 0.8, clampf(look.x, -1.0, 1.0) - goal[TRUNK].y, 0)


func _solve(dt: float) -> void:
	var pivot := Vector3(0, 0.5, 0)
	var roll := Basis(Vector3.RIGHT, -_spin)
	_model.transform = Transform3D(roll, pivot - roll * pivot)
	var hips: Vector3 = HIPS + now[HIP]
	var trunk := Transform3D(Basis.from_euler(now[TRUNK]), hips)
	_torso.transform = trunk
	_head.transform = trunk * Transform3D(Basis.from_euler(now[HEAD]), NECK)
	for side in 2:
		var out: float = 1.0 - 2.0 * side
		var shoulder: Vector3 = trunk * Vector3(SHOULDER.x * out, SHOULDER.y, 0)
		var palm: Vector3 = _bend(_arms[side], _forearms[side], shoulder, now[HAND_R + side], ARM, Vector3(0.7 * out, -0.4, 0.6))
		if side == 0 and armed:
			_sword.transform = Transform3D(_along(_blade), palm - _blade * 0.1)
		var joint: Vector3 = hips + Vector3(0.095 * out, -0.02, 0)
		var ankle: Vector3 = _bend(_thighs[side], _shins[side], joint, now[FOOT_R + side], LEG, Vector3(0.12 * out, 0.3, -1))
		_feet[side].transform = Transform3D(Basis(Vector3.RIGHT, now[TOES][side]), ankle)
		var knee: Vector3 = _shins[side].position
		var fore: float = atan2(joint.z - knee.z, joint.y - knee.y)
		_skirt[side].transform = Transform3D(Basis(Vector3.RIGHT, maxf(fore, 0.0) * 0.85 + 0.03), hips + Vector3(0, 0.05, 0))
		_skirt[side + 2].transform = Transform3D(Basis(Vector3.RIGHT, minf(fore, 0.0) * 0.85 - 0.08), hips + Vector3(0, 0.05, 0))
	if not armed:
		_sword.transform = trunk * Transform3D(_along(Vector3(-0.44, -0.86, 0.02).normalized()), Vector3(0.23, 0.68, 0.17))
	hand.position = (now[HAND_R] + now[HAND_L]) * 0.5
	if is_inside_tree():
		_stream(dt)


## Poses two bones of equal length from `root` toward `tip`, bending toward `pole`. Returns the end.
func _bend(upper: Node3D, lower: Node3D, root: Vector3, tip: Vector3, bone: float, pole: Vector3) -> Vector3:
	var line: Vector3 = tip - root
	var span: float = clampf(line.length(), 0.08, bone * 2.0 - 0.004)
	var way: Vector3 = line.normalized() if line.length_squared() > 0.0001 else Vector3.DOWN
	var bulge: Vector3 = (pole - way * pole.dot(way)).normalized()
	var joint: Vector3 = root + way * span * 0.5 + bulge * sqrt(maxf(bone * bone - span * span * 0.25, 0.0))
	var end: Vector3 = root + way * span
	upper.transform = _bone(root, joint, bulge)
	lower.transform = _bone(joint, end, bulge)
	return end


## A bone's mesh hangs down -Y from its joint, with `front` as its -Z side.
static func _bone(from: Vector3, to: Vector3, front: Vector3) -> Transform3D:
	var y: Vector3 = (from - to).normalized()
	var x: Vector3 = y.cross(-front).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), from)


static func _along(way: Vector3) -> Basis:
	var x: Vector3 = way.cross(Vector3.BACK if absf(way.z) < 0.9 else Vector3.UP).normalized()
	return Basis(x, way, x.cross(way))


## The headband's tails trail behind the head and show speed and falls at a glance.
func _stream(dt: float) -> void:
	var knot: Vector3 = _head.global_transform * Vector3(0, 0.18, 0.175)
	var right: Vector3 = global_transform.basis.x
	var back: Vector3 = global_transform.basis.z
	if _tail.size() != TAIL or _tail[0].distance_to(knot) > 1.5:
		_tail.resize(TAIL)
		_tail_speed.resize(TAIL)
		for i in TAIL:
			_tail[i] = knot + Vector3.DOWN * LINK * i
			_tail_speed[i] = Vector3.ZERO
	_tail[0] = knot
	var step: float = clampf(dt, 0.001, 0.034)
	for i in range(1, TAIL):
		var was: Vector3 = _tail[i]
		var gust: Vector3 = (right * sin(_clock * 2.6 + i * 0.9) + back * (0.8 + 0.5 * sin(_clock * 1.7))) * 1.6
		var speed: Vector3 = _tail_speed[i] * exp(-3.4 * step) + (gust + Vector3.DOWN * 5.0) * step
		var to: Vector3 = was + speed * step
		to = _tail[i - 1] + (to - _tail[i - 1]).normalized() * LINK
		to += back * maxf(0.03 - (to - knot).dot(back), 0.0)
		_tail_speed[i] = ((to - was) / step).limit_length(14.0)
		_tail[i] = to
	_silk.clear_surfaces()
	for strand in 2:
		var shift: float = strand - 0.5
		_silk.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in TAIL:
			var along: float = float(i) / TAIL
			var middle: Vector3 = _tail[i] + right * shift * (0.02 + 0.11 * along) + Vector3.UP * shift * 0.06 * along
			_silk.surface_set_normal(back)
			_silk.surface_add_vertex(middle - right * (0.016 + 0.012 * along))
			_silk.surface_set_normal(back)
			_silk.surface_add_vertex(middle + right * (0.016 + 0.012 * along))
		_silk.surface_end()


# Shapes.

func _build() -> void:
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 1.0
	paint.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	paint.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var line := StandardMaterial3D.new()
	line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line.albedo_color = INK
	line.cull_mode = BaseMaterial3D.CULL_FRONT
	line.grow = true
	line.grow_amount = 0.011
	paint.next_pass = line

	var oval := Transform3D(Basis.from_scale(Vector3(1.12, 1, 0.8)), Vector3.ZERO)
	var body := Clay.new()
	body.sweep([Vector2(0, -0.1), Vector2(0.14, -0.08), Vector2(0.158, 0.03), Vector2(0.144, 0.16), Vector2(0.168, 0.32), Vector2(0.158, 0.42), Vector2(0.09, 0.48), Vector2(0, 0.49)], INDIGO, oval)
	body.sweep([Vector2(0.15, 0.015), Vector2(0.17, 0.03), Vector2(0.168, 0.085), Vector2(0.148, 0.1)], PERSIMMON, oval)
	body.sweep([Vector2(0.1, 0.44), Vector2(0.108, 0.47), Vector2(0.074, 0.53), Vector2(0.055, 0.525)], IVORY, oval)
	body.sweep([Vector2(0.05, 0.46), Vector2(0.05, 0.62)], SKIN)
	_torso = _add(body, paint)

	var head := Clay.new()
	head.ball(Vector3(0.143, 0.16, 0.148), Vector3(0, 0.15, -0.012), SKIN)
	head.ball(Vector3(0.158, 0.163, 0.158), Vector3(0, 0.187, 0.022), INK)
	head.sweep([Vector2(0.05, 0.0), Vector2(0.036, 0.035), Vector2(0.055, 0.075), Vector2(0.044, 0.12), Vector2(0, 0.14)], INK, Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0, 0.335, 0.025)))
	head.sweep([Vector2(0.04, 0.012), Vector2(0.047, 0.024), Vector2(0.04, 0.042)], PERSIMMON, Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0, 0.335, 0.025)))
	head.sweep([Vector2(0.15, -0.02), Vector2(0.166, -0.016), Vector2(0.166, 0.02), Vector2(0.15, 0.024)], PERSIMMON, Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(0, 0.197, 0.014)))
	head.ball(Vector3(0.034, 0.028, 0.022), Vector3(0, 0.18, 0.18), PERSIMMON)
	for side: float in [-1.0, 1.0]:
		head.ball(Vector3(0.013, 0.023, 0.008), Vector3(0.05 * side, 0.137, -0.152), INK)
		head.ball(Vector3(0.018, 0.034, 0.024), Vector3(0.143 * side, 0.14, 0.0), SKIN)
	_head = _add(head, paint)

	for side in 2:
		var arm := Clay.new()
		arm.sweep([Vector2(0, -0.32), Vector2(0.056, -0.3), Vector2(0.066, -0.16), Vector2(0.074, -0.03), Vector2(0.05, 0.05), Vector2(0, 0.07)], IVORY)
		_arms.append(_add(arm, paint))
		var forearm := Clay.new()
		forearm.sweep([Vector2(0.03, -0.18), Vector2(0.078, -0.235), Vector2(0.084, -0.222), Vector2(0.07, -0.1), Vector2(0.056, 0.01), Vector2(0, 0.055)], IVORY)
		forearm.ball(Vector3(0.036, 0.058, 0.042), Vector3(0, -0.262, 0), SKIN)
		_forearms.append(_add(forearm, paint))
		var thigh := Clay.new()
		thigh.sweep([Vector2(0, -0.48), Vector2(0.066, -0.45), Vector2(0.09, -0.3), Vector2(0.1, -0.1), Vector2(0.07, 0.03), Vector2(0, 0.06)], LINEN)
		_thighs.append(_add(thigh, paint))
		var shin := Clay.new()
		shin.sweep([Vector2(0.05, -0.25), Vector2(0.076, -0.22), Vector2(0.09, -0.12), Vector2(0.078, 0.0), Vector2(0, 0.06)], LINEN)
		shin.sweep([Vector2(0.036, -0.43), Vector2(0.044, -0.38), Vector2(0.06, -0.24), Vector2(0.05, -0.2)], IVORY)
		_shins.append(_add(shin, paint))
		var foot := Clay.new()
		foot.ball(Vector3(0.05, 0.042, 0.125), Vector3(0, -0.036, -0.05), STRAW)
		_feet.append(_add(foot, paint))

	# Four coat tails, hinged at the waist so the knees push them aside.
	for arc: Vector2 in [Vector2(1.62, 3.06), Vector2(3.22, 4.66), Vector2(0.06, 1.52), Vector2(4.76, 6.22)]:
		var tail := Clay.new()
		tail.sweep([Vector2(0.262, -0.4), Vector2(0.215, -0.2), Vector2(0.163, 0.0)], INDIGO, oval, arc.x, arc.y, 5)
		_skirt.append(_add(tail, paint))

	var sword := Clay.new()
	sword.sweep([Vector2(0, -0.01), Vector2(0.017, 0.0), Vector2(0.015, 0.2)], PERSIMMON)
	sword.sweep([Vector2(0.024, 0.2), Vector2(0.024, 0.22), Vector2(0.019, 0.24), Vector2(0.019, 0.84), Vector2(0.01, 0.92), Vector2(0, 0.93)], WOOD)
	_sword = _add(sword, paint)

	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = PERSIMMON
	cloth.roughness = 1.0
	cloth.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	cloth.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var silk := MeshInstance3D.new()
	silk.mesh = _silk
	silk.material_override = cloth
	silk.top_level = true
	silk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(silk)

	var mote := SphereMesh.new()
	mote.radius = 0.07
	mote.height = 0.14
	mote.radial_segments = 6
	mote.rings = 3
	var haze := StandardMaterial3D.new()
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.albedo_color = Color(0.86, 0.8, 0.68)
	mote.material = haze
	var fade := Curve.new()
	fade.add_point(Vector2(0, 0.7))
	fade.add_point(Vector2(0.25, 1.0))
	fade.add_point(Vector2(1, 0.0))
	_dust.top_level = true
	_dust.emitting = false
	_dust.one_shot = true
	_dust.amount = 9
	_dust.lifetime = 0.55
	_dust.explosiveness = 1.0
	_dust.mesh = mote
	_dust.direction = Vector3.UP
	_dust.spread = 80.0
	_dust.initial_velocity_min = 0.6
	_dust.initial_velocity_max = 1.7
	_dust.gravity = Vector3(0, -1.2, 0)
	_dust.scale_amount_min = 0.5
	_dust.scale_amount_max = 1.1
	_dust.scale_amount_curve = fade
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dust)


func _add(clay: Clay, paint: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = clay.bake(paint)
	_model.add_child(node)
	return node


## Gathers several lathed shapes into one vertex-coloured surface.
class Clay:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tints := PackedColorArray()
	var order := PackedInt32Array()

	## Turns `rim`, (radius, height) pairs from the bottom up, about Y. Angle 0 is +Z, PI/2 is +X.
	func sweep(rim: Array, tint: Color, at := Transform3D.IDENTITY, from := 0.0, to := TAU, steps := 12) -> void:
		var first: int = points.size()
		var row: int = steps + 1
		var tilt: Basis = at.basis.inverse().transposed()
		for j in rim.size():
			var here: Vector2 = rim[j]
			var below: Vector2 = rim[maxi(j - 1, 0)]
			var above: Vector2 = rim[mini(j + 1, rim.size() - 1)]
			var slope: Vector2 = Vector2(above.y - below.y, below.x - above.x).normalized()
			for i in row:
				var angle: float = lerpf(from, to, float(i) / steps)
				var spoke := Vector3(sin(angle), 0, cos(angle))
				points.append(at * (spoke * here.x + Vector3.UP * here.y))
				normals.append((tilt * (spoke * slope.x + Vector3.UP * slope.y)).normalized())
				tints.append(tint)
		for j in rim.size() - 1:
			for i in steps:
				var a: int = first + j * row + i
				order.append_array(PackedInt32Array([a, a + row, a + row + 1, a, a + row + 1, a + 1]))

	func ball(size: Vector3, at: Vector3, tint: Color) -> void:
		sweep(BALL, tint, Transform3D(Basis.from_scale(size), at), 0.0, TAU, 10)

	func bake(paint: Material) -> ArrayMesh:
		var parts: Array = []
		parts.resize(Mesh.ARRAY_MAX)
		parts[Mesh.ARRAY_VERTEX] = points
		parts[Mesh.ARRAY_NORMAL] = normals
		parts[Mesh.ARRAY_COLOR] = tints
		parts[Mesh.ARRAY_INDEX] = order
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
		mesh.surface_set_material(0, paint)
		return mesh
