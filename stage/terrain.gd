extends Node3D
## Stage ground. One height grid feeds the mesh, the collider and every query,
## so height() is always the surface the player stands on.

const Shape := preload("res://stage/terrain_shape.gd")
const Cliff := preload("res://stage/terrain_cliff.gd")
const Rock := preload("res://stage/terrain_rock.gd")
const Kit := preload("res://stage/kit.gd")
const LOOK := preload("res://stage/terrain.gdshader")

const WORLD := 1
const LEDGE := 2
const CELL := Shape.CELL
const TILE := Shape.TILE
const THIN := 4  # distant tiles keep every fourth vertex
const NEAR := 250.0  # metres where a tile swaps to its thin mesh

var ledges: Array = []

var _shape: Shape
var _ground: ShaderMaterial
var _stone: ShaderMaterial
var _drift := FastNoiseLite.new()  # meadow colour patches
var _grit := FastNoiseLite.new()  # rock face relief
var _tiles: Array = []
var _walls: Array = []
var _ledge_of := {}  # id -> entry in ledges
var _faces := PackedVector3Array()  # cliff triangles, three vertices each
var _over := {}  # grid cell -> first vertex of every cliff triangle above it

var _meadow: Color = Kit.CELADON.lerp(Kit.STRAW, 0.30)
var _lush: Color = Kit.CELADON.lerp(Kit.MOSS, 0.38)
var _dry: Color = Kit.STRAW.lerp(Kit.CELADON, 0.40)
var _pine: Color = Kit.MOSS.lerp(Kit.STRAW, 0.24)
var _reed: Color = Kit.STRAW.lerp(Kit.PAPER, 0.14)


func build(data: Dictionary) -> void:
	_shape = Shape.new()
	_shape.build(data)
	_paint_materials()
	var ground := _body("Ground", WORLD)
	_lay_tiles(ground)
	_walls.resize(_shape.cliffs.size())
	Shape.each(_walls.size(), _cut_wall)
	var shelves := _body("Ledges", LEDGE)
	for n in _walls.size():
		_raise_wall(_walls[n], ground)
		_hang_ledges(_shape.cliffs[n], shelves)
	_walls.clear()


func height(x: float, z: float) -> float:
	var y := _shape.sample(_shape.h, x, z)
	var cell := _cell(x, z)
	if _over.has(cell):
		var firsts: Array = _over[cell]
		for first: int in firsts:
			y = maxf(y, _face_y(first, x, z))
	return y


func path_dist(x: float, z: float) -> float:
	return _shape.sample(_shape.path, x, z)


## Snaps to the named ledge, else to the ground. Without a yaw, a ledge item faces outward.
func place(item: Dictionary) -> Transform3D:
	var pos: Vector3 = item.get("pos", Vector3.ZERO)
	var yaw: float = item.get("yaw", 0.0)
	var turn := Basis(Vector3.UP, deg_to_rad(yaw))
	var id: String = item.get("ledge", "")
	if _ledge_of.has(id):
		var entry: Dictionary = _ledge_of[id]
		var xf: Transform3D = entry["xf"]
		var depth: float = entry["d"]
		return Transform3D(turn if item.has("yaw") else xf.basis,
				xf.origin - xf.basis.z * minf(depth * 0.5, 0.6))
	return Transform3D(turn, Vector3(pos.x, height(pos.x, pos.z), pos.z))


func _cell(x: float, z: float) -> int:
	return int((z - _shape.oz) / CELL) * _shape.nx + int((x - _shape.ox) / CELL)


## Height of one cliff triangle at x, z, or -INF beside it.
func _face_y(first: int, x: float, z: float) -> float:
	var a := _faces[first]
	var b := _faces[first + 1]
	var c := _faces[first + 2]
	var area := (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
	if absf(area) < 0.00001:
		return -INF
	var v := ((x - a.x) * (c.z - a.z) - (c.x - a.x) * (z - a.z)) / area
	var w := ((b.x - a.x) * (z - a.z) - (x - a.x) * (b.z - a.z)) / area
	if v < 0.0 or w < 0.0 or v + w > 1.0:
		return -INF
	return a.y + (b.y - a.y) * v + (c.y - a.y) * w


func _body(label: String, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = layer
	body.collision_mask = 0
	add_child(body)
	return body


# --- ground tiles ---

func _lay_tiles(body: StaticBody3D) -> void:
	var grid := _tile_grid()
	_tiles.resize(grid.x * grid.y)
	Shape.each(_tiles.size(), _cut_tile)
	for n in _tiles.size():
		var tile: Dictionary = _tiles[n]
		var size: Vector2i = tile["size"]
		var at := Vector3(_shape.ox + (n % grid.x) * TILE * CELL, 0.0,
				_shape.oz + (n / grid.x) * TILE * CELL)
		var near := _show(tile["full"], _ground, at)
		var thin: Array = tile["thin"]
		if not thin.is_empty():  # tiles with a cliff always stay fine
			var far := _show(thin, _ground, at)
			near.visibility_range_end = NEAR
			near.visibility_range_end_margin = 8.0
			far.visibility_range_begin = NEAR
			far.visibility_range_begin_margin = 8.0
		var field := HeightMapShape3D.new()
		field.map_width = size.x + 1
		field.map_depth = size.y + 1
		field.map_data = tile["heights"]
		var hull := CollisionShape3D.new()
		hull.shape = field
		hull.position = at + Vector3(size.x, 0.0, size.y) * CELL * 0.5
		hull.scale = Vector3.ONE * CELL  # map cells are one unit wide, so heights shrink to match
		body.add_child(hull)
	_tiles.clear()


func _tile_grid() -> Vector2i:
	return Vector2i(ceili(_shape.cells.x / float(TILE)), ceili(_shape.cells.y / float(TILE)))


func _cut_tile(n: int) -> void:
	var grid := _tile_grid()
	var x0 := (n % grid.x) * TILE
	var z0 := (n / grid.x) * TILE
	var size := Vector2i(mini(TILE, _shape.cells.x - x0), mini(TILE, _shape.cells.y - z0))
	var count := (size.x + 1) * (size.y + 1)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var edges := PackedVector2Array()
	var shade := PackedVector2Array()
	var heights := PackedFloat32Array()
	verts.resize(count)
	normals.resize(count)
	colors.resize(count)
	edges.resize(count)
	shade.resize(count)
	heights.resize(count)
	var walled := false
	var v := 0
	for iz in size.y + 1:
		for ix in size.x + 1:
			var gx := x0 + ix
			var gz := z0 + iz
			var i := gz * _shape.nx + gx
			var y := _shape.h[i]
			verts[v] = Vector3(ix * CELL, y, iz * CELL)
			normals[v] = _normal(gx, gz)
			colors[v] = _tint(i, _shape.ox + gx * CELL, _shape.oz + gz * CELL, y)
			edges[v] = _edges(_shape.path[i], _shape.wet[i])
			shade[v] = Vector2(_hollow(gx, gz), 0.0)
			heights[v] = y / CELL
			walled = walled or _shape.seam[i] > 0
			v += 1
	var full := _surface(verts, normals, colors, edges, shade)
	full[Mesh.ARRAY_INDEX] = _grid_index(size)
	_tiles[n] = {"size": size, "full": full, "thin": [] if walled else _thin(full, size), "heights": heights}


func _normal(gx: int, gz: int) -> Vector3:
	var nx := _shape.nx
	var i := gz * nx + gx
	var y := _shape.h[i]
	var l := _shape.h[i - 1] if gx > 0 else y
	var r := _shape.h[i + 1] if gx < nx - 1 else y
	var b := _shape.h[i - nx] if gz > 0 else y
	var f := _shape.h[i + nx] if gz < _shape.nz - 1 else y
	if _shape.seam[i] == 2:  # do not lean over the hidden drop under a cliff cap
		l = y if y - l > 0.6 else l
		r = y if y - r > 0.6 else r
		b = y if y - b > 0.6 else b
		f = y if y - f > 0.6 else f
	return Vector3(l - r, 2.0 * CELL, b - f).normalized()


## Baked cavity shade: hollows and wall feet darken, crests catch light.
func _hollow(gx: int, gz: int) -> float:
	var nx := _shape.nx
	var row := gz * nx
	var ring := (_shape.h[row + maxi(gx - 4, 0)] + _shape.h[row + mini(gx + 4, nx - 1)]
			+ _shape.h[maxi(gz - 4, 0) * nx + gx] + _shape.h[mini(gz + 4, _shape.nz - 1) * nx + gx]) * 0.25
	return 1.0 - clampf((ring - _shape.h[row + gx]) * 0.055, -0.07, 0.26)


func _tint(i: int, x: float, z: float, y: float) -> Color:
	var drift := _drift.get_noise_2d(x, z)
	var damp := 1.0 - smoothstep(1.0, 15.0, _shape.wet[i])
	var c := _meadow.lerp(_dry, clampf(smoothstep(50.0, 135.0, y) * 0.6 + drift * 0.45, 0.0, 0.85))
	c = c.lerp(_lush, clampf(damp * 0.6 - drift * 0.5, 0.0, 0.8))
	var tone := _shape.tone[i]
	c = c.lerp(_reed if tone > 0.0 else _pine, absf(tone) * 0.75)
	c.a = _shape.bare[i]
	return c


static func _edges(path: float, wet: float) -> Vector2:
	return Vector2(clampf(path, -4.0, 15.0), clampf(wet, -6.0, 15.0))


# --- cliffs ---

func _cut_wall(n: int) -> void:
	var arrays := Rock.wall(_shape.cliffs[n], _grit)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors := PackedColorArray()
	var edges := PackedVector2Array()
	for p in verts:
		colors.append(_tint(_cell(p.x, p.z), p.x, p.z, p.y))
		edges.append(_edges(path_dist(p.x, p.z), _shape.sample(_shape.wet, p.x, p.z)))
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = edges
	_walls[n] = arrays


func _raise_wall(arrays: Array, body: StaticBody3D) -> void:
	_show(arrays, _ground, Vector3.ZERO)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var faces := PackedVector3Array()
	for v in index:
		faces.append(verts[v])
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var hull := CollisionShape3D.new()
	hull.shape = shape
	body.add_child(hull)
	_note_faces(faces)


## Lets height() see the lip and the leaning face, which the grid cannot hold.
func _note_faces(faces: PackedVector3Array) -> void:
	var start := _faces.size()
	_faces.append_array(faces)
	for k in range(0, faces.size(), 3):
		var a := faces[k]
		var b := faces[k + 1]
		var c := faces[k + 2]
		var low := _cell(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z)))
		var high := _cell(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z)))
		for row in range(low / _shape.nx, high / _shape.nx + 1):
			for column in range(low % _shape.nx, high % _shape.nx + 1):
				var cell := row * _shape.nx + column
				if not _over.has(cell):
					_over[cell] = []
				var firsts: Array = _over[cell]
				firsts.append(start + k)


func _hang_ledges(c: Cliff, body: StaticBody3D) -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var edges := PackedVector2Array()
	var shade := PackedVector2Array()
	var index := Rock.shelf_index()
	for k in c.ledges.size():
		var spec := c.ledges[k]  # u, lip Y, width, depth
		var foot := c.base(spec.x)
		var out := c.outward(spec.x)
		var lip := foot + out * (spec.w - (spec.y - foot.y) * Cliff.BATTER)
		lip.y = spec.y
		var xf := _note_ledge("%s/%d" % [c.id, k], c.id, lip, Vector3.UP.cross(out), out, spec.z, spec.w, false)
		var corners := Rock.shelf(spec.z, spec.w, fposmod(spec.x * 0.37 + spec.y * 0.61, 1.0))
		var shape := ConvexPolygonShape3D.new()
		shape.points = corners
		var hull := CollisionShape3D.new()
		hull.shape = shape
		hull.transform = xf
		body.add_child(hull)
		for t in range(0, index.size(), 3):
			var p := xf * corners[index[t]]
			var q := xf * corners[index[t + 1]]
			var r := xf * corners[index[t + 2]]
			var n := (p - r).cross(p - q).normalized()
			var light := 1.12 if n.y > 0.7 else (0.62 if n.y < -0.3 else 0.96)
			verts.append_array(PackedVector3Array([p, q, r]))
			normals.append_array(PackedVector3Array([n, n, n]))
			for corner in 3:
				colors.append(_meadow)
				edges.append(Vector2(15.0, 15.0))
				shade.append(Vector2(light, 0.0))
	if verts.size() > 0:
		_show(_surface(verts, normals, colors, edges, shade), _stone, Vector3.ZERO)
	_note_tops(c)


## The lip in short pieces that follow its slope, only along the stretch meant for climbing.
## Barrier bands beside it offer no grip where they run low.
func _note_tops(c: Cliff) -> void:
	var span := c.climb.y - c.climb.x
	if span <= 0.0:
		return
	var count := maxi(1, roundi(span / 3.0))
	var wide := span / count
	for k in count:
		var u := c.climb.x + wide * (k + 0.5)
		var rise := c.lip(u) - c.base(u).y
		if rise < 0.9:
			continue
		var out := c.outward(u)
		var side := Vector3.UP.cross(out)
		side.y = (c.lip(u + wide * 0.5) - c.lip(u - wide * 0.5)) / wide
		var lip := c.base(u) + out * (Cliff.LIP - rise * Cliff.BATTER)
		lip.y = c.lip(u)
		_note_ledge("%s/top%d" % [c.id, k], c.id, lip, side.normalized(), out, wide, 3.0, true)


func _note_ledge(id: String, cliff: String, lip: Vector3, side: Vector3, out: Vector3, w: float,
		d: float, top: bool) -> Transform3D:
	var xf := Transform3D(Basis(side, out.cross(side), out), lip)
	var entry := {"id": id, "cliff": cliff, "xf": xf, "w": w, "d": d, "top": top}
	ledges.append(entry)
	_ledge_of[id] = entry
	return xf


# --- materials ---

## Noise is drawn at load, so nothing here waits on the import cache.
func _paint_materials() -> void:
	const SIDE := 256
	_drift.seed = 9
	_drift.frequency = 1.0 / 90.0
	_drift.fractal_octaves = 2
	_grit.seed = 5
	_grit.frequency = 0.055
	_grit.fractal_octaves = 3
	var layers: Array = []
	for spec: Vector3 in [Vector3(31, 0.018, 4), Vector3(47, 0.034, 3), Vector3(59, 0.10, 2)]:
		var noise := FastNoiseLite.new()
		noise.seed = int(spec.x)
		noise.frequency = spec.y
		noise.fractal_octaves = int(spec.z)
		layers.append(noise.get_seamless_image(SIDE, SIDE))
	var broad: Image = layers[0]
	var medium: Image = layers[1]
	var fine: Image = layers[2]
	var r := broad.get_data()
	var g := medium.get_data()
	var b := fine.get_data()
	var mixed := PackedByteArray()
	mixed.resize(SIDE * SIDE * 3)
	for i in SIDE * SIDE:
		mixed[i * 3] = r[i]
		mixed[i * 3 + 1] = g[i]
		mixed[i * 3 + 2] = b[i]
	var grain := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGB8, mixed)
	grain.generate_mipmaps()
	fine.bump_map_to_normal_map(4.0)
	fine.generate_mipmaps()
	_ground = ShaderMaterial.new()
	_ground.shader = LOOK
	_ground.set_shader_parameter("grain", ImageTexture.create_from_image(grain))
	_ground.set_shader_parameter("bump", ImageTexture.create_from_image(fine))
	_ground.set_shader_parameter("earth", Kit.CLAY.lerp(Kit.PAPER, 0.16))
	_ground.set_shader_parameter("earth_worn", Kit.CLAY.lerp(Kit.SHADE, 0.34))
	_ground.set_shader_parameter("pebble", Kit.STONE.lerp(Kit.PAPER, 0.22))
	_ground.set_shader_parameter("granite", Kit.STONE.lerp(Kit.PAPER, 0.46))
	_ground.set_shader_parameter("granite_seam", Kit.SHADE)
	_stone = _ground.duplicate()
	_stone.set_shader_parameter("bare_rock", 1.0)


# --- mesh plumbing ---

static func _surface(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		edges: PackedVector2Array, shade: PackedVector2Array) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = edges
	arrays[Mesh.ARRAY_TEX_UV2] = shade
	return arrays


func _show(arrays: Array, material: Material, at: Vector3) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.position = at
	add_child(shown)
	return shown


static func _grid_index(size: Vector2i) -> PackedInt32Array:
	var index := PackedInt32Array()
	index.resize(size.x * size.y * 6)
	var k := 0
	for iz in size.y:
		for ix in size.x:
			var a := iz * (size.x + 1) + ix
			var c := a + size.x + 1
			index[k] = a
			index[k + 1] = a + 1
			index[k + 2] = c
			index[k + 3] = a + 1
			index[k + 4] = c + 1
			index[k + 5] = c
			k += 6
	return index


## Every fourth vertex, plus a hem that hangs from the border and covers the step to a finer tile.
static func _thin(full: Array, size: Vector2i) -> Array:
	var verts: PackedVector3Array = full[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = full[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = full[Mesh.ARRAY_COLOR]
	var edges: PackedVector2Array = full[Mesh.ARRAY_TEX_UV]
	var shade: PackedVector2Array = full[Mesh.ARRAY_TEX_UV2]
	var few := size / THIN
	var side := few.x + 1
	var picks := PackedInt32Array()
	for iz in few.y + 1:
		for ix in side:
			picks.append(iz * THIN * (size.x + 1) + ix * THIN)
	var border := PackedInt32Array()  # once around
	for k in few.x:
		border.append(k)
	for k in few.y:
		border.append(k * side + few.x)
	for k in few.x:
		border.append(few.y * side + few.x - k)
	for k in few.y:
		border.append((few.y - k) * side)
	var hem := picks.size()
	var index := _grid_index(few)
	for k in border.size():
		picks.append(picks[border[k]])
		var next := (k + 1) % border.size()
		var a := border[k]
		var b := border[next]
		index.append_array(PackedInt32Array([a, b, hem + next, a, hem + next, hem + k]))
		index.append_array(PackedInt32Array([b, a, hem + k, b, hem + k, hem + next]))
	var out_verts := PackedVector3Array()
	var out_normals := PackedVector3Array()
	var out_colors := PackedColorArray()
	var out_edges := PackedVector2Array()
	var out_shade := PackedVector2Array()
	for k in picks.size():
		var v := picks[k]
		out_verts.append(verts[v] - Vector3(0.0, 5.0 if k >= hem else 0.0, 0.0))
		out_normals.append(normals[v])
		out_colors.append(colors[v])
		out_edges.append(edges[v])
		out_shade.append(shade[v])
	var arrays := _surface(out_verts, out_normals, out_colors, out_edges, out_shade)
	arrays[Mesh.ARRAY_INDEX] = index
	return arrays
