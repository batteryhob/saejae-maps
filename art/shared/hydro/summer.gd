extends RefCounted
## G · H · I. The map supplies the actual bank pairs, velocity, wet faces
## and impact points. Only the paint and the thin film over the rock live here.
const Yeoul = preload("res://art/shared/hydro/d_water.gd")
const CHANNEL = preload("res://art/shared/hydro/summer_channel.gdshader")
const CURTAIN = preload("res://art/shared/hydro/summer_fall.gdshader")
const SPRAY = preload("res://art/d/fall/spray.gdshader")
const PAPER = preload("res://art/shared/hanji.png")
const BANDS := 12
const FACE_STEP := .25
const POOLS := 4  # summer_channel.gdshader

class SummerChannel extends Yeoul.Channel:
	var survey: RefCounted

	func _at_bank(point: Vector3) -> bool:
		var cut: Dictionary = survey.at(point.x, point.z)
		return cut.get("wet", false) and cut.kind != "fall" and absf(point.y - cut.surface) < .56


func build(stage, parent: Node3D, water: RefCounted) -> void:
	var model := SummerChannel.new()
	model.name = "SummerWater"
	model.survey = water
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.player = stage.player
	var mesh := ArrayMesh.new()
	var river := Yeoul.Surface.new()
	var sheet := Yeoul.Surface.new()
	var mist := Yeoul.Surface.new()
	var pearls := Yeoul.Surface.new()
	var reaches := PackedStringArray()
	var falls := PackedStringArray()
	var pools := PackedVector4Array()
	var ends := {}
	var lips := PackedVector4Array()
	var approaches := PackedVector4Array()
	for branch: Dictionary in water.rivers():
		var run := .0
		for id: String in branch.reaches:
			var rows: Array = water.sections(id)
			_course(river, stage.ground, rows, run)
			reaches.append(id)
			run += rows[-1].run
			ends[id] = run
	for fall: Dictionary in water.falls():
		var above: Dictionary = water.sections(fall.from)[-1]
		var below: Dictionary = water.sections(fall.to)[0]
		var radius := minf(1.42 * fall.width, .57 * below.width)
		var center: Vector3 = fall.foot + below.dir * (.26 * radius)
		pools.append(Vector4(center.x, center.y, center.z, radius))
		falls.append(fall.id)
		if fall.wall.is_empty():
			_slide(river, stage.ground, fall, above, below)
		else:
			var wall: RefCounted = stage.walls[fall.wall]
			var axis: Vector3 = above.axis
			var approach: Vector3 = fall.line[1].pos - axis
			approach.y = 0.
			lips.append(Vector4(axis.x, above.surface, axis.z, .5 * fall.width))
			approaches.append(Vector4(approach.normalized().x, approach.normalized().z, approach.length(), 0.))
			var rim := sheet.points.size()
			var bands := maxi(BANDS, ceili(fall.width * 2.5))
			_fall(sheet, wall, fall, above, below, bands)
			_apron(river, stage.ground, sheet.points.slice(rim, rim + bands + 1), fall, above, ends[fall.from])
			var out := _outward(above, below)
			Yeoul.impact(mist, pearls, fall.foot, Vector3.UP.cross(out), out, fall.width, hash(fall.id))
	if pools.size() > POOLS:
		push_error("More summer drops than receiving pool uniforms")
	pools.resize(POOLS)
	lips.resize(POOLS)
	approaches.resize(POOLS)
	mesh.set_meta("reaches", reaches)
	mesh.set_meta("falls", falls)
	river.emit(mesh, "channel")
	sheet.emit(mesh, "fall")
	mist.emit(mesh, "spray")
	pearls.emit(mesh, "pearls")
	model.mesh = mesh
	model.extra_cull_margin = 12.0
	for i in mesh.get_surface_count():
		var mat := ShaderMaterial.new()
		match mesh.surface_get_name(i):
			"channel":
				mat.shader = CHANNEL
				mat.set_shader_parameter("footprints", model.prints)
				mat.set_shader_parameter("pools", pools)
				mat.set_shader_parameter("lips", lips)
				mat.set_shader_parameter("approaches", approaches)
				model.water = mat
			"fall":
				mat.shader = CURTAIN
				model.paints.append(mat)
			"spray", "pearls":
				mat.shader = SPRAY
				mat.set_shader_parameter("kind", int(mesh.surface_get_name(i) == "pearls"))
				model.paints.append(mat)
		mat.set_shader_parameter("paper", PAPER)
		model.set_surface_override_material(i, mat)
	parent.add_child(model)


# Preserve the two triangles of Water._inside. A row of extra samples along
# their common diagonal lets pigment follow the depth across wide pools without
# flattening bends or changing the surface elevation.
func _course(river, ground, rows: Array, start: float) -> void:
	var prior: Dictionary = rows[0]
	_row(river, ground, prior, prior, start)
	for i in range(1, rows.size()):
		var cut: Dictionary = rows[i]
		_row(river, ground, prior, cut, start)
		_row(river, ground, cut, cut, start)
		var a: int = river.points.size() - 3 * (BANDS + 1)
		for j in BANDS:
			var x := a + j
			var y := x + BANDS + 1
			var z := y + BANDS + 1
			if j > 0:
				river.indices.append_array(PackedInt32Array([x, y, y + 1]))
			river.indices.append_array(PackedInt32Array([x, y + 1, x + 1, y, z, z + 1]))
			if j + 1 < BANDS:
				river.indices.append_array(PackedInt32Array([y, z + 1, y + 1]))
		prior = cut


func _row(river, ground, a: Dictionary, b: Dictionary, start: float) -> void:
	var left: Vector3 = a.left
	var right: Vector3 = b.right
	left.y = a.surface
	right.y = b.surface
	for j in BANDS + 1:
		var t := float(j) / BANDS
		var point := left.lerp(right, t)
		var depth := maxf(0., point.y - ground.height(point.x, point.z))
		var run := start + lerpf(a.run, b.run, t)
		river.point(point, Vector2(t * 2. - 1., run), Vector2(depth, lerpf(a.speed, b.speed, t)))


func _outward(above: Dictionary, below: Dictionary) -> Vector3:
	var out: Vector3 = below.center - above.center
	out.y = 0.
	return out.normalized()


# Short rocky chutes have no wall. Bind both ends exactly to the adjoining
# bank pairs, then follow the surveyed bed points between them.
func _slide(river, ground, fall: Dictionary, above: Dictionary, below: Dictionary) -> void:
	var side := Vector3.UP.cross(_outward(above, below))
	for n in fall.line.size():
		var row: Dictionary = fall.line[n]
		var t: float = row.run / fall.length
		var width := lerpf(above.width, below.width, t)
		for j in BANDS + 1:
			var u := float(j) / BANDS
			var point: Vector3 = row.pos + side * (.5 - u) * width
			if n == 0 or n == fall.line.size() - 1:
				var cut := above if n == 0 else below
				point = cut.left.lerp(cut.right, u)
				point.y = cut.surface
			var depth := maxf(.0, point.y - ground.height(point.x, point.z))
			river.point(point, Vector2(u * 2. - 1., row.run), Vector2(depth, 1.7 + .5 * sin(t * PI)))
		if n > 0:
			river.row(BANDS)


# Carry the surveyed channel pigment over the cap up to the falling sheet.
# Reuse both end rows. The lip sits on a rock shelf; sampling the heightfield
# alone here would give a false depth equal to the full height of the cliff.
func _apron(river, ground, crest: PackedVector3Array, fall: Dictionary, above: Dictionary, run: float) -> void:
	var bands := crest.size() - 1
	var reach: float = fall.line[1].run
	var rows := maxi(2, ceili(reach / FACE_STEP))
	for i in rows + 1:
		var t := float(i) / rows
		var distance := reach * t
		# Negative velocity marks the channel-to-curtain span only.
		var speed := -lerpf(above.speed, 3.0, smoothstep(.0, 1., t))
		for j in bands + 1:
			var u := float(j) / bands
			var start: Vector3 = above.left.lerp(above.right, u)
			start.y = above.surface
			var end := crest[j]
			var p := end if i == rows else start.lerp(end, t)
			var side := absf(u * 2. - 1.)
			# Let the shallow margins sink into the bank.
			p.y += sin(PI * t) * (.035 - .17 * smoothstep(.64, 1., side))
			var shallow := maxf(.0, start.y - ground.height(start.x, start.z))
			var depth := lerpf(shallow, .20 - .16 * pow(side, 3.), smoothstep(.0, .45, t))
			river.point(p, Vector2(u * 2. - 1., run + distance), Vector2(depth, speed))
		if i > 0:
			river.row(bands)


# Each wall has its own bearing. Follow the actual rock profile in quarter
# metre steps. The first row is shared with the apron; the final row
# settles in the receiving pool with no visible gap behind the spray.
func _fall(sheet, wall, fall: Dictionary, above: Dictionary, below: Dictionary, bands: int) -> void:
	var out := _outward(above, below)
	var y: float = fall.line[1].pos.y
	var a: Vector3 = wall.point(fall.axis - .5, y)
	var b: Vector3 = wall.point(fall.axis + .5, y)
	var sign_u := 1. if (b - a).dot(above.right - above.left) > 0. else -1.
	var flight := sqrt(2. * fall.drop / 9.81)
	var half: float = .5 * fall.width
	for n in range(1, fall.line.size()):
		var prev: Vector3 = fall.line[n - 1].pos
		var point: Vector3 = fall.line[n].pos
		var wet: Array = fall.line[n].wet
		var radius: float = .5 * fall.width
		if wet.size() == 2:
			radius = minf(radius, wet[0].distance_to(wet[1]) * .47)
		var slices := maxi(1, ceili(absf(prev.y - point.y) / FACE_STEP)) if n > 1 else 1
		for k in range(1, slices + 1):
			var t := float(k) / slices
			var h := lerpf(prev.y, point.y, t)
			var span := lerpf(half, radius, t)
			var phase := sqrt(clampf((above.surface - h) / fall.drop, 0., 1.))
			var shift := out * .22
			if n == fall.line.size() - 1:
				shift += (point - wall.point(fall.axis, point.y)) * t
			for j in bands + 1:
				var u := float(j) * 2. / bands - 1.
				var pos: Vector3 = wall.point(fall.axis + sign_u * u * span, h) + shift
				sheet.point(pos, Vector2(u, phase), Vector2(span, flight))
			if n > 1:
				sheet.row(bands)
		half = radius
