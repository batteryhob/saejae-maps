extends RefCounted
## D's visual layer. bake() saves the reviewed, static shore and the game only
## loads it. Only the map's own water model determines the level and the flow.
const CACHE := "res://art/shared/hydro/d_water.res"
const Film := preload("res://art/shared/hydro/film.gd")
const Course := preload("res://art/shared/hydro/course.gd")
const BANDS := Course.BANDS
const SLIDE := "d_fall2" # 벽이 없는 남쪽 턱. 낙수로 끊지 않고 물길로 이어 놓는다
const LIP_OFFSET := 0.29 # 마루의 바깥쪽 두께, m
const LIP_SPEED := 1.7 # 마루에 들어오는 물살, m/s
const Bank := preload("res://art/d/fall/bank.gd")
const Shore := preload("res://art/shared/hydro/shore.gd")
const SHADERS := {
	"channel": "res://art/shared/hydro/d_channel.gdshader",
	"fall": "res://art/d/fall/fall.gdshader",
	"spray": "res://art/d/fall/spray.gdshader",
	"pearls": "res://art/d/fall/spray.gdshader"
}

class Surface:
	var points := PackedVector3Array()
	var tex := PackedVector2Array()
	var extra := PackedVector2Array()
	var indices := PackedInt32Array()

	func point(p: Vector3, uv: Vector2, uv2: Vector2) -> void:
		points.append(p)
		tex.append(uv)
		extra.append(uv2)

	func row(bands: int) -> void:
		var first := points.size() - 2 * (bands + 1)
		for a in range(first, first + bands):
			var b := a + bands + 1
			indices.append_array(PackedInt32Array([a, b, b + 1, a, b + 1, a + 1]))

	func emit(mesh: ArrayMesh, name: String) -> void:
		if indices.is_empty():
			return
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_TEX_UV] = tex
		arrays[Mesh.ARRAY_TEX_UV2] = extra
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_name(mesh.get_surface_count() - 1, name)


# A single instance locally relays focus and motion to the paint. It never
# owns a camera, collision shape, gameplay state or post-processing effect.
class Channel extends MeshInstance3D:
	var player: CharacterBody3D
	var paints: Array[ShaderMaterial] = []
	var water: ShaderMaterial

	# A footfall stays at its world-space contact. Each channel owns its own
	# ring buffer so loading a neighbouring map cannot transfer wakes.
	const LIFETIME := 0.78
	var prints := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
	var next_print := 0
	var last_step := -1
	var mask: Image
	var bounds: Rect2

	func _at_bank(point: Vector3) -> bool:
		var xz := Vector2(point.x, point.z)
		if not bounds.has_point(xz):
			return false
		# G is 0.5 at the margin. Allow half of a 50 cm cell for a wet toe.
		var uv := (xz - bounds.position) / bounds.size
		return mask.get_pixelv(Vector2i(uv * Vector2(mask.get_size()))).g >= 0.4875

	func track(delta: float, at: Vector3, pace: Vector3, step: int) -> void:
		var changed := false
		for i in prints.size():
			var mark := prints[i]
			if mark.w <= 0.0:
				continue
			mark.w = maxf(0.0, mark.w - delta / LIFETIME)
			if Vector3(mark.x,mark.y,mark.z).distance_squared_to(at) > 64.0:
				mark.w = 0.0
			prints[i] = mark
			changed = true
		pace.y = 0.0
		if step >= 0 and step != last_step and pace.length() > 0.23:
			var dir := pace.normalized()
			var toe := at + dir * minf(0.51, 0.084 * pace.length())
			toe += dir.cross(Vector3.UP) * (0.104 if step == 0 else -0.104)
			if _at_bank(toe):
				prints[next_print] = Vector4(toe.x, toe.y, toe.z, 1.0)
				next_print = (next_print + 1) % prints.size()
				changed = true
		last_step = step
		if changed:
			water.set_shader_parameter("footprints", prints)

	func _process(delta: float) -> void:
		if not is_instance_valid(player):
			return
		var at := player.global_position
		var pose := player.get_node_or_null("Skin")
		var phase = pose.get("_phase") if pose and player.is_on_floor() else null
		var step := int(float(phase) * 2.0) if phase != null else -1
		track(delta, at, player.velocity, step)
		for mat in paints:
			mat.set_shader_parameter("yeoul_focus", at + Vector3.UP * 0.96)
		water.set_shader_parameter("traveller", at)
		water.set_shader_parameter("running", minf(1.0, player.velocity.length() * 0.4) if step >= 0 else 0.0)


# D only. SummerChannel extends the class above and has a pool of its own.
# A lens under the surface used to find the back of the opaque sheet laid over the
# walker and the falls. While it is down there the channel leaves its back unpainted
# and two thin washes stand for the water instead. Above the water nothing changes.
class River extends Channel:
	const HOLD := 0.15 # the camera's ball keeps 0.2 m off the bed. Shallower water never closes over it
	const BESIDE := 0.4 # the basin runs a little past the end of the baked sheet
	var lid := TriangleMesh.new()
	var deep: ShaderMaterial

	func cover(river: Array) -> void:
		var points: PackedVector3Array = river[Mesh.ARRAY_VERTEX]
		var tex: PackedVector2Array = river[Mesh.ARRAY_TEX_UV]
		var extra: PackedVector2Array = river[Mesh.ARRAY_TEX_UV2]
		var order: PackedInt32Array = river[Mesh.ARRAY_INDEX]
		var faces := PackedVector3Array()
		var head := 0.0 # the run is negative only below a fall, and lowest where the water meets the cliff
		for n in range(0, order.size(), 3):
			var a := order[n]
			var b := order[n + 1]
			var c := order[n + 2]
			if maxf(extra[a].x, maxf(extra[b].x, extra[c].x)) > HOLD:
				faces.append(points[a])
				faces.append(points[b])
				faces.append(points[c])
				head = minf(head, tex[a].y)
		lid.create_from_faces(faces)
		for bed in [false, true]:
			var wash := ShaderMaterial.new()
			wash.shader = load("res://art/shared/hydro/d_deep.gdshader")
			wash.render_priority = 1 # after the mist and every other thin thing out in the air
			for key in ["paper", "pools"]:
				wash.set_shader_parameter(key, water.get_shader_parameter(key))
			wash.set_shader_parameter("bed", bed)
			wash.set_shader_parameter("head", head)
			wash.next_pass = deep
			deep = wash
			paints.append(wash)

	func sunk(eye: Vector3) -> bool:
		for side: Vector3 in [Vector3.ZERO, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var over := eye + side * BESIDE + Vector3.UP * 3.0
			var hit := lid.intersect_segment(over, over + Vector3.DOWN * 3.5)
			if not hit.is_empty():
				return hit.position.y > eye.y
		return false

	func _process(delta: float) -> void:
		super(delta)
		var lens := get_viewport().get_camera_3d()
		if not lens:
			return
		var under := sunk(lens.global_position)
		if under != (water.next_pass != null):
			water.next_pass = deep if under else null
			water.set_shader_parameter("sunk", under)


## skins는 물가를 함께 칠할 땅과 벽의 재질이다.
static func install(parent: Node3D, stage, skins: Array) -> void:
	var model := River.new()
	model.name = "Yeoul"
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.player = stage.player
	model.mask = load("res://art/d/site/site.res")
	model.bounds = stage.data.bounds
	var mesh: ArrayMesh = load(CACHE)
	if not mesh or not mesh.has_meta("feet") or mesh.get_meta("pools").size() != 2:
		model.free()
		push_error("Missing or incomplete D water mesh. Re-bake the current waterfall plan.")
		return
	model.mesh = mesh
	for i in mesh.get_surface_count():
		var key := mesh.surface_get_name(i)
		var mat := ShaderMaterial.new()
		mat.shader = load(SHADERS[key])
		mat.set_shader_parameter("paper", load("res://art/shared/hanji.png"))
		if key == "channel":
			model.water = mat
			mat.set_shader_parameter("footprints", model.prints)
			for key_ in ["pools", "feet", "jets"]:
				mat.set_shader_parameter(key_, mesh.get_meta(key_))
			var river := mesh.surface_get_arrays(i)
			model.cover(river)
			mat.render_priority = -2 # 물 밑에 비치는 바닥과 땅의 먹선(-4) 다음, 물 앞에 선 것의 먹선(-1)과 낙수의 앞이다
			var shore := Shore.new(stage.data.bounds)
			shore.read(river[Mesh.ARRAY_VERTEX], river[Mesh.ARRAY_TEX_UV], Course.SHORE)
			shore.dress(skins + [mat])
		else:
			if key == "pearls":
				mat.set_shader_parameter("kind", 1)
			model.paints.append(mat)
		model.set_surface_override_material(i, mat)
	parent.add_child(model)


## 물길을 실제 지면에 맞춰 구워 path에 적는다. stage는 연 맵이다. 벼랑 위의 바위는 충돌면에서 읽으므로 맵이 놀 수 있게 된 다음 부른다.
static func bake(stage, water, path: String) -> Error:
	var mesh := _build(stage, water)
	if not mesh:
		return ERR_INVALID_DATA
	return ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)


static func _build(stage, water) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var river := Film.new()
	var sheet := Surface.new()
	var mist := Surface.new()
	var pearls := Surface.new()
	var pools := PackedVector4Array()
	var feet := PackedVector4Array()
	var jets := PackedVector4Array()
	var course := Course.new()
	course.through = PackedStringArray([SLIDE])
	course.ledge = 0 # 벼랑 위는 _apron이 측량한 바닥(Bank.channel)을 따라간다. 끝줄을 더 당기면 그 사이의 바위가 물 위로 드러난다
	course.lay(water, stage.ground, stage.data.bounds, river)
	_turn(river)
	# 붓은 물길마다 상류에서 잰 미터를 탄다. 절벽에서 떨어지는 물만 아래 소의 측선에서 새로 시작한다.
	for id: String in course.heads:
		var rows: Array[Course.Row] = course._rows[id]
		for row in rows:
			for i in BANDS + 1:
				river.tex[row.first + i].y -= course._starts[id]
			row.run -= course._starts[id]
	var crest := PackedFloat32Array()
	for fall: Dictionary in water.falls():
		# Store on the baked surface, using the receiving channel's span.
		# Both the cliff and the short southern slide generate recirculation.
		var below: Dictionary = water.sections(fall.to)[0]
		var radius := minf(1.42 * fall.width, 0.57 * below.width)
		var center: Vector3 = fall.foot + below.dir * (0.26 * radius)
		pools.append(Vector4(center.x, center.y, center.z, radius))
		# 물이 때리는 줄. 절벽의 물은 떨어지며 반쯤 더 벌어지고, 남쪽 턱의 물은 물길의 폭 그대로 든다.
		var side: Vector3 = Vector3.UP.cross(below.dir).normalized()
		feet.append(Vector4(fall.foot.x, below.surface, fall.foot.z, 0.5 * (1.42 * fall.width if not fall.wall.is_empty() else minf(fall.width, below.width))))
		jets.append(Vector4(side.x, side.z, clampf(0.45 + 0.05 * fall.drop, 0.5, 2.4), 0.6))
		if not fall.wall.is_empty():
			crest = _curtain(stage, water, fall, river, course.ends[fall.from], sheet, mist, pearls)
	if course.names.size() != 6 or water.falls().size() != 2 or sheet.points.is_empty():
		push_error("Recheck D water plan before installing art")
		return null
	_emit(river, crest, mesh)
	sheet.emit(mesh, "fall")
	mist.emit(mesh, "spray")
	pearls.emit(mesh, "pearls")
	mesh.set_meta("pools", pools)
	mesh.set_meta("feet", feet)
	mesh.set_meta("jets", jets)
	print("D WATER ", course.names.size(), " reaches, ", water.falls().size(), " drops, ", river.points.size(), " river vertices")
	return mesh


## course.gd는 왼쪽 물가부터 놓는다. 낙수와 입술은 오른쪽에서 왼쪽으로 재므로 줄마다 뒤집어 같은 차례로 맞춘다.
static func _turn(river: Film) -> void:
	for first in range(0, river.points.size(), BANDS + 1):
		for n in BANDS / 2 + 1:
			var a := first + n
			var b := first + BANDS - n
			var p := river.points[a]
			river.points[a] = river.points[b]
			river.points[b] = p
			var u := river.tex[a]
			river.tex[a] = Vector2(-river.tex[b].x, river.tex[b].y)
			river.tex[b] = Vector2(-u.x, u.y)
			var e := river.extra[a]
			river.extra[a] = river.extra[b]
			river.extra[b] = e
			for k in 4:
				var note := river.notes[a * 4 + k]
				river.notes[a * 4 + k] = river.notes[b * 4 + k]
				river.notes[b * 4 + k] = note


## CUSTOM0은 마루에 이른 몫, CUSTOM1은 film.gd의 [반폭, 흰 물, 0, 지울 몫]이다.
static func _emit(river: Film, crest: PackedFloat32Array, mesh: ArrayMesh) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = river.points
	arrays[Mesh.ARRAY_TEX_UV] = river.tex
	arrays[Mesh.ARRAY_TEX_UV2] = river.extra
	crest.resize(river.points.size())
	arrays[Mesh.ARRAY_CUSTOM0] = crest
	arrays[Mesh.ARRAY_CUSTOM1] = river.notes
	arrays[Mesh.ARRAY_INDEX] = river.indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
		(Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
	mesh.surface_set_name(mesh.get_surface_count() - 1, "channel")


# The surveyed approach is still shallow running water. Follow each bank
# from the last river section to the cliff, then turn the same edge down.
# 물길의 줄은 물가로 갈수록 촘촘하고 낙수의 줄은 고르다. 입술까지 가는 동안 가로를 고르게 편다.
# 측량한 물은 벼랑의 덮개 바위 앞에서 끝난다. 그 위로는 바위의 윗면을 재고, 수면은 입술에서 거슬러 오르며 정해 얇은 막으로 바위를 덮는다.
static func _apron(stage, fall: Dictionary, river: Film, last: Course.Row, across: Vector3, out: Vector3) -> PackedFloat32Array:
	var lip: Dictionary = fall.line[1]
	var goal: Vector3 = lip.pos + out * LIP_OFFSET
	var from := river.points[last.first + BANDS / 2]
	var long := Vector2(goal.x - from.x, goal.z - from.z).length()
	var steps := ceili(long / 0.45)
	var rows: Array[PackedVector3Array] = []
	var lanes: Array[PackedFloat32Array] = []
	var tops: Array[PackedFloat32Array] = []
	for k in steps + 1:
		var t := float(k) / steps
		var bend := smoothstep(0.0, 0.42, t) * (1.0 - smoothstep(0.73, 1.0, t))
		var bed := Bank.channel((from.lerp(goal, t) - Bank.ORIGIN).dot(Bank.OUT))
		var row := PackedVector3Array()
		var lane := PackedFloat32Array()
		var top := PackedFloat32Array()
		for i in BANDS + 1:
			var even := 2.0 * i / BANDS - 1.0
			var u := lerpf(river.tex[last.first + i].x, even, t)
			var p := river.points[last.first + i].lerp(goal + across * (even * fall.width * 0.5), t)
			p += Bank.TAN * ((bed.x + u * bed.y * 0.5 - (p - Bank.ORIGIN).dot(Bank.TAN)) * bend)
			row.append(p)
			lane.append(u)
			top.append(_top(stage, p))
		rows.append(row)
		lanes.append(lane)
		tops.append(top)
	var level := PackedFloat32Array()
	level.resize(steps + 1)
	level[steps] = goal.y
	for k in range(steps - 1, -1, -1):
		var core := Array(tops[k].slice(5, 12))
		core.sort()
		level[k] = clampf(core[3] + 0.09, level[k + 1] + 0.003, last.up)
	level[0] = last.up
	var crest := PackedFloat32Array()
	crest.resize(river.points.size())
	var before := last.first
	for k in range(1, steps + 1):
		var t := float(k) / steps
		var half := rows[k][0].distance_to(rows[k][BANDS]) * 0.5
		var step := maxf(rows[k][BANDS / 2].distance_to(rows[k - 1][BANDS / 2]), 0.1)
		var white := maxf(lerpf(last.white, 0.55, t), smoothstep(0.06, 0.5, (level[k - 1] - level[k]) / step))
		white = maxf(white, smoothstep(0.7, 1.0, t))
		for i in BANDS + 1:
			var u := lanes[k][i]
			var p := rows[k][i]
			if k < steps:  # 가장자리는 바위로 잦아들고, 물보다 높은 바위는 그대로 드러난다. 턱 앞에서 바위가 먼저 숙어도 물은 거슬러 오르지 않는다
				p.y = minf(level[k], tops[k][i] + 0.34 * (1.0 - 0.85 * smoothstep(0.62, 1.0, absf(u))))
				if absf(u) < 0.45 and tops[k][i] < level[k] + 0.05:
					p.y = maxf(p.y, tops[k][i] + 0.03)
				if absf(u) < 0.97:
					p.y = maxf(p.y, goal.y + 0.003 * (steps - k))
			# The shelf covers the plunge pool in XZ. Carry its shallow film
			# over the rock instead of sampling the pool 72 metres below.
			var depth := clampf(p.y - tops[k][i], 0.0, 0.16) if k < steps else 0.12 * (1.0 - smoothstep(0.68, 1.0, absf(u)))
			river.point(p, Vector2(u, last.run + long * t), Vector2(depth, lerpf(last.speed, LIP_SPEED, smoothstep(0.0, 1.0, t))),
				Vector4(half, white, 0.0, 0.0))
			crest.append(smoothstep(0.62, 1.0, t))
		river.join(before, BANDS)
		before = river.points.size() - BANDS - 1
	return crest


## 벼랑 위에 덮인 바위의 높이. 지면은 72 m 아래의 바닥을 돌려주므로 충돌면을 위에서 잰다.
static func _top(stage, p: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 2.5, 1)
	var hit: Dictionary = stage.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position.y if not hit.is_empty() else p.y - 0.1


static func _curtain(stage, water, fall: Dictionary, river: Film, last: Course.Row,
		sheet: Surface, mist: Surface, pearls: Surface) -> PackedFloat32Array:
	var lip: Dictionary = fall.line[1]
	var edge: Vector3 = lip.wet[1] - lip.wet[0]
	var across := Vector3(edge.x, 0.0, edge.z).normalized()
	var out := across.cross(Vector3.UP)
	var crest := _apron(stage, fall, river, last, across, out)
	var count := ceili((fall.length - lip.run) * 2.0)
	# 첫 칸만 낙하 시간 기준으로 잘게 나눈다. 원래 측선은 턱 바로 아래에서
	# 암벽 안쪽으로 꺾이므로, 물은 먼저 수평으로 나갔다가 서서히 벽을 따른다.
	var stations := PackedFloat32Array()
	for k in range(1, 6):
		stations.append(pow(k / 6.0, 2.0))
	for k in range(1, count + 1):
		stations.append(k)
	var first := river.points.size() - BANDS - 1
	# Offset, width fraction, distance from granite, stroke phase.
	for branch: Vector4 in [Vector4(0, 1, LIP_OFFSET, 0.13), Vector4(-0.41, 0.34, 0.71, 0.57),
			Vector4(0.38, 0.49, 0.90, 0.83), Vector4(-0.19, 0.21, 1.08, 0.31)]:
		var width: float = fall.width * branch.y
		var bands := BANDS if branch.y == 1.0 else maxi(4, ceili(width * 6.0))
		# Secondary ribbons peel away below the crest, inside the main sheet.
		var margin := 0.5 * (1.0 - branch.y)
		var center := 0.5 + clampf(branch.x, -margin, margin)
		for i in bands + 1:
			var a := float(i) / bands
			var p: Vector3
			if branch.y == 1.0:
				p = river.points[first + i]
			else:
				var lane := center + (a - 0.5) * branch.y
				p = river.points[first].lerp(river.points[first + BANDS], lane)
			sheet.point(p, Vector2(a, 0.0), Vector2(branch.w, width))
		for k in stations:
			var d := lerpf(lip.run, fall.length, k / count)
			var drop: Dictionary = water.fall_at(fall.id, d)
			var h: float = lip.pos.y - drop.pos.y
			var t := sqrt(clampf(h / (lip.pos.y - fall.foot.y), 0.0, 1.0))
			var travel := LIP_SPEED * sqrt(2.0 * maxf(h, 0.0) / 9.81)
			var roll: Vector3 = lip.pos + out * (LIP_OFFSET + 0.45 * tanh(travel / 0.45))
			roll.y = drop.pos.y
			var core := roll.lerp(drop.pos + out * LIP_OFFSET, smoothstep(1.7, 16.0, h))
			# 가는 가닥도 같은 둥근 면에서 출발한 뒤에만 옆으로 갈라진다.
			var peel := smoothstep(0.8, 8.0, h)
			var scale := 1.0 + 0.42 * t * peel
			for i in bands + 1:
				var a := float(i) / bands
				var x: float = (a - 0.5) * width + lerpf(center - 0.5, branch.x, peel) * fall.width
				var wave := sin(4.6 * x + 7.5 * t + 16.0 * branch.w)
				var p := core + across * scale * x
				p += out * ((branch.z - LIP_OFFSET) * smoothstep(0.0, 6.0, h) + 0.084 * wave * smoothstep(0.0, 3.2, h))
				sheet.point(p, Vector2(a, t), Vector2(branch.w, width))
			sheet.row(bands)
	impact(mist, pearls, fall.foot, across, out, fall.width, 80105)
	return crest


# The shared splash follows the receiving bank, never the player or camera.
static func impact(mist: Surface, pearls: Surface, at: Vector3, across: Vector3,
		out: Vector3, width: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for k in 48:
		var p: Vector3 = at + across * rng.randf_range(-0.81, 0.72) * width
		p += out * rng.randf_range(0.1, 1.4) + Vector3.UP * rng.randf_range(0.05, 0.76)
		var shape := Vector2(rng.randf(), rng.randf_range(0.65, 2.7))
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			mist.point(p, corner, shape)
		mist.row(1)

	# The same ballistic glints used in the spring test. Attach them to the
	# new impact line, so they remain in the spray as the wall moves.
	for k in 392:
		var p: Vector3 = at + across * rng.randf_range(-0.74, 0.69) * width
		p += out * rng.randf_range(0.18, 1.65) + Vector3.UP * 0.04
		var shape := Vector2(rng.randf(), rng.randf_range(0.021, 0.11))
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			pearls.point(p, corner, shape)
		pearls.row(1)
