extends RefCounted
## Editor-time test of real model dimensions against the playable map.
## The returned scale is the scale to render, not just a query radius.
var land
var dimensions := {}
var checked := 0
var oversize := 0
var rejected := {}
var accepted := {"tree":0, "rock":0}

func _init(site):
	land = site

func _size(mesh: Mesh, tree: bool) -> Vector2:
	if not dimensions.has(mesh):
		var radius := 0.0
		for surface in mesh.get_surface_count():
			for v: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				# Outcrops are tilted onto slope normals. Bound their entire rotation.
				var extent := Vector2(v.x,v.z).length() if tree else v.length()
				radius = maxf(radius, extent)
		var box := mesh.get_aabb()
		dimensions[mesh] = Vector2(radius, box.size.y if tree else maxf(box.size.y,2.*radius))
	return dimensions[mesh]

var families := {}
var adjusted := 0

# Recheck an accepted proposal against the widest and tallest of the real
# meshes. A different distance must not open an untested branch over a path.
func tree_scale(key: String, load_model: Callable, p: Vector2, amount: float) -> float:
	if not families.has(key):
		var size := Vector2.ZERO
		for lod in 3:
			var model := "%s_%d_%s" % [key.get_slice("_",0), lod, key.get_slice("_",2)]
			size = size.max(_size(load_model.call(model), true))
		families[key] = size
	var size: Vector2 = families[key]
	for factor in [1., .97, .94, .90, .85, .80]:
		var scale_value: float = factor * amount
		if size.x * scale_value > land.ROOM:continue
		if land.bars(p.x,p.y,"tree",size*scale_value).is_empty():
			if factor < 1.:adjusted+=1
			return scale_value
	accepted.tree-=1
	rejected["lod"]=rejected.get("lod",0)+1
	return 0.

func allow(mesh: Mesh, p: Vector2, scale_amount: float, tree: bool) -> float:
	var kind := "tree" if tree else "rock"
	var size := _size(mesh,tree)
	checked += 1
	if size.x * scale_amount > land.ROOM:
		oversize += 1
		return 0.
	var amount := scale_amount
	var bars: PackedStringArray = land.bars(p.x,p.y,kind,size * amount)
	if not bars.is_empty():
		for reason in bars:rejected[reason] = rejected.get(reason, 0) + 1
		return 0.
	accepted[kind] += 1
	return amount

func stats() -> Dictionary:
	return {"lod_adjusted":adjusted, "checked":checked, "kept":accepted, "oversize":oversize, "rejected_by_reason":rejected}
