extends RefCounted
## Precomputed adult-tree placement. The original seed, clearance correction
## and shape stay on the source row. Only the rendered root is relocated.
const Grid=preload("res://art/shared/stream_grid.gd")
var moves := {}
var _prior := {}
var _clearance

func _init(id:String, fit):
	_clearance=fit
	var path:="res://art/shared/groves/"+id+".json"
	if not FileAccess.file_exists(path):
		push_error("Missing adult-tree plan for map "+id)
		return
	var rows=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not rows is Array:
		push_error("Invalid grove plan: "+path)
		return
	# A few trees already have a small downslope correction in clearance.
	# Also accept the surveyed XZ of those trees, normalised to ledger keys.
	var aliases:={}
	for raw:Vector2 in fit.replant:
		var delta:Vector3=fit.replant[raw]
		aliases[raw+Vector2(delta.x,delta.z)]=raw
	for row in rows:
		if not row is Array or row.size()!=5:
			push_error("Invalid grove row: "+path)
			continue
		var root:=Vector2(row[0],row[1])
		root=aliases.get(root,root)
		var dest:=Vector3(row[2],row[3],row[4])
		if not root.is_finite() or not dest.is_finite() or moves.has(root):
			push_error("Invalid or repeated grove root: "+str(root))
			continue
		moves[root]=dest
	print("GROVE RELOCATION ", id, " ", moves.size())

func foot(p:Vector2)->Vector2:
	if moves.has(p):
		var dest:Vector3=moves[p]
		return Vector2(dest.x,dest.z)
	if _clearance.replant.has(p):
		var shift:Vector3=_clearance.replant[p]
		return p+Vector2(shift.x,shift.z)
	return p

func pose(raw:Transform3D)->Transform3D:
	var root:=Vector2(raw.origin.x,raw.origin.z)
	var placed:Transform3D=_clearance.fit(raw,false)
	if moves.has(root):
		var dest:Vector3=moves[root]
		_prior[dest]=placed.origin
		placed.origin=dest
	return placed

func source(at:Vector3)->Vector3:
	return _prior.get(at,at)

# The D bank ledger contains both stones and trees. Keep the original data
# rows so stand(), shape lookup and survey always use the source coordinates.
func bank(ledger:Dictionary, stones:Array)->Dictionary:
	var assigned:={}
	for key in ledger:
		for row in ledger[key]:
			var cell_key:String=key
			if row[0] not in stones:
				var p:=foot(Vector2(row[1],row[2]))
				var cell:=Vector2i((p/Grid.SIZE).floor())
				cell_key="%d,%d"%[cell.x,cell.y]
			if not assigned.has(cell_key):assigned[cell_key]=[]
			assigned[cell_key].append(row)
	return assigned
