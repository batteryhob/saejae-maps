extends RefCounted
## Supplemental understory is approved offline by Land.bars. Original mesh variants and random streams
## are preserved. Adult relocation is handled by GroveLayout.
## 관목은 나무와 풀의 장부에 섞지 않는다. 자리, 몸, 색을 art/shared/shrubs가 따로 지닌다.
## 성목을 줄여 관목 자리에 세우던 young 행은 읽지 않는다.
const Grid=preload("res://art/shared/stream_grid.gd")
const Thicket=preload("res://art/shared/shrubs/thicket.gd")
var clumps:Dictionary={}
var map:String
var thicket:Thicket

func _init(id:String):
	var file:="res://art/shared/edge/"+id+".json"
	if OS.get_environment("SJ_BASE_FOREST")=="1":return
	if not FileAccess.file_exists(file):
		push_error("Missing companion planting table for map "+id)
		return
	var plan:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(file))
	map=id
	for row in plan.herbs:
		var cell:=Vector2i((Vector2(row[1],row[3])/Grid.SIZE).floor())
		if not clumps.has(cell):clumps[cell]=[]
		clumps[cell].append(row)
	print("UNDERSTORY ",id," ",plan.herbs.size()," low plants")

## host는 재질을 돌보는 쪽, parent는 그림이 매달리는 곳. SJ_BASE_FOREST=1이면 세우지 않는다.
func shrubs(host:Node,parent:Node3D,ground):
	if map.is_empty():return
	thicket=Thicket.new()
	thicket.grow(host,parent,map,ground)

func plant(cell:Vector2i,tables:Dictionary,report:Dictionary={},live:Dictionary={}):
	for row in clumps.get(cell,[]):
		var key:String=row[0]
		if not tables.has(key):tables[key]=[]
		var rot:=Basis(Vector3.UP,row[5]).scaled(Vector3.ONE*row[4])
		tables[key].append(Transform3D(rot,Vector3(row[1],row[2],row[3])))
		var k:=key.get_slice("_",0)
		report[k]=report.get(k,0)+1
		live[k]=live.get(k,0)+1
