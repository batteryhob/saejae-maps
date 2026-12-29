extends RefCounted
## D's visual layer. Bake the reviewed, static shore once, after the map is
## playable. Only the map's own water model determines the level and the flow.
const CACHE := "res://art/shared/hydro/d_water.res"
const STEP := 0.39
const BANDS := 14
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


static func install(parent: Node3D, stage) -> void:
	var model := River.new()
	model.name = "Yeoul"
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.player = stage.player
	model.mask = load("res://art/d/site/site.res")
	model.bounds = stage.data.bounds
	var mesh: ArrayMesh = load(CACHE) if ResourceLoader.exists(CACHE) else _build(preload("res://src/geo/water.gd").of(stage))
	if not mesh or not mesh.has_meta("pools") or mesh.get_meta("pools").size() != 2:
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
			mat.set_shader_parameter("pools", mesh.get_meta("pools"))
			model.cover(mesh.surface_get_arrays(i))
		else:
			if key == "pearls":
				mat.set_shader_parameter("kind", 1)
			model.paints.append(mat)
		model.set_surface_override_material(i, mat)
	parent.add_child(model)


static func bake(water, path: String) -> Error:
	var mesh := _build(water)
	if not mesh:
		return ERR_INVALID_DATA
	return ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)


static func _build(water) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var river := Surface.new()
	var sheet := Surface.new()
	var mist := Surface.new()
	var pearls := Surface.new()
	var pools := PackedVector4Array()
	var count := 0
	for branch: Dictionary in water.rivers():
		for reach: String in branch.reaches:
			if not _course(water, reach, river):
				push_error("Unable to follow D waterline " + reach)
				return null
			count += 1
	for fall: Dictionary in water.falls():
		# Store on the baked surface, using the receiving channel's span.
		# Both the cliff and the short southern slide generate recirculation.
		var below: Dictionary = water.sections(fall.to)[0]
		var radius := minf(1.42 * fall.width, 0.57 * below.width)
		var center: Vector3 = fall.foot + below.dir * (0.26 * radius)
		pools.append(Vector4(center.x, center.y, center.z, radius))
		if fall.wall.is_empty():
			_slide(water, fall, river)
		else:
			_curtain(water, fall, sheet, mist, pearls)
	if count != 6 or water.falls().size() != 2 or sheet.points.is_empty():
		push_error("Recheck D water plan before installing art")
		return null
	river.emit(mesh, "channel")
	sheet.emit(mesh, "fall")
	mist.emit(mesh, "spray")
	pearls.emit(mesh, "pearls")
	mesh.set_meta("pools", pools)
	print("D WATER ", count, " reaches, ", water.falls().size(), " drops, ", river.points.size(), " river vertices")
	return mesh


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


# Include the thin margin outside the surveyed section. In a confluence,
# stop the tributary at its own margin instead of jumping to the far bank.
static func _bank(water, p: Vector2, mid: Vector2) -> Vector2:
	var margin := p + mid.direction_to(p) * 0.25
	var low := mid
	var high := margin
	for i in 8:
		var q := high if i == 0 else low.lerp(high, 0.5)
		var sample: Dictionary = water.at(q.x, q.y)
		if sample.get("wet", false) and sample.kind != "fall":
			low = q
			if i == 0:
				break
		else:
			high = q
	return low


static func _course(water, id: String, river: Surface) -> bool:
	var cuts: Array = water.sections(id)
	var path: PackedVector3Array = water.flowline(id, STEP)
	var cur := 0
	for n in cuts.size() - 1:
		var a: Dictionary = cuts[n]
		var b: Dictionary = cuts[n + 1]
		var steps := maxi(1, ceili(_flat(a.center).distance_to(_flat(b.center)) / STEP))
		for k in range(0 if n == 0 else 1, steps + 1):
			if cur >= path.size():
				return false
			var t := float(k) / steps
			var p := path[cur]
			var mid := _flat(p)
			var right := _bank(water, _flat(a.right).lerp(_flat(b.right), t), mid)
			var left := _bank(water, _flat(a.left).lerp(_flat(b.left), t), mid)
			var run := lerpf(a.run, b.run, t)
			var speed := lerpf(a.speed, b.speed, t)
			for i in BANDS + 1:
				var u := 2.0 * i / BANDS - 1.0
				var q := mid.lerp(left if u > 0.0 else right, absf(u))
				var sample: Dictionary = water.at(q.x, q.y)
				var h := float(sample.surface) if sample.get("wet", false) and sample.kind != "fall" else p.y
				var depth := maxf(h - sample.get("ground", h), 0.0)
				var v := Vector3(q.x, h, q.y)
				# World depth testing clips the small exposed bars in a section.
				river.point(v, Vector2(u, run), Vector2(depth, speed))
			if cur > 0:
				river.row(BANDS)
			cur += 1
	return cur == path.size()


static func _slide(water, fall: Dictionary, river: Surface) -> void:
	var steps := ceili(fall.length / 0.14)
	for k in steps + 1:
		var t := float(k) / steps
		var drop: Dictionary = water.fall_at(fall.id, t * fall.length)
		var across: Vector3 = Vector3.UP.cross(drop.dir).normalized()
		for i in BANDS + 1:
			var u := 2.0 * i / BANDS - 1.0
			var p: Vector3 = drop.pos + across * u * fall.width * 0.50
			river.point(p, Vector2(u, drop.run), Vector2(0.13, 1.7 + 0.5 * sin(t * PI)))
		if k > 0:
			river.row(BANDS)


static func _curtain(water, fall: Dictionary, sheet: Surface, mist: Surface, pearls: Surface) -> void:
	var lip: Dictionary = fall.line[1]
	var edge: Vector3 = lip.wet[1] - lip.wet[0]
	var across := Vector3(edge.x, 0.0, edge.z).normalized()
	var out := across.cross(Vector3.UP)
	var count := ceili(fall.length * 2.0)
	# Offset, width fraction, distance from granite, stroke phase.
	for branch: Vector4 in [Vector4(0, 1, 0.29, 0.13), Vector4(-0.41, 0.34, 0.71, 0.57),
			Vector4(0.38, 0.49, 0.90, 0.83), Vector4(-0.19, 0.21, 1.08, 0.31)]:
		var width: float = fall.width * branch.y
		var bands := maxi(4, ceili(width * 6.0))
		for k in count + 1:
			var d: float = k * fall.length / count
			var drop: Dictionary = water.fall_at(fall.id, d)
			var descent: float = maxf(0.0, fall.top.y - drop.pos.y)
			var t := sqrt(descent / fall.drop)
			var lip_mix := smoothstep(lip.run - 1.15, lip.run + 1.4, d)
			var direction: Vector3 = drop.pos
			direction += out * branch.z * lip_mix
			var scale := 1.0 + 0.42 * t
			for i in bands + 1:
				var a := float(i) / bands
				var x: float = (a - 0.5) * width + branch.x * fall.width
				var wave := sin(4.6 * x + 7.5 * t + 16.0 * branch.w)
				var p := direction + across * scale * x
				p += out * (0.084 * wave * lip_mix)
				# Lift the runnel slightly at its seam. Start separate sheets
				# only as the wet mass rolls over the rock face.
				p.y += (0.012 + branch.z * 0.06) * (1.0 - lip_mix)
				sheet.point(p, Vector2(a, t), Vector2(branch.w, width))
			if k > 0:
				sheet.row(bands)
	impact(mist, pearls, fall.foot, across, out, fall.width, 80105)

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
