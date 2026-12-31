extends RefCounted
## 돌과 물이 이미 차지한 자리. 낮은 풀만 비킨다. 계절과 무관하고, 풀의 종류와 빛깔은 맡지 않는다.
const BIN := 4.
const REACH := 1.6
var _spots := {}
var _radii := {}

# Store each footprint once per intersected cell. Both meadow LODs then test
# the identical footprints, independent of tile loading and wind.
func _register(p: Vector2, radius: float):
	var extent := Vector2.ONE * (radius + REACH)
	var lo := Vector2i(((p - extent) / BIN).floor())
	var hi := Vector2i(((p + extent) / BIN).floor())
	for z in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var cell := Vector2i(x, z)
			if not _spots.has(cell):
				_spots[cell] = []
			_spots[cell].append(Vector3(p.x, p.y, radius))

func mark_stone(key: String, mesh: Mesh, pose: Transform3D):
	if not _radii.has(key):
		# Include the vertical axis because outcrops tip into the slope.
		var r2 := 0.
		for i in mesh.get_surface_count():
			for v: Vector3 in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				r2 = maxf(r2, v.length_squared())
		_radii[key] = sqrt(r2)
	_register(Vector2(pose.origin.x, pose.origin.z), _radii[key] * pose.basis.x.length())

func solids(rows: Array):
	for row in rows:
		if row.kind == "pine":
			continue
		var radius := .5 * Vector2(row.size.x, row.size.z).length()
		for at in row.at:
			_register(Vector2(at[0], at[2]), radius)

# Paint both banks from the physical water cuts, especially where a pool
# spreads beyond the design axis. Blue only suppresses low growth.
func banks(host, water):
	for river in water.rivers():
		for id in river.reaches:
			var previous := {}
			for cut in water.sections(id):
				var a: Vector3 = cut.left
				var b: Vector3 = cut.right
				var count := 1
				if not previous.is_empty():
					count = maxi(1, ceili(maxf(a.distance_to(previous.left), b.distance_to(previous.right))))
				for n in count:
					var f := float(n) / count
					var l := a.lerp(previous.get("left", a), f)
					var r := b.lerp(previous.get("right", b), f)
					host._stamp(Vector2(l.x, l.z), Vector2(r.x, r.z), 1.22, false, true)
				previous = cut

# A와 F. 풀은 옛 물길에 맞춰 이미 섰고, 지도에 새로 찍으면 그 뒤의 난수가 밀려 온 골의 풀이 자리를 바꾼다.
# 그래서 물은 난수를 다 쓴 뒤에 묻는 clear()에만 알린다. 실제 물에 잠길 포기만 빠진다.
func drown(water):
	for river in water.rivers():
		for id in river.reaches:
			for cut in water.sections(id):
				var a := Vector2(cut.left.x, cut.left.z)
				var b := Vector2(cut.right.x, cut.right.z)
				var count := maxi(1, ceili(a.distance_to(b)))
				for n in count + 1:
					_register(a.lerp(b, float(n) / count), .55)

func clear(p: Vector2, species: String, scale_amount: float) -> bool:
	var bin := Vector2i((p / BIN).floor())
	if not _spots.has(bin):
		return true
	var pad := (.70 if species == "grass" else .85) * scale_amount
	for row: Vector3 in _spots[bin]:
		var radius := row.z + pad
		if p.distance_squared_to(Vector2(row.x, row.y)) < radius * radius:
			return false
	return true
