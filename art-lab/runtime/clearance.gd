extends RefCounted
## Sparse changes calculated at build time. Keep the original root, seed,
## variant, tile and LOD ownership. A rock and tree may share a centre.
var herbs := {}
var flora := {}
var trees := {}
var stones := {}

func _init(map_id: String):
	var path := "res://art/%s/clearance.json" % map_id
	var changes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for row in changes.get("meadow", []):
		var origin := Vector3(row[0], row[1], row[2])
		herbs[origin] = Vector3(row[3], row[4], row[5]) if row.size() == 6 else null
	# Keep shrub keys separate from grass and from the stones in the same batch.
	for kind in changes.get("flora", {}):
		var edits := {}
		for row in changes.flora[kind]:
			var p := Vector3(row[0], row[1], row[2])
			if row.size() == 3:
				edits[p] = null
			elif row.size() == 6:
				edits[p] = Vector3(row[3], row[4], row[5])
			else:
				var axes := Basis(Vector3(row[6],row[7],row[8]), Vector3(row[9],row[10],row[11]),
					Vector3(row[12],row[13],row[14]))
				edits[p] = Transform3D(axes, Vector3(row[3],row[4],row[5]))
		flora[kind] = edits
	for row in changes.trees:
		trees[Vector2(row[0], row[1])] = Basis(Vector3(row[2], 0, row[3]),
			Vector3(row[4], 1, row[5]), Vector3(-row[3], 0, row[2]))
	for row in changes.stones:
		stones[Vector2(row[0], row[1])] = row[2]

func keep(point: Vector2) -> bool:
	return stones.get(point, 1.) > 0.

func fit(pose: Transform3D, stone: bool) -> Transform3D:
	var root := Vector2(pose.origin.x, pose.origin.z)
	if stone:
		if stones.has(root):
			pose.basis = pose.basis.scaled(Vector3.ONE * stones[root])
	elif trees.has(root):
		pose.basis = trees[root] * pose.basis
	return pose

# Only roots changed by the offline pass are stored. Key by the entire
# original world position: the ledge and the valley share a footprint.
func meadow(tables: Dictionary, starts: Dictionary, frame := Transform3D.IDENTITY) -> Dictionary:
	var removed := {}
	if herbs.is_empty() and flora.is_empty():return removed
	var inverse := frame.affine_inverse()
	for key: String in tables.keys():
		var kind := key.get_slice("_", 0)
		var edits: Dictionary = herbs if kind in ["grass", "silver"] else flora.get(kind, {})
		if edits.is_empty():continue
		var poses: Array = tables[key]
		var first: int = starts.get(key, -1)
		var write := 0
		for i in poses.size():
			# Compact the shared LOD prefix separately from the near-only tail.
			if i == first:starts[key] = write
			var pose: Transform3D = poses[i]
			var origin := frame * pose.origin
			if edits.has(origin):
				var move = edits[origin]
				if move == null:continue
				if move is Transform3D:
					pose = inverse * move
				else:
					pose.origin = inverse * move
				poses[i] = pose
			if write != i:poses[write] = poses[i]
			write += 1
		if write < poses.size():
			removed[kind] = removed.get(kind, 0) + poses.size() - write
			poses.resize(write)
			if not write:
				tables.erase(key)
				starts.erase(key)
	return removed
