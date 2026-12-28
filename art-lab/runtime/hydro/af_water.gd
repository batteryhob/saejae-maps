extends RefCounted
## Visual water only in the four channels reserved by the game. A has a wall
## cap above the heightfield. F drops between the two solid f_rock8 blocks.
## Neither scene has authored water levels. Do not feed this mesh into gameplay.
const Yeoul = preload("res://art/shared/hydro/d_water.gd")
const Ground = preload("res://src/geo/ground.gd")
const Paint = preload("res://art/shared/hydro/af_water.gdshader")
const REACHES := {"a": ["a_f29", "a_f28"], "f": ["f_f24", "f_f25"]}
const STEP := 0.26
const COLUMNS := [-1., -.86, -.65, -.36, 0., .36, .65, .86, 1.]

class Section:
	var p: Vector3
	var width: float
	var air := 0.0
	var foam := 0.0
	var cap := false

	func _init(pos: Vector3, radius: float):
		p = pos
		width = radius

# No gameplay level exists on these two maps. For a footfall, test a
# short segment against the actual horizontal strip, excluding the sheet.
class Stream extends Yeoul.Channel:
	var wet := {}
	var points: PackedVector3Array
	var faces: PackedInt32Array

	func prepare():
		var strip := mesh.surface_get_arrays(0)
		points = strip[Mesh.ARRAY_VERTEX]
		faces = strip[Mesh.ARRAY_INDEX]
		var marks: PackedColorArray = strip[Mesh.ARRAY_COLOR]
		for i in range(0, faces.size(), 3):
			var a := points[faces[i]]
			var b := points[faces[i+1]]
			var c := points[faces[i+2]]
			if maxf(marks[faces[i]].b,maxf(marks[faces[i+1]].b, marks[faces[i+2]].b)) > .1:continue
			var lo := Vector3i((a.min(b).min(c) / 4.).floor())
			var hi := Vector3i((a.max(b).max(c) / 4.).floor())
			for z in range(lo.z,hi.z+1):
				for x in range(lo.x,hi.x+1):
					var key := Vector2i(x,z)
					if not wet.has(key):wet[key]=[]
					wet[key].append(i)

	func _at_bank(point: Vector3) -> bool:
		var key := Vector2i(floori(point.x/4.), floori(point.z/4.))
		for i in wet.get(key, []):
			var hit = Geometry3D.segment_intersects_triangle(point+Vector3.UP*.48,point-Vector3.UP*.08,
				points[faces[i]],points[faces[i+1]],points[faces[i+2]])
			if hit != null:return true
		return false

static func install(parent: Node3D, stage) -> void:
	var id: String = stage.data.map
	if not REACHES.has(id):
		return
	var bed := {}
	for row in stage.data.floors:
		if row.kind == "stream":
			bed[row.id] = row.pts
	for key in REACHES[id]:
		if not bed.has(key):
			push_error("Missing visual water reach " + key)
			return
	var thaw := id == "a"
	var high := _channel(stage.ground, bed[REACHES[id][0]], thaw)
	var low := _channel(stage.ground, bed[REACHES[id][1]], false)
	var lip := high.back() as Section
	var pool := low.front() as Section
	# Lip, falling sheet and pool share vertex rows, including at the join.
	_connect(high, lip, pool, thaw)
	for row in low:
		row.foam = 1.0 - smoothstep(0.1, 4.3, row.p.distance_to(pool.p))
	high.append_array(low)
	var mesh := _surface(stage.ground, high)
	var impact := lip.p.lerp(pool.p, .87)
	impact.y = pool.p.y
	var out := Vector3(pool.p.x-lip.p.x, 0., pool.p.z-lip.p.z).normalized()
	var mist := Yeoul.Surface.new()
	var pearls := Yeoul.Surface.new()
	var width := minf(2.*pool.width,2.*lip.width)
	Yeoul.impact(mist, pearls, impact, Vector3.UP.cross(out), out, width, 1529 if thaw else 1541)
	mist.emit(mesh,"spray")
	pearls.emit(mesh,"pearls")
	var pigment := ShaderMaterial.new()
	pigment.shader = Paint
	pigment.set_shader_parameter("thaw", float(thaw))
	var spray := ShaderMaterial.new()
	spray.shader = preload("res://art/d/fall/spray.gdshader")
	var paper := preload("res://art/shared/hanji.png")
	var droplets := spray.duplicate() as ShaderMaterial
	droplets.set_shader_parameter("kind", 1)
	for mat: ShaderMaterial in [pigment, spray, droplets]:
		mat.set_shader_parameter("paper", paper)
	var water := Stream.new()
	pigment.set_shader_parameter("footprints",water.prints)
	var radius := minf(1.42*width,1.14*pool.width)
	var center := pool.p + out * (.26*radius)
	pigment.set_shader_parameter("eddy_pool",Vector4(center.x,center.y,center.z,radius))
	water.player = stage.player
	water.paints.append(pigment)
	water.paints.append(spray)
	water.paints.append(droplets)
	water.water = pigment
	water.name = "MountainStream"
	mesh.surface_set_material(0, pigment)
	mesh.surface_set_material(1, spray)
	mesh.surface_set_material(2, droplets)
	water.mesh = mesh
	water.prepare()
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(water)

static func _channel(ground, pts: Array, wall_end: bool) -> Array[Section]:
	var rows: Array[Section] = []
	var line := Ground.trace(pts, STEP)
	for point in line:
		var p := Vector3(point[0], point[1], point[2])
		var ledge: bool = wall_end and point[3] > line[-1][3] - 8.
		# The declared floor height runs above most of its carved trough.
		# Keep some shallows at crossings without exposing shoals on the axis.
		var bed_y: float = ground.height(p.x, p.z)
		p.y = maxf(p.y + (.18 if ledge else -.13), bed_y + .15)
		var row := Section.new(p, .5 * (point[4] + point[5]))
		row.cap = ledge
		rows.append(row)
	# Backwater at a local bump is level upstream until the bed rises again.
	for i in range(rows.size()-2, -1, -1):
		rows[i].p.y = maxf(rows[i].p.y, rows[i+1].p.y)
	return rows

static func _connect(rows: Array[Section], top: Section, foot: Section, wall: bool) -> void:
	var span := top.p - foot.p
	# Hold water on the horizontal apron before it spills over the rim.
	# In F the rock gap is narrowest immediately before the drop.
	var count := ceili((span.length()+span.y) / STEP)
	for i in range(1, count):
		var t := float(i) / count
		var rim := .31 if wall else .39
		var r := clampf((t - rim) / (.87 - rim), 0., 1.)
		var p := top.p.lerp(foot.p, t)
		p.y = lerpf(top.p.y, foot.p.y, r*r)
		var spread := lerpf(1.48, 2.45, r*r) if wall else lerpf(.68, 1.0, r*r)
		var w := lerpf(top.width, spread, smoothstep(0., .28, t))
		var row := Section.new(p, lerpf(w, foot.width, smoothstep(.87, 1., t)))
		row.air = smoothstep(.22, .39, t) * (1.-smoothstep(.85, .92, t))
		row.foam = smoothstep(.79, .88, t)
		row.cap = true
		rows.append(row)

static func _bank(ground, row: Section, side: Vector3) -> float:
	if row.cap:
		return row.width
	# Sample the true collision triangles, not a mirrored distance to a path.
	var limit := row.width + .62
	var dist := .25
	while dist < limit:
		var q := row.p + side * dist
		if ground.height(q.x, q.z) >= q.y:
			return dist + .04
		dist += .16
	return limit

static func _horizontal(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x-b.x, a.z-b.z).length()

static func _surface(ground, rows: Array[Section]) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var marks := PackedColorArray()
	var indices := PackedInt32Array()
	var run := 0.
	for i in rows.size():
		var a := rows[maxi(0, i-1)].p
		var b := rows[mini(rows.size()-1, i+1)].p
		# The drop rows are more closely spaced than the stream rows.
		# Average across 1.5 m of plan distance so the inside bank cannot
		# double back at the rock gap where the reaches change direction.
		var back := i
		var front := i
		while back > 0 and _horizontal(rows[back].p, rows[i].p) < 1.5:
			back -= 1
		while front+1 < rows.size() and _horizontal(rows[front].p, rows[i].p) < 1.5:
			front += 1
		var delta := rows[front].p - rows[back].p
		var side := Vector3(-delta.z, 0., delta.x).normalized()
		var row := rows[i]
		var left := _bank(ground, row, -side)
		var right := _bank(ground, row, side)
		var slope := clampf((a.y-b.y) / maxf(.01, a.distance_to(b)), 0., 1.)
		run += a.distance_to(row.p)
		for j in COLUMNS.size():
			var u: float = COLUMNS[j]
			var p := row.p + side * u * (left if u < 0. else right)
			var depth := .21
			if not row.cap:
				var y: float = ground.height(p.x, p.z)
				depth = p.y-y
				# Bury the outer lip where a broad flat bank or a crossing
				# doesn't intersect the surface within the reserved strip.
				if absf(u) >= 1. or i == 0 or i == rows.size()-1:
					p.y = minf(p.y, y-.04)
			var n := vertices.size()
			vertices.append(p)
			uv.append(Vector2(u, run))
			marks.append(Color(clampf(depth/.38,0.,1.), slope, row.air, row.foam))
			if i and j:
				var prev := n-COLUMNS.size()
				indices.append_array(PackedInt32Array([prev-1, prev, n, prev-1, n, n-1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = marks
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
