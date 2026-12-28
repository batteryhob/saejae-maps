extends RefCounted
## Sparse changes calculated at build time. Keep the original root, seed,
## variant, tile and LOD ownership. A rock and tree may share a centre.
var trees := {}
var stones := {}

func _init(map_id: String):
	var path := "res://art/%s/clearance.json" % map_id
	var changes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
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
