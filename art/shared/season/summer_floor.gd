extends RefCounted
## G–I have their own summer stands. Keep the approved brushwork and place the
## brightest, most open leaves on the sunlit slopes above the moist ravines.
const GRASS := {
	"g": Color(.85, 1.0, 1.06),
	"h": Color(.81, .985, 1.12),
	"i": Color(.955, 1.015, .96),
}
const BIN := 4.
const REACH := 1.6
var _stones := {}
var _radii := {}

# Store each boulder once per intersected cell. Both meadow LODs then test
# the identical footprints, independent of tile loading and wind.
func _register(p: Vector2, radius: float):
	var extent := Vector2.ONE * (radius + REACH)
	var lo := Vector2i(((p - extent) / BIN).floor())
	var hi := Vector2i(((p + extent) / BIN).floor())
	for z in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var cell := Vector2i(x, z)
			if not _stones.has(cell):
				_stones[cell] = []
			_stones[cell].append(Vector3(p.x, p.y, radius))

func mark_stone(key: String, mesh: Mesh, pose: Transform3D):
	if not _radii.has(key):
		# Include the vertical axis because outcrops tip into the slope.
		var r2 := 0.
		for i in mesh.get_surface_count():
			for v: Vector3 in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				r2 = maxf(r2, v.length_squared())
		_radii[key] = sqrt(r2)
	_register(Vector2(pose.origin.x, pose.origin.z), _radii[key] * pose.basis.x.length())

func reserve(host, water):
	for row in host.stage.data.solids:
		if row.kind == "pine":
			continue
		var radius := .5 * Vector2(row.size.x, row.size.z).length()
		for at in row.at:
			_register(Vector2(at[0], at[2]), radius)
	# Paint both banks from the physical water cuts, especially where a pool
	# spreads beyond the design axis. Blue only suppresses low growth.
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

func clear(p: Vector2, species: String, scale_amount: float) -> bool:
	var bin := Vector2i((p / BIN).floor())
	if not _stones.has(bin):
		return true
	var pad := (.70 if species == "grass" else .85) * scale_amount
	for row: Vector3 in _stones[bin]:
		var radius := row.z + pad
		if p.distance_squared_to(Vector2(row.x, row.y)) < radius * radius:
			return false
	return true

func herb(p: Vector2, slope: Vector2, f: float, sweep: float, shade: float) -> String:
	# Ferns, hostas and clubmoss in coherent shade patches. Leave paths
	# legible and limit the warm daylily accents to the sunward slopes.
	var patch := sin(.36*p.x + .21*p.y) + .73*sin(.45*p.y - .17*p.x)
	if shade > .39 and sweep > -.58:
		if f < .30:
			return "rockfern" if slope.length() > .49 else "fern"
		if f < .39 and slope.length() < .32:
			return "hosta" if patch > .05 else "clubmat"
	elif patch > .72 and sweep > .06:
		if f < .06:
			return "daylily"
		if f < .15:
			return "flower"
	return "grass"
