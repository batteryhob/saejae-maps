extends SceneTree
# godot --headless --path /path/to/imported-preview --script "$PWD/art-lab/tools/lod/check.gd"
# Capture real placement tables before MultiMesh submission. Headless rendering
# cannot read back transforms. No changes to the terrain or placement data.
const Ground = preload("res://src/geo/ground.gd")
const MapD = preload("res://maps/d_data.gd")
const Grid = preload("res://art/shared/stream_grid.gd")

class Probe extends "res://art/d/field.gd":
	func commit(batch,tables,detail_starts:Dictionary={}):
		batch.set_meta("placements",tables)
		batch.set_meta("detail_starts",detail_starts)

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

# Test low plants in both the meadow and reed shaders. Count transforms, not mesh
# names, since flowers and shrubs can retain their roots at a lower detail.
func meadow(field,batch)->Dictionary:
	var clumps:={}
	var placements:Dictionary=batch.get_meta("placements")
	var starts:Dictionary=batch.get_meta("detail_starts")
	for key:String in placements:
		var species:=key.get_slice("_",0)
		if species not in ["grass","silver","flower","yellow","fern","azalea","reed"] and species not in field.LOW:
			expect(not starts.has(key),"non-meadow fade "+key)
			continue
		var first:int=starts.get(key,placements[key].size())
		for i in placements[key].size():
			var pose:Transform3D=placements[key][i]
			clumps[pose]=i>=first
	return clumps

# Sample the final near frame before an actual outgoing transition and
# the first near frame after arrival. A hard cut here would still pop
# even if the subset comparison below succeeded.
func check_boundary(field,center:Vector2i,shared:=false)->int:
	var tested:=0
	var player_pos:Vector3=field.player.global_position
	for id:Vector2i in field.cells:
		var batch=field.cells[id]
		if batch.get_meta("lod")!=(1 if shared else 0):continue
		if id.distance_squared_to(center)<=(9 if shared else 2):continue
		var roots:=meadow(field,batch)
		for pose:Transform3D in roots:
			if roots[pose]==shared:continue
			var foot:=Vector2(pose.origin.x,pose.origin.z)
			var limits:Color=field.meadow_range(foot,shared)
			var dist:=foot.distance_to(Vector2(player_pos.x,player_pos.z))
			expect(limits.r>1. and limits.g>limits.r and dist>=limits.g,"visible tail at "+str(foot))
			tested+=1
	return tested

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
	var outgoing:=0
	var incoming:=0
	var shared_outgoing:=0
	var shared_incoming:=0
	var kept:=0
	var extras:=0
	# Cross one seam twice, including two bursts of steering corrections.
	# Also traverse a negative corner one axis at a time, then teleport.
	for z in [30.85,29.7,30.3,29.7,30.3,29.7,30.3,29.15,30.3,29.7,30.3,29.7,30.3,29.7,30.85]:
		var before=field.last
		var next=field.stream_center(Vector2(-15,z))
		if before.x==-2 and before!=next:
			outgoing+=check_boundary(field,next)
			shared_outgoing+=check_boundary(field,next,true)
		field.player.position=Vector3(-15,0,z)
		field._process(0.)
		if before.x==-2 and before!=next:
			incoming+=check_boundary(field,before)
			shared_incoming+=check_boundary(field,before,true)
		if z!=30.85 or before.x==-2:
			if before!=field.last:flips+=1
		if z==29.15:expect(field.last==Vector2i(-2,2),"missed crossing")
	expect(field.last==Vector2i(-2,3) and flips==2,"unstable seam")
	for step in [[-11.,-31.,-2,-4],[-9.7,-29.1,-2,-3],[-9.1,-30.3,-1,-3],[103.,13.,10,1]]:
		field.player.position=Vector3(step[0],0,step[1])
		field._process(0.)
		expect(field.last==Vector2i(step[2],step[3]),"corner or teleport at "+str(step))
	var reeds:=0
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
			var near_roots:=meadow(field,batch if lod==0 else other)
			var mid_roots:=meadow(field,other if lod==0 else batch)
			for pose:Transform3D in near_roots:
				if near_roots[pose]:extras+=1
				else:kept+=1
				expect(near_roots[pose]!=mid_roots.has(pose),"bad detail mask at "+str(pose.origin))
			for pose:Transform3D in mid_roots:
				expect(not mid_roots[pose] and near_roots.has(pose),"missing shared root at "+str(pose.origin))
			other.free()
			shared+=mid_set.size()
			for pose:Transform3D in mid_set:
				if not near_set.has(pose):missing+=1
				elif near_set[pose]!=mid_set[pose]:changed+=1
			var placements:Dictionary=batch.get_meta("placements")
			batches+=placements.size()
			for key:String in placements:
				if key.begins_with("reed_") and lod==0:
					reeds+=placements[key].size()-batch.get_meta("detail_starts").get(key,placements[key].size())
				var n:int=triangle_count(field,key)*placements[key].size()
				budget+=n
				if key.begins_with("grass_"):blades+=n
		expect(counts==[9,20],"near and mid counts "+str(counts))
	print(season," flips=",flips," shared=",shared," missing=",missing," remeshed=",changed,
			" meadow_shared=",kept," extras=",extras," outgoing=",outgoing," incoming=",incoming,
			" shared_out=",shared_outgoing," shared_in=",shared_incoming,
			" batches=",batches," triangles=",budget," grass=",blades," near_reeds=",reeds)
	if season=="spring":expect(reeds>0,"empty near reed sample")
	expect(outgoing>0 and incoming>0 and kept>0 and extras>0,"empty meadow seam sample")
	expect(shared_outgoing>0 and shared_incoming>0,"empty middle-distance seam sample")
	expect(shared>0 and missing==0 and changed==0,"grass did not retain the same transform and mesh")
	field.player.free()
	field.scenery.free()
	field.highland.free()
	field.water_fx.free()
	field.free()

func _initialize():
	run.call_deferred()

# Optional GL Compatibility check, separate process from the placement probe.
# Run at 640x360 with --disable-render-loop --fixed-fps 60 and append
# -- --meadow-render. A real shared and extra root use one MultiMesh. Each
# half of the orthographic frame should be stable on a return to the same XZ.
func render_meadow():
	var field=preload("res://art/d/field.gd").new()
	var layer=Node3D.new()
	root.add_child(layer)
	var cam=Camera3D.new()
	layer.add_child(cam)
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=1.5
	cam.position=Vector3(0,.4,4)
	cam.current=true
	cam.environment=Environment.new()
	cam.environment.background_mode=Environment.BG_COLOR
	cam.environment.background_color=Color.BLACK
	# This isolated shader sample has no playable map to clear the loading veil.
	for overlay in root.find_children("*","CanvasLayer",true,false):overlay.visible=false
	var blade=load("res://art/shared/plants/blade.tres")
	blade.shader=load("res://art/d/looks/light/herbs.gdshader")
	blade.set_shader_parameter("paper",field.PAPER)
	await render_pair(field,layer,"grass_1_0",blade)
	await render_pair(field,layer,"reed_0_0",load("res://art/d/reed/reed.tres"))
	blade.shader=load("res://art/d/snow/herbs.gdshader")
	await render_pair(field,layer,"grass_1_0",blade)
	for node in [field.scenery,field.highland,field.water_fx,field.valley,field,layer]:node.free()

func render_pair(field,layer,key:String,material:ShaderMaterial):
	var batch=Node3D.new()
	layer.add_child(batch)
	var pair=[Transform3D(Basis.IDENTITY,Vector3(-.72,0,0)),Transform3D(Basis.IDENTITY,Vector3(.72,0,0))]
	field.commit(batch,{key:pair},{key:1})
	material.set_shader_parameter("wind",0.)
	var sizes:=[]
	for dist in [4.,6.4,7.4,9.,12.,7.4,4.,16.4,17.4,19.,22.,17.4,4.]:
		material.set_shader_parameter("actor_base",Vector3(.72,0,-dist))
		await process_frame
		await process_frame
		RenderingServer.force_draw(false,0.0)
		var img=root.get_texture().get_image()
		var counts=[0,0]
		var bg=img.get_pixel(0,0)
		for x in img.get_width():
			var side:=int(x>=img.get_width()/2)
			for y in img.get_height():
				if img.get_pixel(x,y)!=bg:counts[side]+=1
		print("MEADOW ",material.shader.resource_path," ",key," ",dist," shared=",counts[0]," detail=",counts[1])
		if dist<=12.:
			expect(counts[0]>0 and (sizes.is_empty() or counts[0]==sizes[0][0]),key+" shared plant changed")
		sizes.append(counts)
	expect(sizes[0][1]>sizes[1][1] and sizes[1][1]>sizes[2][1] and sizes[2][1]>0,key+" missing gradual reduction")
	expect(sizes[3][1]==0 and sizes[4][1]==0,key+" detail visible past cut")
	expect(sizes[5]==sizes[2] and sizes[6]==sizes[0],key+" different silhouette on return")
	expect(sizes[0][0]>sizes[7][0] and sizes[7][0]>sizes[8][0] and sizes[8][0]>0,key+" missing outer fade")
	expect(sizes[9]==[0,0] and sizes[10]==[0,0],key+" shared plant visible past cut")
	expect(sizes[11]==sizes[8] and sizes[12]==sizes[0],key+" shared silhouette changed on return")
	batch.free()

func check_meadow_ranges():
	for samples in [495,568,1102]:
		expect(Grid.meadow_prefix(samples)=={495:97,568:111,1102:216}[samples],"changed prefix length")
	for radius in [1,2,3]:
		for x in [-45.,-40.07,-.12,0.,.12,4.,14.,105.]:
			var foot:=Vector2(x,-5.)
			var edge:=minf(fposmod(x,10.),10.-fposmod(x,10.))
			var limits:=Grid.meadow_range(foot,radius)
			expect(is_equal_approx(limits.g,10.*radius+edge-1.) and limits.r<limits.g,
					"fade past seam at "+str(foot))

func check_meadow_compaction():
	# One excluded shared root, one moved and one excluded detail root.
	# The shelter shares the tile footprint but its transforms are local.
	var fit = preload("res://art/shared/clearance.gd").new("d")
	var frame = Transform3D(Basis.IDENTITY, Vector3(38.,139.6,-359.))
	var poses = []
	for i in 4:poses.append(Transform3D(Basis.IDENTITY, Vector3(i,0.,0.)))
	var key = "grass_1_0"
	var starts = {key:2}
	var tables = {key:poses, "fern_0_1":poses.duplicate(), "silver_0_0":[poses[0]]}
	var move = Vector3(2.2,.25,0.)
	fit.herbs.clear()
	fit.herbs[frame*poses[0].origin] = null
	fit.herbs[frame*poses[2].origin] = frame*move
	fit.herbs[frame*poses[3].origin] = null
	var removed = fit.meadow(tables, starts, frame)
	expect(removed.get("grass")==2 and removed.get("silver")==1, "meadow exclusion counts")
	expect(not tables.has("silver_0_0") and tables.fern_0_1.size()==4, "unrelated mesh changed")
	expect(starts[key]==1 and poses.size()==2, "meadow LOD boundary moved")
	expect(poses[0].origin==Vector3.RIGHT and poses[1].origin.is_equal_approx(move), "meadow local origin")

func check_flora_compaction():
	var fit = preload("res://art/shared/clearance.gd").new("d")
	var frame = Transform3D(Basis.IDENTITY, Vector3(38.,139.6,-359.))
	var poses = []
	for i in 4:poses.append(Transform3D(Basis.IDENTITY, Vector3(i,0.,0.)))
	var key = "clubmat_0_1"
	var starts = {key:2}
	var tables = {key:poses, "fern_0_1":poses.duplicate(), "berry":[poses[0]], "shard_1":[poses[0]]}
	var move = Transform3D(Basis(Vector3.FORWARD,.34), Vector3(2.2,.25,0.))
	fit.flora = {"clubmat":{frame*poses[0].origin:null,frame*poses[2].origin:frame*move},
		"berry":{frame*poses[0].origin:null}}
	var removed = fit.meadow(tables, starts, frame)
	expect(removed.get("clubmat")==1 and removed.get("berry")==1, "plant exclusion counts")
	expect(not tables.has("berry") and tables.shard_1.size()==1, "outcrop shrub changed a stone")
	expect(starts[key]==1 and poses.size()==3 and tables.fern_0_1.size()==4, "plant LOD or species changed")
	expect(poses[1].is_equal_approx(move), "tilted leaf local basis")

func run():
	if "--meadow-render" in OS.get_cmdline_user_args():
		await render_meadow()
	else:
		check_meadow_ranges()
		check_meadow_compaction()
		check_flora_compaction()
		ground.setup(MapD.DATA)
		for season in ["spring","summer","autumn","winter"]:check_season(season)
	print("LOD errors=",failures)
	quit(1 if failures else 0)
