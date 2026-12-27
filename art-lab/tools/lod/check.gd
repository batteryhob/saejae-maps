extends SceneTree
# godot --headless --path /path/to/imported-preview --script "$PWD/art-lab/tools/lod/check.gd"
# Capture real placement tables before MultiMesh submission. Headless rendering
# cannot read back transforms. No changes to the terrain or placement data.
const Ground = preload("res://src/geo/ground.gd")
const MapD = preload("res://maps/d_data.gd")

class Probe extends "res://art/d/field.gd":
	func commit(batch,tables):
		batch.set_meta("placements",tables)

var ground = Ground.new()
var failures := 0
var triangles := {}

func expect(pass_test:bool, message:String):
	if not pass_test:
		failures+=1
		push_error(message)

func triangle_count(field,key:String)->int:
	if not triangles.has(key):
		var mesh:ArrayMesh=field.resource(key)
		var total:=0
		for i in mesh.get_surface_count():
			var n:=mesh.surface_get_array_index_len(i)
			if n<=0:n=mesh.surface_get_array_len(i)
			total+=int(n/3.0)
		triangles[key]=total
	return triangles[key]

func grass(batch)->Dictionary:
	var clumps:={}
	var placements:Dictionary=batch.get_meta("placements")
	for key:String in placements:
		if key.begins_with("grass_"):
			for pose:Transform3D in placements[key]:
				expect(not clumps.has(pose),"duplicate grass at "+str(pose.origin))
				clumps[pose]=key
	return clumps

func check_season(season:String):
	var field=Probe.new()
	field.season=season
	field.autumn=season=="autumn"
	field.winter=season=="winter"
	field.ground=ground
	field.ledger=JSON.parse_string(FileAccess.get_file_as_string("res://art/d/site/ledger.json"))
	field.mask=load("res://art/d/site/site.res")
	field.habitat=load("res://art/d/site/habitat.res")
	field.player=Node3D.new()
	root.add_child(field.player)
	root.add_child(field.scenery)
	triangles.clear()
	var shared:=0
	var missing:=0
	var changed:=0
	var batches:=0
	var budget:=0
	var blades:=0
	var flips:=0
	# Cross one seam twice, including two bursts of steering corrections.
	# Also traverse a negative corner one axis at a time, then teleport.
	for z in [30.85,29.7,30.3,29.7,30.3,29.7,30.3,29.15,30.3,29.7,30.3,29.7,30.3,29.7,30.85]:
		var before=field.last
		field.player.position=Vector3(-15,0,z)
		field._process(0.)
		if z!=30.85 or before.x==-2:
			if before!=field.last:flips+=1
		if z==29.15:expect(field.last==Vector2i(-2,2),"missed crossing")
	expect(field.last==Vector2i(-2,3) and flips==2,"unstable seam")
	for step in [[-11.,-31.,-2,-4],[-9.7,-29.1,-2,-3],[-9.1,-30.3,-1,-3],[103.,13.,10,1]]:
		field.player.position=Vector3(step[0],0,step[1])
		field._process(0.)
		expect(field.last==Vector2i(step[2],step[3]),"corner or teleport at "+str(step))
	for point in [Vector2(-15,30.85),Vector2(-15,29.15),Vector2(23.6,-14),Vector2(3,-69),Vector2(103,13)]:
		field.player.position=Vector3(point.x,0,point.y)
		field._process(0.)
		var counts:=[0,0]
		for id:Vector2i in field.cells:
			var batch=field.cells[id]
			var lod:int=batch.get_meta("lod")
			if lod>1:continue
			counts[lod]+=1
			var other=field.tile(id,Vector2(id*field.TILE),1-lod)
			var near_set=grass(batch if lod==0 else other)
			var mid_set=grass(other if lod==0 else batch)
			other.free()
			shared+=mid_set.size()
			for pose:Transform3D in mid_set:
				if not near_set.has(pose):missing+=1
				elif near_set[pose]!=mid_set[pose]:changed+=1
			var placements:Dictionary=batch.get_meta("placements")
			batches+=placements.size()
			for key:String in placements:
				var n:int=triangle_count(field,key)*placements[key].size()
				budget+=n
				if key.begins_with("grass_"):blades+=n
		expect(counts==[9,20],"near and mid counts "+str(counts))
	print(season," flips=",flips," shared=",shared," missing=",missing," remeshed=",changed,
			" batches=",batches," triangles=",budget," grass=",blades)
	expect(shared>0 and missing==0 and changed==0,"grass did not retain the same transform and mesh")
	field.player.free()
	field.scenery.free()
	field.highland.free()
	field.water_fx.free()
	field.free()

func _initialize():
	run.call_deferred()

func run():
	ground.setup(MapD.DATA)
	for season in ["spring","summer","autumn","winter"]:check_season(season)
	print("LOD errors=",failures)
	quit(1 if failures else 0)
