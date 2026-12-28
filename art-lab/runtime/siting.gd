extends RefCounted
## Editor-time test of real model dimensions against the playable map.
## The returned scale is the scale to render, not just a query radius.
var land
var dimensions := {}
var checked := 0
var reduced := 0
var rejected := {}
var accepted := {"tree":0, "rock":0}

func _init(site):
	land = site

func allow(mesh: Mesh, p: Vector2, scale_amount: float, tree: bool) -> float:
	var kind := "tree" if tree else "rock"
	if not dimensions.has(mesh):
		var radius := 0.0
		for surface in mesh.get_surface_count():
			for v: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				# Outcrops are tilted onto slope normals. Bound their entire rotation.
				var extent := Vector2(v.x,v.z).length() if tree else v.length()
				radius = maxf(radius, extent)
		var box := mesh.get_aabb()
		dimensions[mesh] = Vector2(radius, box.size.y if tree else maxf(box.size.y,2.*radius))
	var size: Vector2 = dimensions[mesh]
	checked += 1
	var amount := minf(scale_amount, 5.995 / maxf(.001, size.x))
	var bars: PackedStringArray = land.bars(p.x,p.y,kind,size * amount)
	if not bars.is_empty():
		for reason in bars:rejected[reason] = rejected.get(reason, 0) + 1
		return 0.
	if amount < scale_amount:reduced += 1
	accepted[kind] += 1
	return amount

func stats() -> Dictionary:
	return {"checked":checked, "kept":accepted, "reduced":reduced, "rejected_by_reason":rejected}
