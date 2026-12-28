extends Node3D
# D environment on the ground Skin. The map owns gameplay, camera and HUD.
const Ground = preload("res://src/geo/ground.gd")
const PAPER = preload("res://art/shared/hanji.png")
const RECT = Rect2(-240,-432,474,726)
const PX = 2
const TILE = 10
const TILE_MARGIN = .6
const NEAR_SAMPLES = 698
const MID_SAMPLES = 158
const STONES = ["slab","stream","shard","gravel","bedrock","talus","tor"]
const LOW = ["rockfern","clubmat","hosta","rhodo","daylily"]
const SINK = {"talus":.023,"bedrock":.028,"gravel":.008,"tor":.048}
var eco_layer:=OS.get_environment("D_ECO")!="off"
var ink_layer:=OS.get_environment("D_MUK")!="off"

var level
var ground
var player
var mask:Image
var plants := {}
var cells := {}
var last := Vector2i(999,999)
var season := "spring"
var autumn := season in ["autumn",""]
var brush:ShaderMaterial
var brush_layer:CanvasLayer
var brush_index:=0
var winter := season=="winter"
var drift=ShaderMaterial.new()
var scenery := Node3D.new()
var valley := Node3D.new()
var ledger:Dictionary
var clearance=preload("res://art/shared/clearance.gd").new("d")
# Keep the ecological seed separate. A sampled oak's original variant also
# decides whether it becomes a maple. Resolve that before applying shape.
var silhouettes:Dictionary=load_silhouettes()
func load_silhouettes()->Dictionary:
	var layout:Dictionary={}
	if eco_layer:
		var list=JSON.parse_string(FileAccess.get_file_as_string("res://art/d/site/silhouettes.json"))
		for entry in list:
			layout[Vector2(entry[0],entry[1])]=entry
	return layout

var habitat:Image
var local_mats=[]
var highland:=Node3D.new()
var distant:={}
var water_fx:=Node3D.new()
var shelter:Node3D
var surface_survey:ImageTexture

var shader_land:ShaderMaterial
var shader_rock:ShaderMaterial
const STYLES = ["base","light","ink","print"]
var clearances=[]
var materials := []
var feature:MultiMesh
var active_style:=""

func register_paint(mat:ShaderMaterial):
	var params:={}
	for uniform in mat.shader.get_shader_uniform_list():
		var param=mat.get_shader_parameter(uniform.name)
		if param!=null:params[uniform.name]=param
	materials.append([mat,mat.shader,params])

# Keep the resource bindings (including alpha atlases and path coverage)
# on the shared materials. Changing a look never rebuilds the terrain or HUD.
func apply_style(mode:String):
	if mode not in STYLES:mode="light"
	if mode==active_style:return
	for entry in materials:
		var mat:ShaderMaterial=entry[0]
		var original:Shader=entry[1]
		var src=original.resource_path
		var shader_path="res://art/d/looks/"+mode+"/"+src.get_file()
		var target=original
		if mode=="light" and "/snow/pigment" in src:target=load("res://art/d/looks/light/snow_pigment.gdshader")
		if mode!="base" and "/snow/" not in src and ResourceLoader.exists(shader_path):
			target=load(shader_path)
		if mat.shader==target:continue
		mat.shader=target
		for key in entry[2]:mat.set_shader_parameter(key,entry[2][key])
	if feature:
		feature.mesh=plants["maple_0_1"] if mode=="base" else load("res://art/d/looks/maple_0_1.res")
	if mode=="light":
		var blade=load("res://art/shared/plants/blade.tres")
		blade.set_shader_parameter("spring",season=="spring")
		blade.set_shader_parameter("site",shader_land.get_shader_parameter("paths"))
		for mat in [shader_land,shader_rock]:
			mat.set_shader_parameter("site",shader_land.get_shader_parameter("paths"))
			mat.set_shader_parameter("freeze",winter)
			mat.set_shader_parameter("wash_field",surface_survey)
	clearances=[]
	for mat in local_mats+[plants["blade"],plants["bark"],plants["maple"],plants["cherry"],plants["oak"],plants["pine"],plants["gold"],plants["azalea"],plants["fern"],plants["silver"]]:
		for uniform in mat.shader.get_shader_uniform_list():
			if uniform.name=="actor_base":clearances.append(mat)
	if mode=="light":
		for mat in [shader_land,shader_rock]:
			mat.set_shader_parameter("pigment_on",ink_layer and OS.get_environment("D_MUK")!="surface")
			mat.set_shader_parameter("muk",ink_layer and OS.get_environment("D_MUK")!="palette")
			mat.set_shader_parameter("sumuk",float(OS.get_environment("D_MUK")=="bold"))
	active_style=mode
	brush_setting()
	print("D STYLE ",active_style," / ",season)


func _ready():
	level=get_parent()
	while level and not level.is_in_group(&"map"):
		level=level.get_parent()
	if not level or level.data.map!="d" or get_parent().get_meta(&"saejae_season","")!="spring":
		push_error("D layout needs the D spring ground host")
		return
	if not level.snapshot().playable: await level.playable
	ground=level.ground
	drift.shader=load("res://art/d/drift.gdshader")
	player=level.player
	scenery.name="Grove"
	add_child(scenery)
	scenery.global_transform=Transform3D.IDENTITY
	var t=Time.get_ticks_msec()
	paths()
	paint()
	_process(0.0)
	await get_tree().physics_frame
	highland.name="Rim"
	scenery.add_child(highland)
	plant_ledge()
	if eco_layer and OS.get_environment("D_CORD")!="off":
		preload("res://art/d/trail/old_tree.gd").new().build(self)
		# The guardian tree and its braid must use the same local axes.
		var braid = scenery.get_node_or_null("Sanang")
		if braid:braid.transform=clearance.fit(braid.transform,false)
	if OS.get_environment("D_SHELTER")!="off":shelter=preload("res://art/d/trail/grotto.gd").new().build(self)
	if OS.get_environment("D_RANGES")!="off":preload("res://art/d/view/ridges.gd").new().build(scenery,season)
	water_fx.name="Waterfall"
	scenery.add_child(water_fx)
	preload("res://art/d/fall/cascade.gd").new().build(water_fx,winter)
	apply_style(OS.get_environment("D_STYLE"))
	print("ECO ",eco_layer," MUK ",ink_layer)
	print("D FIELD ", season," startup_ms=",Time.get_ticks_msec()-t, " tiles=", cells.size())

func paths():
	ledger=JSON.parse_string(FileAccess.get_file_as_string("res://art/d/site/ledger.json" if eco_layer else "res://art/d/site/early.json"))
	mask=load("res://art/d/site/site.res")
	habitat=load("res://art/d/site/habitat.res" if eco_layer else "res://art/d/site/early_habitat.res")
	surface_survey=ImageTexture.create_from_image(load("res://art/d/site/wash.res" if eco_layer else "res://art/d/site/early_wash.res"))
	if eco_layer:
		for key in ["zelkova","hornbeam","willow","gorge_bark"]:
			var grove_mat=load("res://art/shared/plants/"+key+".tres")
			grove_mat.set_shader_parameter("autumn",autumn)
			grove_mat.set_shader_parameter("spring",season=="spring")
			grove_mat.set_shader_parameter("winter",winter)
			local_mats.append(grove_mat)
	for part in ["stone/stone","birch/birch","birch/birch_bark","reed/reed"]:
		var mat=load("res://art/d/"+part+".tres")
		mat.set_shader_parameter("autumn",autumn)
		mat.set_shader_parameter("winter",winter)
		if part.begins_with("birch/"):mat.set_shader_parameter("spring",season=="spring")
		local_mats.append(mat)

func paint():
	shader_land=ShaderMaterial.new()
	shader_land.shader=load("res://art/d/snow/pigment.gdshader" if winter else "res://art/d/pigment.gdshader")
	shader_land.set_shader_parameter("paper",PAPER)
	shader_land.set_shader_parameter("paths",ImageTexture.create_from_image(mask))
	shader_land.set_shader_parameter("path_bounds",Vector4(RECT.position.x,RECT.position.y,RECT.size.x,RECT.size.y))
	shader_land.set_shader_parameter("autumn",autumn)
	shader_rock=shader_land.duplicate()
	shader_rock.set_shader_parameter("wall",true)
	var applied:={}
	for piece in level.get_node("Pieces").get_children():
		var kind=piece.get_meta(&"kind","")
		if kind not in ["ground","wall","boulder","cave"]:continue
		var skin=piece.get_node_or_null("Skin")
		if not skin:continue
		for surface in skin.find_children("*","MeshInstance3D",true,false):
			surface.material_override=shader_land if kind=="ground" else shader_rock
			applied[kind]=applied.get(kind,0)+1
	print("MESHES ",applied)
	var sky=level.get_node("Sky")
	for node in sky.get_children():
		if node is WorldEnvironment:
			var env=node.environment
			env.fog_density=.0054
			env.fog_light_color=Color("95bcdb")
			env.fog_sky_affect=0.
			env.background_mode=Environment.BG_SKY
			env.sky=Sky.new()
			env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
			var clouds=ShaderMaterial.new()
			clouds.shader=load("res://art/d/summer.gdshader")
			clouds.set_shader_parameter("paper",PAPER)
			clouds.set_shader_parameter("elevation",-.052)
			env.sky.sky_material=clouds
			register_paint(clouds)
		if node is DirectionalLight3D and node.shadow_enabled:
			node.rotation_degrees=Vector3(-63.,-49.,0.)
			node.directional_shadow_max_distance=34.
			node.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		if node is MeshInstance3D:node.material_override=shader_rock
	# Preserve the map or player MSAA choice. Brush controls are independent.
	brush_layer=CanvasLayer.new()
	brush_layer.layer=2
	add_child(brush_layer)
	# Keep the dormant material for palette parameters only. No screen quad.
	brush=ShaderMaterial.new()
	brush.shader=load("res://art/d/stroke.gdshader")
	brush_setting()
	if winter:
		for key in ["pine","azalea","fern","bark","blade","silver"]:
			var winter_mat=load("res://art/shared/plants/"+key+".tres")
			var type="wood" if key=="bark" else ("herbs" if key=="blade" else "leaves")
			winter_mat.shader=load("res://art/d/snow/"+type+".gdshader")
			plants[key]=winter_mat
	for nm in ["pine","maple","gold","oak","fern","azalea","silver","cherry"]:
		var ink_leaf=load("res://art/shared/plants/"+nm+".tres")
		if not winter:ink_leaf.set_shader_parameter("autumn",autumn)
		plants[nm]=ink_leaf
	var blade=load("res://art/shared/plants/blade.tres")
	blade.set_shader_parameter("autumn",autumn)
	blade.set_shader_parameter("spring",season=="spring")
	plants["blade"]=blade
	plants["bark"]=load("res://art/shared/plants/bark.tres")
	for mat in [shader_land,shader_rock,brush,drift]+plants.values():
		register_paint(mat)

# Four recent footfalls, in world space. Keep the wake where the foot
# touched the channel, even after the player advances or slows down.
var prints=PackedVector4Array([Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO])
var next_mark=0
var actor_pose:Node3D
var phase_mark=-1

func footprints(delta):
	var pos=player.global_position
	for i in 4:
		if prints[i].w>0.:
			prints[i].w=maxf(.0,prints[i].w-delta*1.48)
			if Vector3(prints[i].x,prints[i].y,prints[i].z).distance_squared_to(pos)>64.:prints[i].w=0.
	var on=Vector2(pos.x,pos.z)
	if not actor_pose:actor_pose=player.get_node_or_null("Skin")
	if player.is_on_floor() and allowed_point(on) and at(mask,on).g>.456 and actor_pose and actor_pose.get("_phase")!=null:
		var step=int(float(actor_pose.get("_phase"))*2.)
		if step!=phase_mark and player.velocity.length()>.23:
			var dir=player.velocity
			dir.y=0.
			var reach=minf(.51,.084*dir.length())
			dir=dir.normalized()
			var pt=pos+dir*reach+dir.cross(Vector3.UP)*(.104 if step==0 else -.104)
			prints[next_mark]=Vector4(pt.x,pt.y,pt.z,1.)
			next_mark=(next_mark+1)%4
		phase_mark=step
	else:
		phase_mark=-1
	shader_land.set_shader_parameter("footprints",prints)

# Keep each axis until the player has crossed its edge by 60 cm. Steering
# along one seam must not repeatedly rebuild the other row or its shadows.
func stream_center(point:Vector2)->Vector2i:
	var center:=Vector2i((point/TILE).floor())
	var offset:=point-(Vector2(last)+Vector2(.5,.5))*TILE
	if absf(offset.x)<TILE*.5+TILE_MARGIN:center.x=last.x
	if absf(offset.y)<TILE*.5+TILE_MARGIN:center.y=last.y
	return center

func _process(_delta):
	if not player:return
	for mat in clearances:mat.set_shader_parameter("actor_base",player.global_position)
	if active_style=="light":
		shader_land.set_shader_parameter("traveller",player.global_position)
		if not winter:footprints(_delta)
		shader_land.set_shader_parameter("running",minf(1.,player.velocity.length()*.33))
	if shelter:shelter.visible=player.global_position.distance_squared_to(Vector3(38,141,-359))<113.*113.
	highland.visible=player.global_position.distance_to(Vector3(4,122,-150))<86.
	water_fx.visible=player.global_position.distance_to(Vector3(-25,86,-138))<213.
	var center=stream_center(Vector2(player.global_position.x,player.global_position.z))
	if center==last:return
	for region in distant:
		var delta=Vector2(region*5)+Vector2(2.5,2.5)-Vector2(center)
		distant[region].visible=delta.length()>10.41 and delta.length()<39.0
	if not valley.is_inside_tree():
		scenery.add_child(valley)
		for a in range(-5,5):
			for b in range(-9,6):
				var rows={}
				for i in 5:
					for j in 5:plant_rows(rows,Vector2i(a*5+i,b*5+j),2,true)
				if rows.is_empty():continue
				var block=Node3D.new()
				distant[Vector2i(a,b)]=block
				valley.add_child(block)
				commit(block,rows)
				var d=(Vector2(a*5+2.5,b*5+2.5)-Vector2(center)).length()
				block.visible=d>10.41 and d<39.0
	last=center
	var keep:={}
	for iz in range(-13,14):
		for ix in range(-13,14):
			var id=center+Vector2i(ix,iz)
			var pos=Vector2(id*TILE)
			if not RECT.intersects(Rect2(pos,Vector2.ONE*TILE)):continue
			var dist=ix*ix+iz*iz
			# Near and far tile ownership use the same parent block, so no
			# uncovered belt of missing trees can form between the two.
			var owner_region=(Vector2(id)/5.).floor()*5.+Vector2(2.5,2.5)
			if owner_region.distance_to(Vector2(center))>10.41:continue
			var lod=0 if dist<=2 else (1 if dist<=9 else 2)
			keep[id]=true
			if cells.has(id) and cells[id].get_meta("lod")==lod:continue
			if cells.has(id):cells[id].free()
			cells[id]=tile(id,pos,lod)
	for id in cells.keys():
		if not keep.has(id):
			cells[id].free()
			cells.erase(id)

# One catalogue for all seasons, with fixed world roots for trees and stone.
func allowed_point(p:Vector2):
	return RECT.has_point(p)

func at(map:Image,p:Vector2):
	return map.get_pixelv(Vector2i((p-RECT.position)*PX))

func path_dist(p:Vector2)->float:
	return (1.-at(mask,p).r)*4.5

func put(table:Dictionary,kind:String,lod:int,variant:int,p:Vector2,y:float,s:float,angle:float):
	var key="%s_%d_%d"%[kind,lod,variant]
	if not table.has(key):table[key]=[]
	var rot=Basis(Vector3.UP,angle).scaled(Vector3.ONE*s)
	table[key].append(Transform3D(rot,Vector3(p.x,y,p.y)))

func stand(row:Array)->String:
	var k:String=row[0]
	var patchiness=sin(.127*row[1]+.067*row[2])+cos(.083*row[2]-.038*row[1])
	if k=="deciduous":
		if winter:return "birch"
		if season=="spring":return "cherry"
		if autumn:return "maple" if patchiness<.48 else "gold"
		return "oak"
	if k=="oak":
		if winter:return "pine"
		# High crown at the rear edge of the prayer clearing. Low maple
		# fans obscure both the threshold and the approach from the south.
		if autumn and absf(row[1]-37.)<4.5 and row[2]>-341. and row[2]<-337.:return "oak"
		if autumn and (patchiness>.37 or row[5]==1):return "gold" if patchiness>.94 else "maple"
		if season=="spring" and patchiness>.78:return "cherry"
	return k

func plant_rows(tables,id,lod,far=false):
	for row in ledger.get("%d,%d"%[id.x,id.y],[]):
		var k:String=row[0]
		var point=Vector2(row[1],row[2])
		var width:float=row[3]
		var angle:float=row[4]
		var variant:int=int(row[5])
		var x=point.x
		var z=point.y
		var h=ground.height(x,z)
		if k in STONES:
			if far or (lod==2 and width<.91) or not clearance.keep(point):continue
			if lod==2 and k=="gravel":continue
			var key=k+"_"+str(variant)
			if not tables.has(key):tables[key]=[]
			var span=maxf(.16,width*.30)
			var n=Vector3(ground.height(x-span,z)-ground.height(x+span,z),2.*span,ground.height(x,z-span)-ground.height(x,z+span)).normalized()
			var normal=Vector3.UP.slerp(n,.95 if k in ["talus","gravel","bedrock"] else .78)
			var rot=Basis(Quaternion(Vector3.UP,normal))*Basis(Vector3.UP,angle)
			tables[key].append(Transform3D(rot.scaled(Vector3.ONE*width),Vector3(x,h-float(SINK.get(k,.048))*width,z)))
			continue
		k=stand(row)
		if silhouettes.has(point):
			var choice:Array=silhouettes[point]
			variant=int(choice[2])
			angle=float(choice[3])
		var dy=absf(h-ground.height(x+.29,z))+absf(h-ground.height(x,z+.29))
		put(tables,k,lod,variant,point,h-.078-minf(.55,dy*.54),width,angle)

func tile(id:Vector2i,origin:Vector2,lod:int):
	var batch=Node3D.new()
	batch.set_meta("lod",lod)
	scenery.add_child(batch)
	var tables={}
	var detail_starts:={}
	var survey := is_inside_tree() and get_tree().has_method(&"survey_meadow")
	plant_rows(tables,id,lod)
	var rng=RandomNumberGenerator.new()
	if lod<2:
		if (autumn or season=="spring") and lod==0 and not survey:
			rng.seed=hash(Vector3i(id.x,id.y,1984))
			scatter(batch,origin,rng)
		rng.seed=hash(Vector3i(id.x,id.y,702))
		# Prefix sampling. Lower LOD keeps a subset of the very same roots.
		for i in (NEAR_SAMPLES if lod==0 else MID_SAMPLES):
			var p=origin+Vector2(rng.randf(),rng.randf())*TILE
			var f=rng.randf()
			var r=rng.randf()
			var d=rng.randf()
			var rot=rng.randf()*TAU
			if not allowed_point(p):continue
			var land=at(mask,p)
			var eco=at(habitat,p)
			if eco.g<.5 or eco.a<.069:continue
			var path=(1.-land.r)*4.5
			var water=(.5-land.g)*20.
			if path<.86+.47*f or water<.08:continue
			var h=ground.height(p.x,p.y)
			var m=Vector2(ground.height(p.x+.24,p.y)-h,ground.height(p.x,p.y+.24)-h).length()
			if m>.315:continue
			var shade=(1.-smoothstep(1.,4.7,eco.r*9.))
			var light=land.b*(1.-.77*shade)
			var band=sin(.76*p.x-.39*p.y)+.72*cos(1.15*p.y+.52*p.x)+.34*sin(2.27*p.x+.97*p.y)
			var cluster=.65*eco.b+.35*smoothstep(-1.04,1.13,band)
			var k="grass"
			var s=(.63+.52*d)*smoothstep(.45,1.64,path)*(.68+.59*cluster)
			# Sparse colonies with shared centres, not white noise on every tile.
			var outcrop=3.2*eco.a
			var patch=sin(.91*p.x+.54*p.y)+.79*sin(.63*p.y-.19*p.x)+.31*cos(band*2.)
			var summer=season=="summer"
			var group=eco_layer and not winter and path>1.17 and patch>-.31
			var rough=outcrop<1.43 and outcrop>.36 and water>.47
			if group and rough and summer and path>2.16 and water>2. and m>.078 and r<.097 and light>.29 and patch>.11:
				k="rhodo"
				s=.81+.32*f
			elif group and rough and f<.57 and outcrop<1.12:
				k="clubmat" if light<.37 or water<2.1 else "rockfern"
				s=.88+.48*r
			elif group and summer and shade>.24 and light<.52 and water>.97 and f<.22:
				k="hosta"
				s=.77+.37*r
			elif group and summer and light>.5 and cluster>.37 and water>1.7 and r<.092 and patch>.54:
				k="daylily"
				s=.77+.33*f
			elif water<1.6 and d<.24 and band>-.45 and not winter:
				k="reed"
				s*=.74+.39*r
				rot=land.a*TAU+r*1.7
			elif water<.46 or r>.39+.65*cluster:continue
			elif winter:
				if f>.44:continue
				k="silver" if f<.037 and band>.44 else "grass"
				s*=.72
			elif autumn and light>.49 and cluster>.405 and f<.254 and path>1.63 and water>2.2:
				k="silver"
				s*=.91
			elif f<.15 and (water<4.2 or light<.35) and cluster>.36:
				k="fern"
			elif season=="spring" and path>1.94 and f<.119 and band>.51 and water>1.36 and eco.b>.35:
				k="azalea"
				s*=.76+.18*band
			elif f>(.93 if autumn else .83) and band>.69 and light>.34 and cluster>.45:
				k="yellow" if eco.b>.642 else "flower"
				s*=.94
			elif cluster<.29 and f>.40:continue
			else:
				s*=.96-.19*shade+.09*band
				rot=1.6+.43*band+.55*f
			if s<.31:continue
			var detail=1 if lod==0 else 2
			if lod==0 and (i%7==0 or k in ["silver","flower","yellow"]):detail=0
			# Retain the same blade fan as well as the root across the seam.
			# Extra close-up clumps still get the full-detail accents.
			if k=="grass" and i<MID_SAMPLES:detail=1
			if k=="reed" or k in LOW:detail=lod
			var var_id=i%3
			# Pink stands dominate. Gold is restricted to occasional patches.
			if k=="azalea" and var_id==1 and eco.b<.69:var_id=0 if i%2 else 2
			if k in ["clubmat","rockfern"] and m>.241:continue
			# Per mesh, the extra meadow instances always follow the common
			# prefix. Reeds use a separate shader. Hand-placed batches never
			# supply a boundary and retain their original height at all ranges.
			if i>=MID_SAMPLES and k!="reed":
				var group_key:="%s_%d_%d"%[k,detail,var_id]
				if not detail_starts.has(group_key):
					detail_starts[group_key]=tables[group_key].size() if tables.has(group_key) else 0
			if k in ["clubmat","rockfern"]:
				# Short creeping stems follow the slope at the same point as the root.
				var normal=Vector3(ground.height(p.x-.15,p.y)-ground.height(p.x+.15,p.y),.3,ground.height(p.x,p.y-.15)-ground.height(p.x,p.y+.15)).normalized()
				var tilt=Basis(Quaternion(Vector3.UP,normal))*Basis(Vector3.UP,rot)
				var key="%s_%d_%d"%[k,detail,var_id]
				if not tables.has(key):tables[key]=[]
				tables[key].append(Transform3D(tilt.scaled(Vector3.ONE*s),Vector3(p.x,h-(.005 if k=="clubmat" else .01),p.y)))
			else:
				var depth=.04 if k=="rhodo" else (.016 if k in LOW else .028+m*.19)
				put(tables,k,detail,var_id,p,h-depth,s,rot)
	if season=="spring" and eco_layer:clearance.meadow(tables,detail_starts)
	if survey:
		get_tree().survey_meadow(tables)
	else:
		commit(batch,tables,detail_starts)
	return batch

func resource(key:String):
	var k=key.get_slice("_",0)
	var base="res://art/shared/plants/"
	if k in ["reed","birch"]:base="res://art/d/"+k+"/"
	if k in STONES:base="res://art/d/stone/"
	var source=load(base+key+".res")
	if not winter or k not in ["birch","pine"]:return source
	var lod=int(key.get_slice("_",1))
	if k=="pine" and lod==0:return source
	return winter_tree(source,k,lod)

# Bake the winter-only adjustment once per model. Keep the originals and
# shared material bindings intact for other seasons. Birch has no winter
# foliage; omit its discarded surface entirely, including the shadow pass.
func winter_tree(source:ArrayMesh,k:String,lod:int)->ArrayMesh:
	var mesh=ArrayMesh.new()
	for layer in (1 if k=="birch" else 2):
		var data=source.surface_get_arrays(layer)
		var tint:PackedColorArray=data[Mesh.ARRAY_COLOR]
		if k=="birch" and lod>0:
			# Red encodes stem radius as 1180 * metres / 255. Widen only
			# secondary strokes. Root anchors and trunk axes stay fixed.
			var points:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
			var normals:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
			for i in points.size():
				var weight=(1.-smoothstep(.24,.45,tint[i].r))
				points[i]+=normals[i]*weight*(.013 if lod==1 else .031)
			data[Mesh.ARRAY_VERTEX]=points
		elif k=="pine" and layer==1:
			# The broader cards replace separate dark needles and white
			# caps. Rebalance the exposed-crown channel of those cards.
			for i in tint.size():
				tint[i].r=maxf(0.,tint[i].r-(.226 if lod==1 else .14))
			data[Mesh.ARRAY_COLOR]=tint
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
		mesh.surface_set_name(layer,source.surface_get_name(layer))
		mesh.surface_set_material(layer,source.surface_get_material(layer))
	return mesh

# Generated by qa/roots/root_shapes.py from both near and middle meshes.
const ROOT_ENDS = {
	"oak_0": [Vector3(1.29049547, -0.25000000, 0.12057699), Vector3(0.45350873, -0.25000000, 1.10286001), Vector3(-0.37114533, -0.25000000, 1.34382638), Vector3(-1.35169847, -0.25000000, 0.26559190), Vector3(-1.04315848, -0.25000000, -0.64467991), Vector3(-0.01011400, -0.25000000, -1.06689923), Vector3(0.90657109, -0.25000000, -0.81766783)],
	"oak_1": [Vector3(1.03484815, -0.25000000, 0.24234520), Vector3(0.75824953, -0.25000000, 1.05719721), Vector3(-0.63850198, -0.25000000, 1.10185966), Vector3(-1.02014800, -0.25000000, 0.44663013), Vector3(-0.83854334, -0.25000000, -0.64059023), Vector3(0.10089863, -0.25000000, -1.32679227), Vector3(0.94137090, -0.25000000, -0.78954547)],
	"oak_2": [Vector3(0.96477560, -0.25000000, 0.08787546), Vector3(0.47120832, -0.25000000, 0.96405991), Vector3(-0.42719974, -0.25000000, 1.23403435), Vector3(-1.31944190, -0.25000000, 0.44712782), Vector3(-0.82187097, -0.25000000, -0.43585657), Vector3(-0.05457091, -0.25000000, -1.08208992), Vector3(0.62340669, -0.25000000, -0.68458586)],
	"zelkova_0": [Vector3(1.38683611, -0.25000000, 0.35528811), Vector3(0.88213548, -0.25000000, 0.98051005), Vector3(-0.19622258, -0.25000000, 1.80605847), Vector3(-0.88098446, -0.25000000, 1.20025171), Vector3(-1.45396357, -0.25000000, 0.37184671), Vector3(-1.11437262, -0.25000000, -0.52986830), Vector3(-0.53751886, -0.25000000, -1.66363294), Vector3(0.69729917, -0.25000000, -1.83587410), Vector3(1.15150346, -0.25000000, -0.60565629)],
	"zelkova_1": [Vector3(1.66246105, -0.25000000, 0.15815347), Vector3(1.10660149, -0.25000000, 1.22806413), Vector3(0.01893010, -0.25000000, 1.31502729), Vector3(-0.84529367, -0.25000000, 1.10252551), Vector3(-1.24813552, -0.25000000, 0.14891279), Vector3(-1.23079745, -0.25000000, -0.83659659), Vector3(-0.28941514, -0.25000000, -1.18017966), Vector3(0.33544313, -0.25000000, -1.38274252), Vector3(1.67480439, -0.25000000, -0.77970562)],
	"zelkova_2": [Vector3(1.68321435, -0.25000000, 0.47668877), Vector3(1.24033235, -0.25000000, 1.50640853), Vector3(0.13782002, -0.25000000, 2.03602275), Vector3(-0.97743814, -0.25000000, 1.49707222), Vector3(-1.67182453, -0.25000000, 0.32336460), Vector3(-1.02558509, -0.25000000, -0.75699868), Vector3(-0.66567196, -0.25000000, -1.67850369), Vector3(0.78988691, -0.25000000, -1.82992086), Vector3(1.25772327, -0.25000000, -0.95861023)],
	"cherry_0": [Vector3(0.82547948, -0.25000000, 0.25543567), Vector3(0.68517057, -0.25000000, 0.91867945), Vector3(-0.39003086, -0.25000000, 0.68965450), Vector3(-0.83102568, -0.25000000, 0.19413670), Vector3(-0.98055298, -0.25000000, -0.52820981), Vector3(-0.06160921, -0.25000000, -0.73519748), Vector3(0.64142238, -0.25000000, -0.64489148)],
	"cherry_1": [Vector3(0.83007965, -0.25000000, 0.08841442), Vector3(0.64116736, -0.25000000, 0.92562317), Vector3(-0.54351002, -0.25000000, 0.99087882), Vector3(-1.04441644, -0.25000000, 0.18709372), Vector3(-0.70433310, -0.25000000, -0.52829153), Vector3(-0.06022605, -0.25000000, -1.02142187), Vector3(0.70562998, -0.25000000, -0.49191342)],
	"cherry_2": [Vector3(1.09923238, -0.25000000, 0.33861831), Vector3(0.37994763, -0.25000000, 0.70056417), Vector3(-0.40226740, -0.25000000, 1.04626283), Vector3(-0.98874463, -0.25000000, 0.43491753), Vector3(-0.82267204, -0.25000000, -0.67882074), Vector3(0.07778612, -0.25000000, -1.04719384), Vector3(0.73474035, -0.25000000, -0.78350063)],
	"gold_0": [Vector3(0.86326669, -0.25000000, 0.10217391), Vector3(0.37327336, -0.25000000, 0.87725183), Vector3(-0.32027839, -0.25000000, 0.72235064), Vector3(-0.76624375, -0.25000000, 0.21477701), Vector3(-0.57735351, -0.25000000, -0.51070471), Vector3(-0.03046697, -0.25000000, -1.09950925), Vector3(0.63308559, -0.25000000, -0.54123552)],
	"gold_1": [Vector3(0.78126728, -0.25000000, 0.08632171), Vector3(0.42258462, -0.25000000, 0.92586823), Vector3(-0.51299827, -0.25000000, 0.94047964), Vector3(-0.84180097, -0.25000000, 0.37411439), Vector3(-0.61485315, -0.25000000, -0.46543029), Vector3(0.02963538, -0.25000000, -0.79303788), Vector3(0.54250078, -0.25000000, -0.55428043)],
	"gold_2": [Vector3(0.69879195, -0.25000000, 0.13371862), Vector3(0.53958104, -0.25000000, 0.74842059), Vector3(-0.32239289, -0.25000000, 1.00927312), Vector3(-0.75233584, -0.25000000, 0.31577050), Vector3(-0.96732376, -0.25000000, -0.52439253), Vector3(0.06351479, -0.25000000, -0.92835114), Vector3(0.71222793, -0.25000000, -0.48389137)],
	"maple_0": [Vector3(0.77846621, -0.25000000, 0.05073048), Vector3(0.46578034, -0.25000000, 0.90710970), Vector3(-0.21572755, -0.25000000, 0.78311583), Vector3(-0.86939629, -0.25000000, 0.38378323), Vector3(-0.77060305, -0.25000000, -0.42078635), Vector3(0.07434431, -0.25000000, -0.86704464), Vector3(0.59535944, -0.25000000, -0.45259558)],
	"maple_1": [Vector3(0.66681332, -0.25000000, 0.17371033), Vector3(0.46152668, -0.25000000, 0.74176672), Vector3(-0.38736981, -0.25000000, 0.79874301), Vector3(-0.69317720, -0.25000000, 0.26317249), Vector3(-0.62684042, -0.25000000, -0.33332468), Vector3(0.01419262, -0.25000000, -0.83989796), Vector3(0.59595228, -0.25000000, -0.41802493)],
	"maple_2": [Vector3(0.89124634, -0.25000000, 0.04487044), Vector3(0.43318062, -0.25000000, 0.94047282), Vector3(-0.26723284, -0.25000000, 0.77189718), Vector3(-0.71664235, -0.25000000, 0.26485857), Vector3(-0.68335781, -0.25000000, -0.39184769), Vector3(-0.14008133, -0.25000000, -1.03779381), Vector3(0.66997857, -0.25000000, -0.70842518)],
	"pine_0": [Vector3(1.13236176, -0.25000000, 0.31909119), Vector3(0.46717064, -0.25000000, 1.09788638), Vector3(-0.51619199, -0.25000000, 1.22780528), Vector3(-0.93732089, -0.25000000, 0.33044710), Vector3(-1.20330421, -0.25000000, -0.77155916), Vector3(-0.09371817, -0.25000000, -0.99693766), Vector3(1.20482206, -0.25000000, -0.80457758)],
	"pine_1": [Vector3(1.39044453, -0.25000000, 0.19578817), Vector3(0.44295903, -0.25000000, 0.89059022), Vector3(-0.34836131, -0.25000000, 1.08019131), Vector3(-1.41186565, -0.25000000, 0.23115838), Vector3(-0.89846048, -0.25000000, -0.76578582), Vector3(-0.00788372, -0.25000000, -1.08180340), Vector3(0.95704399, -0.25000000, -0.76007778)],
	"pine_2": [Vector3(1.07028762, -0.25000000, 0.32339212), Vector3(0.78910553, -0.25000000, 1.06268484), Vector3(-0.68028712, -0.25000000, 1.27055986), Vector3(-1.21087144, -0.25000000, 0.25889540), Vector3(-0.74240952, -0.25000000, -0.65590706), Vector3(-0.11510285, -0.25000000, -1.45558934), Vector3(1.05729395, -0.25000000, -0.78310264)],
}

# D uses the same root tips on the near and middle meshes. Fit once per
# active root position and reuse across both distances. The packed values
# drive wood vertices only. Keep the trunk axis, crown and shadows aligned.
var root_fit_cache:Dictionary={}
func root_fit(key:String, pose:Transform3D, crest:=false)->Color:
	var origin:=pose.origin
	if root_fit_cache.has(origin):return root_fit_cache[origin]
	var reach:=1.0
	var gap:=0.0
	for factor in [1.,.90,.80,.70,.60,.50,.40,.30,.20,.10,.05,0.]:
		reach=factor
		gap=-INF
		for tip in ROOT_ENDS[key]:
			var v:Vector3=pose.basis*tip
			var x=origin.x+v.x*reach
			var z=origin.z+v.z*reach
			var surface=ground.height(x,z)
			if crest:
				# The grid describes the valley below the playable wall cap.
				var query=PhysicsRayQueryParameters3D.create(Vector3(x,origin.y+2.,z),Vector3(x,origin.y-2.,z),1)
				var hit=level.get_world_3d().direct_space_state.intersect_ray(query)
				if hit.is_empty():
					gap=INF
					break
				surface=hit.position.y
			gap=maxf(gap,origin.y+v.y-surface)
		if gap<=.38:break
	if not is_finite(gap):
		# Reject a missing supporting cap during bake. Never upload an
		# infinite depth if a scene's collision changes after packaging.
		push_error("Missing root support for %s at %s" % [key,origin])
		return Color(0.,0.,0.,1.)
	var depth:=maxf(0.,gap+.04)/pose.basis.y.length()
	var fit:=Color(1.-reach,depth,1.,1.)
	root_fit_cache[origin]=fit
	return fit

# A near tile can switch at TILE - TILE_MARGIN from its closest edge.
# The centre roots have up to half a tile more breathing room. Varying
# the end distance by root avoids a single visible ring around the player.
func meadow_range(foot:Vector2)->Color:
	var local:=foot.posmod(float(TILE))
	var inset:=minf(minf(local.x,local.y),TILE-maxf(local.x,local.y))
	# Allow 40 cm of overshoot at the first new frame after a crossing.
	var end:=TILE-TILE_MARGIN+inset-.40
	return Color(end-3.20,end,0.,1.)

func commit(batch,tables,detail_starts:Dictionary={}):
	# The waterfall bank shares the crest batch. The shelter uses local poses.
	if batch==highland or batch.name==&"PassShelter":
		if season=="spring" and eco_layer:clearance.meadow(tables,{},batch.transform)
		if is_inside_tree() and get_tree().has_method(&"survey_meadow"):
			get_tree().survey_meadow(tables,batch.transform,true)
	for key:String in tables:
		if not plants.has(key):plants[key]=resource(key)
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=plants[key]
		if batch==highland and key=="maple_0_1":feature=mm
		var shape:=key.get_slice("_",0)+"_"+key.get_slice("_",2)
		var fit_roots:=key.get_slice("_",1) in ["0","1"] and ROOT_ENDS.has(shape)
		var is_tree:=key.get_slice("_",0) in ["oak","pine","maple","gold","cherry","birch","willow","hornbeam","zelkova"]
		var stone:=key.get_slice("_",0) in STONES
		var audit:bool=(is_tree or stone) and (batch==highland or batch.has_meta(&"survey")) and is_inside_tree() and get_tree().has_method(&"survey_instance")
		var detail_start:int=detail_starts.get(key,-1)
		var has_params:=fit_roots or (eco_layer and is_tree) or detail_start>=0
		var bent:=false
		mm.use_custom_data=has_params
		# Explicit white instance tint keeps the custom fit out of the
		# leaf color channels on GL Compatibility.
		mm.use_colors=has_params
		mm.instance_count=tables[key].size()
		for i in mm.instance_count:
			var pose:Transform3D=tables[key][i]
			if is_tree or stone:pose=clearance.fit(pose,stone)
			mm.set_instance_transform(i,pose)
			var data=Color(0.,0.,0.,1.)
			if has_params:
				if fit_roots:data=root_fit(shape,pose,batch==highland)
				var foot:=Vector2(pose.origin.x,pose.origin.z)
				if detail_start>=0 and i>=detail_start:
					data=meadow_range(foot)
				elif is_tree and silhouettes.has(foot):
					var style:=int(silhouettes[foot][4])
					if style>0:
						data.a=.25 if style==1 else .625
						bent=true
				mm.set_instance_color(i,Color.WHITE)
				mm.set_instance_custom_data(i,data)
			if audit:get_tree().survey_instance(key,mm.mesh,pose,data,stone,batch==highland)
		var draw=MultiMeshInstance3D.new()
		draw.multimesh=mm
		draw.set_meta("catalog",key)
		draw.extra_cull_margin=2.85 if bent else .46
		if key.get_slice("_",0) in LOW or "_0_" not in key or key.get_slice("_",0) in ["grass","silver","fern","flower","yellow"]:
			draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.add_child(draw)

func scatter(batch,origin,rng,crest=0.):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var palette=["ffc0c9","ffe3dd","ffa9c6","ffeaef","f9c4e0"]
	if autumn:palette=["ed4210","ff8724","da3813","fb6933","ffca2a","da2711"]
	var count=0
	for i in (84 if crest else 720):
		var air=i<18 or crest>0.
		var x=origin.x+rng.randf()*TILE
		var z=origin.y+rng.randf()*TILE
		if not allowed_point(Vector2(x,z)):continue
		var d=path_dist(Vector2(x,z))
		if autumn and z> -157. and z< -147. and abs(x-4.)<9.:continue
		if not crest and (at(mask,Vector2(x,z)).g>.46 or at(habitat,Vector2(x,z)).g<.5):continue
		if d>2.65 and not air:continue
		if not air and d<.78 and rng.randf()<.62+.31*sin(.85*z-.46*x): continue
		var radius=rng.randf_range(.046,.074) if autumn else rng.randf_range(.021,.052)
		var dy=rng.randf_range(.4,6.1) if air else .018
		var pos=Vector3(x,(crest if crest else ground.height(x,z))+dy,z)
		count+=1
		var angle=rng.randf_range(0,TAU)
		var u=Vector3(cos(angle),0,sin(angle))
		var v=Vector3(-sin(angle),0,cos(angle))
		if air:
			v=v.rotated(u,rng.randf_range(.6,2.4))
			u=u.rotated(v,rng.randf_range(-1.3,1.3))
		else:
			u.y=(ground.height(x+.07*u.x,z+.07*u.z)-ground.height(x-.07*u.x,z-.07*u.z))/.14
			v.y=(ground.height(x+.07*v.x,z+.07*v.z)-ground.height(x-.07*v.x,z-.07*v.z))/.14
		var col=Color(palette[rng.randi_range(0,palette.size()-1)])
		var twist=rng.randf_range(.02,.23)
		st.set_uv(Vector2(rng.randf_range(0.,TAU),rng.randf_range(.12,1.) if air else 0.))
		st.set_uv2(Vector2(dy,0.))
		st.set_normal((Vector3.UP+.28*u).normalized())
		var prev=pos
		var n=28 if autumn else 9
		for j in (n+1):
			var t=TAU*float(j)/n
			var width=1. if not autumn else [1.,.61,.425,.70][j%4]*(.76+.30*cos(t))
			var lateral=sin(t)*(.56 if not autumn else .95)
			var p=pos+radius*(u*cos(t)*width+v*lateral*width+Vector3.UP*twist*absf(lateral))
			if j:
				st.set_color(col.darkened(.21))
				st.add_vertex(pos)
				st.set_color(col)
				st.add_vertex(prev)
				st.set_color(col.lightened(.11))
				st.add_vertex(p)
			prev=p
	if not count:return
	var petals=MeshInstance3D.new()
	petals.mesh=st.commit()
	petals.material_override=drift
	petals.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	petals.extra_cull_margin=6.2
	batch.add_child(petals)

# Only the D wall crest needs a second surface lookup. The top spans
# far above Ground.height(). Sample its walkable collider once, never add one.
func plant_ledge():
	var state=level.get_world_3d().direct_space_state
	var alt=level.anchor("d_w1").y
	var tables:={}
	var rng=RandomNumberGenerator.new()
	rng.seed=341
	var n=0
	# Measure the walkable top, not the valley floor. Leave the central view open.
	var trees=[[8.72,-151.82,"maple",.83,1.65,1],[-3.18,-149.9,"gold",.55,.8,2],[-7.76,-151.82,"pine",.84,1.7,1]]
	if season=="spring":
		trees=[[8.67,-151.82,"cherry",.84,1.4,1],[-2.82,-149.9,"pine",.71,1.78,1],[-7.76,-151.82,"cherry",.84,.85,0]]
		scatter(highland,Vector2(-1,-155.5),rng,alt)
	elif season=="summer":
		trees=[[7.65,-151.82,"bamboo",1.,.0,0],[10.23,-149.9,"bamboo",.91,.54,0],[8.91,-151.14,"bamboo",1.17,1.78,0],[-4.34,-151.9,"bamboo",.78,2.4,0],[-3.18,-149.9,"oak",.63,-.43,2],[-7.76,-151.82,"pine",1.,.73,2]]
	elif winter:
		trees=[[8.13,-151.82,"pine",.79,.61,2],[6.62,-153.16,"berry",.89,-.58,0],[6.96,-152.67,"berry",1.14,1.84,0],[2.,-151.31,"berry",.91,2.61,0],[2.65,-152.33,"berry",.77,.7,0],[-.44,-151.59,"berry",.92,.1,0],[-3.18,-149.9,"pine",.61,1.76,1],[-7.76,-151.82,"pine",.85,.94,0]]
	for item in trees:
		var root_pos=Vector2(item[0],item[1])
		var spot=state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(root_pos.x,alt+2.,root_pos.y),Vector3(root_pos.x,alt-4.,root_pos.y),1))
		if not spot.is_empty() and spot.normal.y>.76:
			if item[2] in ["bamboo","berry"]:
				var prop=MeshInstance3D.new()
				prop.mesh=load("res://art/d/looks/"+item[2]+".res")
				prop.transform=Transform3D(Basis(Vector3.UP,item[4]).scaled(Vector3.ONE*item[3]),spot.position-Vector3.UP*.04)
				prop.extra_cull_margin=.2
				prop.set_meta("catalog",item[2])
				highland.add_child(prop)
			else:
				put(tables,item[2],0,item[5],root_pos,spot.position.y-.09,item[3],item[4])
			print("LEDGE ",item[2]," ",spot.position)
	for i in 2780:
		var x=rng.randf_range(-6.,14.)
		var z=rng.randf_range(-156.4,-147.6)
		var p=Vector2(x,z)
		var edge=absf(x-3.85+.80*sin((z+152.)*.72))
		if edge<rng.randf_range(.35,1.33):continue
		var ray=PhysicsRayQueryParameters3D.create(Vector3(x,alt+2.,z),Vector3(x,alt-3.,z),1)
		var hit=state.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y<.76 or hit.collider.name==&"slick":continue
		var h=hit.position.y
		var size=rng.randf_range(.70,1.22)*smoothstep(.31,1.26,edge)
		var band=sin(x*1.8+z*.52)+cos(x*1.5-z*1.34)
		var k="grass"
		var sunny_bank=at(mask,p).b>.56 and x>4.8
		if autumn and (i%6<2 if sunny_bank else i%6==0) and band>-.42 and edge>1.26:
			k="silver"
			size*=.88 if sunny_bank else .71
		elif winter and i%37==0 and band>.17 and edge>5.0:
			k="azalea"
			size*=.67
		elif season=="spring" and i%11==0 and band>.02 and edge>1.8:
			k="azalea"
			size*=.76
		elif season=="summer" and i%7==0 and edge>1.62 and band>-.05:
			k="fern"
			size*=1.03
		elif winter and i%11==0 and edge>1.55:
			k="silver"
			size*=.58
		elif winter:
			size*=.73
			if i%2==0:continue
		elif i%17==0:k="fern"
		elif i%(17 if autumn else 10)==0:k="flower"
		var orient=rng.randf()*TAU
		if k=="grass":orient=1.6+.43*band+.23*orient
		put(tables,k,0 if i%4==0 or k=="silver" else 1,i%3,p,h-.028,size,orient)
		n+=1
	if autumn:
		var st=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j in 470:
			var z=rng.randf_range(-156.8,-148.25)
			var dx=rng.randf_range(-2.2,2.2)
			if absf(dx)<.65 and rng.randf()<.65:continue
			var x=3.85-.8*sin((z+152.)*.72)+dx
			var hit=state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x,alt+2.,z),Vector3(x,alt-3.,z),1))
			if hit.is_empty() or hit.normal.y<.85 or hit.collider.name==&"slick":continue
			var a=Vector3.RIGHT.slide(hit.normal).normalized().rotated(hit.normal,rng.randf()*TAU)
			var b=a.cross(hit.normal)
			var pos=hit.position+.016*hit.normal
			var r=rng.randf_range(.045,.109)
			var ink=Color(["e6390c","ed490a","fa7a08","fda922","ac390e"][j%5])
			st.set_normal(hit.normal)
			st.set_uv(Vector2.ZERO)
			st.set_uv2(Vector2.ZERO)
			var prev=pos
			for i in 29:
				var w=TAU*i/28.
				var u=pos+r*(a*cos(w)+b*sin(w))*[1.,.51,.27,.54][i%4]+hit.normal*.007*cos(3.*w)
				if i>0:
					st.set_color(ink.darkened(.13))
					st.add_vertex(pos)
					st.set_color(ink)
					st.add_vertex(prev)
					st.set_color(ink.lightened(.08))
					st.add_vertex(u)
				prev=u
		var confetti=MeshInstance3D.new()
		confetti.mesh=st.commit()
		confetti.material_override=drift
		confetti.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		highland.add_child(confetti)
	print("WALL TOP ",n)
	preload("res://art/d/fall/bank.gd").fill(self,tables,state)
	commit(highland,tables)

func brush_setting():
	# Skip the screen copy and full-screen shader entirely in the default view.
	brush_layer.visible=false
	brush.set_shader_parameter("brush_size",[.87,.87,1.21][brush_index])
	brush.set_shader_parameter("strength",[0.,.76,1.][brush_index])
