extends RefCounted
## Cliff faces and climbing shelves, as plain triangle data.

const Cliff := preload("res://stage/terrain_cliff.gd")


## Face from below the ground up to the lip, then the ground strip over it, as one sheet.
## Fills vertices, normals, baked shade (UV2.x) and indices.
static func wall(c: Cliff, grit: FastNoiseLite) -> Array:
	var rows := clampi(ceili(c.tall / 0.8) + 2, 4, 32)
	var caps := Cliff.CAP.size()
	var stride := rows + caps
	var columns := c.columns.size()
	var verts := PackedVector3Array()
	var shade := PackedVector2Array()
	verts.resize(columns * stride)
	shade.resize(columns * stride)
	for i in columns:
		var u := c.columns[i]
		var foot := c.base(u)
		var out := c.outward(u)
		var lip := c.lip(u) - 0.07
		var rough := clampf((lip - foot.y) * 0.1, 0.0, 0.4)
		var holds := PackedVector4Array()
		for ledge in c.ledges:
			if absf(u - ledge.x) - ledge.z * 0.5 < 0.9:
				holds.append(ledge)
		for j in rows:
			var t := float(j) / rows
			var y := lerpf(foot.y - 1.0, lip, t)
			var rise := maxf(0.0, y - foot.y)
			# Exfoliation sheets: each layer juts at its base and leans back to the next.
			var layer := y / 3.1 + grit.get_noise_2d(foot.x + y, foot.z) * 0.9
			var bulge := rough * (grit.get_noise_3d(foot.x, y * 3.0, foot.z) * 1.1
					+ 0.8 * (0.5 - (layer - floorf(layer))))
			var light := lerpf(0.74, 1.0, smoothstep(-0.2, 2.6, rise))
			for ledge in holds:
				var under := ledge.y - y
				if absf(under) < 2.2:  # keep room for a hanging climber
					bulge = minf(bulge, 0.08)
				if under > 0.2 and under < 2.4:
					light *= lerpf(0.72, 1.0, under / 2.4)
			bulge = lerpf(bulge, Cliff.LIP, smoothstep(0.86, 1.0, t))
			var p := foot + out * (bulge - rise * Cliff.BATTER)
			verts[i * stride + j] = Vector3(p.x, y, p.z)
			shade[i * stride + j] = Vector2(light, 0.0)
		for k in caps:
			verts[i * stride + rows + k] = c.cap[i * caps + k]
			shade[i * stride + rows + k] = Vector2(1.04, 0.0)
	return _sheet(verts, shade, columns, stride)


static func _sheet(verts: PackedVector3Array, shade: PackedVector2Array, columns: int, stride: int) -> Array:
	var normals := PackedVector3Array()
	var index := PackedInt32Array()
	normals.resize(verts.size())
	for i in columns:
		for j in stride:
			var along := (verts[mini(i + 1, columns - 1) * stride + j]
					- verts[maxi(i - 1, 0) * stride + j])
			var up := verts[i * stride + mini(j + 1, stride - 1)] - verts[i * stride + maxi(j - 1, 0)]
			normals[i * stride + j] = along.cross(up).normalized()
			if i < columns - 1 and j < stride - 1:
				var a := i * stride + j
				var b := a + stride
				index.append_array(PackedInt32Array([a, a + 1, b + 1, a, b + 1, b]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV2] = shade
	arrays[Mesh.ARRAY_INDEX] = index
	return arrays


## Faceted rock shelf in ledge space: front lip centre at the origin, +X right, +Z outward.
## Returns three rings of six corners, top ring first. The top is flat at y = 0.
static func shelf(w: float, d: float, skew: float) -> PackedVector3Array:
	var half := w * 0.5
	var back := -d - 1.0
	var cut := 0.22 + 0.2 * skew
	var drop := -0.8 - 0.35 * skew
	return PackedVector3Array([
		Vector3(-half, 0.0, back), Vector3(-half, 0.0, -cut), Vector3(-half + cut, 0.0, 0.0),
		Vector3(half - 0.3, 0.0, 0.0), Vector3(half, 0.0, -0.34), Vector3(half, 0.0, back),
		Vector3(-half + 0.04, -0.3, back), Vector3(-half + 0.05, -0.3, -cut - 0.04),
		Vector3(-half + cut + 0.06, -0.26, -0.05), Vector3(half - 0.36, -0.34, -0.06),
		Vector3(half - 0.05, -0.3, -0.42), Vector3(half - 0.04, -0.3, back),
		Vector3(-half * 0.8, drop, back), Vector3(-half * 0.76, drop, -d * 0.8),
		Vector3(-half * 0.5, drop * 0.94, -d * 0.62), Vector3(half * 0.42, drop, -d * 0.56),
		Vector3(half * 0.72, drop * 0.92, -d * 0.78), Vector3(half * 0.76, drop, back),
	])


## Outward-facing triangles for the rings of shelf().
static func shelf_index() -> PackedInt32Array:
	var index := PackedInt32Array()
	for k in range(1, 5):
		index.append_array(PackedInt32Array([0, k + 1, k, 12, 12 + k, 13 + k]))
	for ring: int in [0, 6]:
		for k in 6:
			var a := ring + k
			var b := ring + (k + 1) % 6
			index.append_array(PackedInt32Array([a, b, b + 6, a, b + 6, a + 6]))
	return index
