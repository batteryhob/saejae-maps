extends RefCounted
## Supplemental saplings and understory are approved offline by Land.bars.
## Original mesh variants and random streams are preserved. Adult relocation is handled by GroveLayout.
const Grid=preload("res://art/shared/stream_grid.gd")
var clumps:Dictionary={}
var recruits:Array=[]

func _init(id:String):
	var file:="res://art/shared/edge/"+id+".json"
	if OS.get_environment("SJ_BASE_FOREST")=="1":return
	if not FileAccess.file_exists(file):
		push_error("Missing companion planting table for map "+id)
		return
	var plan:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(file))
	recruits=plan.young
	for row in plan.herbs:
		var cell:=Vector2i((Vector2(row[1],row[3])/Grid.SIZE).floor())
		if not clumps.has(cell):clumps[cell]=[]
		clumps[cell].append(row)
	print("UNDERSTORY ",id," ",recruits.size()," young trees ",plan.herbs.size()," low plants")

func bank(ledger:Dictionary):
	for row in recruits:
		var cell:=Vector2i((Vector2(row[1],row[2])/Grid.SIZE).floor())
		var key:="%d,%d"%[cell.x,cell.y]
		if not ledger.has(key):ledger[key]=[]
		ledger[key].append(row)

func highland(trees:Array):
	for row in recruits:
		trees.append(["%s_0_%d"%[row[0],int(row[5])],row[1],row[2],row[3],row[4]])

func plant(cell:Vector2i,tables:Dictionary,report:Dictionary={},live:Dictionary={}):
	for row in clumps.get(cell,[]):
		var key:String=row[0]
		if not tables.has(key):tables[key]=[]
		var rot:=Basis(Vector3.UP,row[5]).scaled(Vector3.ONE*row[4])
		tables[key].append(Transform3D(rot,Vector3(row[1],row[2],row[3])))
		var k:=key.get_slice("_",0)
		report[k]=report.get(k,0)+1
		live[k]=live.get(k,0)+1
