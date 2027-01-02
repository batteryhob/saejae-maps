extends Node3D
# D environment on the ground Skin. The map owns gameplay, camera and HUD.
const PAPER = preload("res://art/shared/hanji.png")
const LAND = preload("res://art/d/looks/light/pigment.gdshader")
const RECT = Rect2(-240,-432,474,726)
const PX = 2
const StreamGrid = preload("res://art/shared/stream_grid.gd")
const StreamAhead = preload("res://art/shared/stream_ahead.gd")
const Vale = preload("res://art/shared/season/vale.gd")
const Air = preload("res://art/shared/season/air.gd")
var line = preload("res://art/shared/season/ink.gd").new() # 큰 형태를 두르는 먹선
var rooting # 줄기의 물감마다 거는 땅. 밑동이 이것을 따라 앉는다(art/shared/rooting.gd)
const TILE = StreamGrid.SIZE
const NEAR_SAMPLES = StreamGrid.NEAR_SAMPLES
const MID_SAMPLES = StreamGrid.MID_SAMPLES
const PETALS = 720 # 한 칸에 뿌려 보는 꽃잎
const EFFORT = [1800,280,10] # 정밀도마다 한 칸에 드는 일(stream_ahead.gd)
const STONES = ["slab","stream","shard","gravel","bedrock","talus","tor"]
const CREEPERS = ["rockfern","clubmat"]
const SINK = {"talus":.023,"bedrock":.028,"gravel":.008,"tor":.048}
# Every paint the plant and stone meshes share by file. Those in SPRING ask for the season.
const SPRING = ["shared/plants/zelkova","shared/plants/hornbeam","shared/plants/willow","shared/plants/gorge_bark",
	"d/birch/birch","d/birch/birch_bark","shared/plants/blade"]
const PAINTS = ["d/stone/stone","d/reed/reed","shared/plants/bark","shared/plants/maple","shared/plants/cherry",
	"shared/plants/oak","shared/plants/pine","shared/plants/gold"]

# Built.settle() waits for this. A map that was left never sends it, so those
# waits end together with the map.
signal mist_settled

var level
var ground
var player
var mask:Image
var plants := {} # 그물 이름 → 그물
var cells := {}
var ahead := StreamAhead.new(self)
var forest := StreamGrid.new()
var tree_rows := {}
var last := Vector2i(999,999)
var drift=ShaderMaterial.new()
var scenery := Node3D.new()
var valley := Node3D.new()
var ledger:Dictionary
var companions
var footprint # 기도굴처럼 지은 것이 스스로 지키는 자리(art/shared/footprint.gd)
var clearance=preload("res://art/shared/clearance.gd").new("d")
# Keep the ecological seed separate. stand() reads the species from the
# original root, before silhouettes or relocation touch it.
var layout=preload("res://art/shared/grove_layout.gd").new("d",clearance)
var silhouettes:Dictionary=load_silhouettes()
func load_silhouettes()->Dictionary:
	var choices:Dictionary={}
	var list=JSON.parse_string(FileAccess.get_file_as_string("res://art/d/site/silhouettes.json"))
	for entry in list:
		choices[Vector2(entry[0],entry[1])]=entry
	return choices

var habitat:Image
var local_mats=[] # 산수의 물감. 관목(thicket.gd)도 제 물감을 여기에 올린다
var highland:=Node3D.new()
var cliff_meadow:Node3D
var distant:={}
var water_fx:=Node3D.new()

var shader_land:ShaderMaterial
var shader_rock:ShaderMaterial
var backdrop:ShaderMaterial # 맵 밖의 산(Sky/Distance). 벼랑과 같은 물감이되 선 없이 색과 바림만 남긴다
var clearances=[] # 걷는 이를 비켜서는 물감과 그 먹선
var told:=Vector3.INF # clearances에 마지막으로 적은 걷는 이의 자리(actor_base)
var told_count:=0 # 그 자리를 받은 물감의 수
var active_style:="" # 다 차리면 "light". tools/woodland의 검사가 이 값을 기다린다
# grove.gd와 같은 이름으로도 내놓는다. 봄볕(season/bloom/spring.gd)이 D–F를 한 식으로 읽는다.
var built:bool:
	get:return active_style=="light"
var stage:
	get:return level
var ink:
	get:return line
var vale:={}
var copies:={}

# The loader hands every map the same originals, and the constants of shrines.gd and
# candles.gd never let go of the stone. D paints copies, as grove.gd does, so that its
# mist and outline end with the map.
func own(original:Material)->Material:
	if not copies.has(original):copies[original]=original.duplicate()
	return copies[original]

func dressed(original:ArrayMesh)->ArrayMesh:
	var mesh:ArrayMesh=original.duplicate()
	for i in mesh.get_surface_count():mesh.surface_set_material(i,own(mesh.surface_get_material(i)))
	return mesh


func _ready():
	level=get_parent()
	while level and not level.is_in_group(&"map"):
		level=level.get_parent()
	if not level or level.data.map!="d" or get_parent().get_meta(&"saejae_season","")!="spring":
		push_error("D layout needs the D spring ground host")
		return
	if not level.is_playable(): await level.playable
	# A scene change takes the map out of the tree at once and frees it only at
	# the end of the frame. In between a wait still returns, without a world.
	if not is_inside_tree():return
	footprint=preload("res://art/shared/footprint.gd").new(level)
	ground=level.ground
	rooting=preload("res://art/shared/rooting.gd").new(ground)
	drift.shader=load("res://art/d/drift.gdshader")
	player=level.player
	scenery.name="Grove"
	add_child(scenery)
	scenery.global_transform=Transform3D.IDENTITY
	var t=Time.get_ticks_msec()
	read_plan()
	paint()
	_process(0.0)
	await get_tree().physics_frame
	if not is_inside_tree():return
	highland.name="Rim"
	scenery.add_child(highland)
	water_fx.name="Nerukyeoul"
	scenery.add_child(water_fx)
	preload("res://art/shared/hydro/d_water.gd").install(water_fx,level,[shader_land,shader_rock,backdrop])
	plant_ledge()
	cliff_meadow=preload("res://art/d/fall/foot.gd").new().build(self)
	if Air.new(level).ours:preload("res://art/d/view/ridges.gd").new().build(scenery) # 바꾼 하늘은 먼 산까지 맡는다
	outline()
	settle_mist()
	active_style="light"
	print("D FIELD spring startup_ms=",Time.get_ticks_msec()-t, " tiles=", cells.size())
	mist_settled.emit()

# _ready attaches these across two awaits. If the stage is freed in between,
# the ones still waiting have no parent to free them.
func _notification(what:int):
	if what!=NOTIFICATION_PREDELETE:return
	for node:Node3D in [valley,highland,water_fx,scenery]:
		if not node.get_parent():node.free()

func read_plan():
	ledger=JSON.parse_string(FileAccess.get_file_as_string("res://art/d/site/ledger.json"))
	companions=preload("res://art/shared/edge/stand.gd").new("d")
	companions.shrubs(self,scenery,ground)
	ledger=layout.bank(ledger,STONES)
	mask=load("res://art/d/site/site.res")
	habitat=load("res://art/d/site/habitat.res")

func paint():
	var site=ImageTexture.create_from_image(mask)
	shader_land=ShaderMaterial.new()
	shader_land.shader=LAND
	preload("res://art/shared/season/ground_wear.gd").bind(shader_land,level)
	shader_land.set_shader_parameter("paper",PAPER)
	shader_land.set_shader_parameter("path_bounds",Vector4(RECT.position.x,RECT.position.y,RECT.size.x,RECT.size.y))
	shader_land.set_shader_parameter("site",site)
	shader_land.set_shader_parameter("wash_field",ImageTexture.create_from_image(load("res://art/d/site/wash.res")))
	shader_rock=shader_land.duplicate()
	shader_rock.set_shader_parameter("wall",true)
	backdrop=shader_rock.duplicate()
	backdrop.set_shader_parameter("backdrop",true)
	shader_land.set_shader_parameter("root_mask",ImageTexture.create_from_image(load("res://art/d/contact.res")))
	for path in SPRING+PAINTS:
		var mat=own(load("res://art/"+path+".tres"))
		if path in SPRING:mat.set_shader_parameter("spring",true)
		if path.ends_with("/blade"):mat.set_shader_parameter("site",site)
		rooting.dress(mat)
		local_mats.append(mat)
	var applied:={}
	for piece in level.get_node("Pieces").get_children():
		var kind=piece.get_meta(&"kind","")
		if kind not in ["ground","wall","boulder","cave","pine"]:continue
		var skin=piece.get_node_or_null("Skin")
		if not skin:continue
		if kind=="pine":
			# d_pine1.tscn brings the shared mesh, still in its originals. Only the paints
			# the grove shares become D's copies. What the scene dyed itself stays as it is.
			for tree in [skin]+skin.find_children("*","MeshInstance3D",true,false):
				if not tree is MeshInstance3D:continue
				for i in tree.get_surface_override_material_count():
					var paint=tree.mesh.surface_get_material(i)
					if tree.get_surface_override_material(i)==null and copies.has(paint):tree.set_surface_override_material(i,own(paint))
			continue
		# 기도굴은 제 채색과 먹선을 쓰고 산으로 잇는 암반만 벼랑의 붓을 받는다.
		if skin.has_method(&"dress_bank"):
			skin.dress_bank(shader_rock)
			continue
		# 땅의 그림에 딸린 성황당 같은 것에는 땅 물감을 덮지 않는다.
		var shell=skin.get_node("Surface") if kind=="ground" and skin.has_node("Surface") else skin
		for surface in shell.find_children("*","MeshInstance3D",true,false):
			surface.material_override=shader_land if kind=="ground" else shader_rock
			line.trace(surface,kind,true)
			applied[kind]=applied.get(kind,0)+1
	print("MESHES ",applied)
	var air=Air.new(level)
	for ridge in air.hills:ridge.material_override=backdrop # 배경이라 먹선을 두르지 않는다
	air.open(.0028,34.,0.)
	if air.ours:air.sun.rotation_degrees=Vector3(-63.,-49.,0.)

# The outline follows the shader of its plant, and clears the walker with it.
func outline():
	for mat in local_mats+local_mats.map(line.back).filter(func(ink):return ink!=null):
		for uniform in mat.shader.get_shader_uniform_list():
			if uniform.name=="actor_base":clearances.append(mat)

# One map of valley floors for every material that fades with distance. Streamed
# tiles reuse these same resources, so later tiles need no second pass.
func settle_mist():
	vale=Vale.build(ground,RECT,0.)
	for mat in [shader_land,shader_rock,backdrop]+local_mats:Vale.dress(mat,vale)
	Vale.dress_tree(scenery,vale)

func _process(delta):
	if not player:return
	# 서 있는 동안 같은 자리를 다시 적지 않는다. clearances는 outline()이 뒤늦게 채우므로 수도 함께 본다.
	if player.global_position!=told or clearances.size()!=told_count:
		told=player.global_position
		told_count=clearances.size()
		for mat in clearances:mat.set_shader_parameter("actor_base",told)
	highland.visible=player.global_position.distance_to(Vector3(4,122,-150))<86.
	if cliff_meadow:cliff_meadow.visible=player.global_position.distance_to(Vector3(2,49,-124))<104.
	var point:=Vector2(player.global_position.x,player.global_position.z)
	var center=StreamGrid.center(point,last)
	if not valley.is_inside_tree():
		scenery.add_child(valley)
		var regions:={}
		for key:String in ledger:
			var id:=Vector2i(int(key.get_slice(",",0)),int(key.get_slice(",",1)))
			var region:=StreamGrid.tree_block(id)
			if not regions.has(region):regions[region]={}
			var trees:={}
			plant_rows(trees,id,2,true)
			if not trees.is_empty():
				tree_rows[id]=trees
				for model in trees:
					if not regions[region].has(model):regions[region][model]=[]
					regions[region][model].append_array(trees[model])
		for region in regions:
			if regions[region].is_empty():continue
			var block=Node3D.new()
			distant[region]=block
			valley.add_child(block)
			commit(block,regions[region])
	forest.stream_trees(point,center,tree_rows,scenery,commit)
	if center==last:
		ahead.walk(point,delta)
		return
	var due:=ahead.cross(point,center,delta)
	for region in distant:
		distant[region].visible=StreamGrid.show_block(region,center)
	last=center
	for id in cells.keys():
		var lod:int=cells[id].get_meta("lod")
		if tier(id,center)==lod:continue
		ahead.leave(Vector3i(id.x,id.y,lod),cells[id])
		cells.erase(id)
	for key in due:cells[Vector2i(key.x,key.y)]=ahead.take(key)

func tier(id:Vector2i,center:Vector2i)->int:
	if not RECT.intersects(Rect2(id*TILE,Vector2.ONE*TILE)):return -1
	# Near and far tile ownership use the same parent block, so no
	# uncovered belt of missing trees can form between the two.
	return StreamGrid.surface_lod(id,center) if StreamGrid.stream_cell(id,center) else -1

func fresh(center:Vector2i)->Array[Vector3i]:
	var out:Array[Vector3i]=[]
	for iz in range(-StreamGrid.TREE_WINDOW,StreamGrid.TREE_WINDOW+1):
		for ix in range(-StreamGrid.TREE_WINDOW,StreamGrid.TREE_WINDOW+1):
			var id:=center+Vector2i(ix,iz)
			var lod:=tier(id,center)
			if lod<0 or cells.has(id) and cells[id].get_meta("lod")==lod:continue
			out.append(Vector3i(id.x,id.y,lod))
	return out

func at(map:Image,p:Vector2):
	return map.get_pixelv(Vector2i((p-RECT.position)*PX))

func path_dist(p:Vector2)->float:
	return (1.-at(mask,p).r)*4.5

func put(table:Dictionary,kind:String,lod:int,variant:int,p:Vector2,y:float,s:float,angle:float):
	var key="%s_%d_%d"%[kind,lod,variant]
	if not table.has(key):table[key]=[]
	var rot=Basis(Vector3.UP,angle).scaled(Vector3.ONE*s)
	table[key].append(Transform3D(rot,Vector3(p.x,y,p.y)))

# The ledger only says broadleaf or oak. In spring the broadleaf trees bloom, and so do whole groups of the oaks.
func stand(row:Array)->String:
	var k:String=row[0]
	var patchiness=sin(.127*row[1]+.067*row[2])+cos(.083*row[2]-.038*row[1])
	return "cherry" if k=="deciduous" or k=="oak" and patchiness>.78 else k

func plant_rows(tables,id,lod,far=false,surface_only=false):
	for row in ledger.get("%d,%d"%[id.x,id.y],[]):
		var k:String=row[0]
		if surface_only and k not in STONES:continue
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
			if footprint.takes(Vector3(x,h,z)):continue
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
		var model:="%s_%d_%d"%[k,lod,variant]
		var basis:=Basis(Vector3.UP,angle).scaled(Vector3.ONE*width)
		var raw:=Transform3D(basis,Vector3(x,h-.078-minf(.55,dy*.54),z))
		var tree:Transform3D=layout.pose(raw)
		if footprint.takes(tree.origin):continue
		if not tables.has(model):tables[model]=[]
		tables[model].append(tree)

# 짓는 중인 칸. 나눠 지어도 난수와 차례가 이어지므로 한 번에 지은 칸과 같다.
class Plot:
	var id:Vector2i
	var origin:Vector2
	var lod:int
	var batch:=Node3D.new()
	var ready:=false
	var tables:={}
	var detail_starts:={}
	var rng:=RandomNumberGenerator.new()
	var petals:SurfaceTool # 뿌리는 중인 꽃잎
	var fallen:=0 # 바닥에 그린 꽃잎
	var strewn:=0 # 지금까지 뿌려 본 꽃잎
	var drawn:=0 # 지금까지 고른 포기 후보
	var rows # 다 고른 뒤 아직 세우지 않은 그물

func plot(key:Vector3i)->Plot:
	var id:=Vector2i(key.x,key.y)
	return open(id,Vector2(id*TILE),key.z,true)

# 칸은 다 고르기 전부터 트리에 감춰 둔다. 도중에 맵을 떠나도 맵과 함께 풀린다.
func open(id:Vector2i,origin:Vector2,lod:int,surface_only:bool)->Plot:
	var bed:=Plot.new()
	bed.id=id
	bed.origin=origin
	bed.lod=lod
	bed.batch.set_meta("lod",lod)
	bed.batch.hide()
	scenery.add_child(bed.batch)
	plant_rows(bed.tables,id,lod,false,surface_only)
	if lod<2:
		companions.plant(id,bed.tables)
		if lod==0 and not surveying():
			bed.petals=SurfaceTool.new()
			bed.petals.begin(Mesh.PRIMITIVE_TRIANGLES)
			bed.rng.seed=hash(Vector3i(id.x,id.y,1984))
	return bed

func surveying()->bool:
	return is_inside_tree() and get_tree().has_method(&"survey_meadow")

# 한 칸을 한 번에 짓는다. 배치 도구와 검사가 부른다.
func tile(id:Vector2i,origin:Vector2,lod:int,surface_only:=false):
	var bed:=open(id,origin,lod,surface_only)
	while not bed.ready:till(bed,StreamAhead.ALL)
	bed.batch.show()
	return bed.batch

func till(bed:Plot,quota:int)->int:
	var used:=0
	if bed.petals:
		used=scatter(bed,quota)
		if bed.petals:return used
	var origin:=bed.origin
	var lod:=bed.lod
	var tables:=bed.tables
	var detail_starts:=bed.detail_starts
	var rng:=bed.rng
	var total:int=[NEAR_SAMPLES,MID_SAMPLES,0][lod]
	if bed.drawn<total:
		if not bed.drawn:rng.seed=hash(Vector3i(bed.id.x,bed.id.y,702))
		var until:=clampi(bed.drawn+quota-used,bed.drawn,total)
		used+=until-bed.drawn
		# Prefix sampling. Lower LOD keeps a subset of the very same roots.
		for i in range(bed.drawn,until):
			var p=origin+Vector2(rng.randf(),rng.randf())*TILE
			var f=rng.randf()
			var r=rng.randf()
			var d=rng.randf()
			var rot=rng.randf()*TAU
			if not RECT.has_point(p):continue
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
			if path>1.17 and patch>-.31 and outcrop>.36 and outcrop<1.12 and water>.47 and f<.57:
				k="clubmat" if light<.37 or water<2.1 else "rockfern"
				s=.88+.48*r
			elif water<1.6 and d<.35 and band>-.45:
				k="reed"
				s*=.74+.39*r
				rot=land.a*TAU+r*1.7
			elif water<.46 or r>.39+.65*cluster:continue
			elif f<.198 and (water<4.2 or light<.35) and cluster>.36:
				k="fern"
			elif path>1.94 and f<.119 and band>.51 and water>1.36 and eco.b>.35:
				k="azalea"
				s*=.76+.18*band
			elif f>.83 and band>.69 and light>.34 and cluster>.45:
				k="yellow" if eco.b>.642 else "flower"
				s*=.94
			elif cluster<.29 and f>.40:continue
			else:
				s*=.96-.19*shade+.09*band
				rot=1.6+.43*band+.55*f
			if s<.31:continue
			var detail=1 if lod==0 else 2
			if lod==0 and (i%7==0 or k in ["flower","yellow"]):detail=0
			# Retain the same blade fan as well as the root across the seam.
			# Extra close-up clumps still get the full-detail accents.
			if k=="grass" and i<MID_SAMPLES:detail=1
			if k=="reed" or k in CREEPERS:detail=lod
			var var_id=i%3
			# Pink stands dominate. Gold is restricted to occasional patches.
			if k=="azalea" and var_id==1 and eco.b<.69:var_id=0 if i%2 else 2
			if k in CREEPERS and m>.241:continue
			# Per mesh, the extra meadow instances always follow the common
			# prefix. Reeds also use this range. Hand-placed batches never
			# supply a boundary and retain their original height at all ranges.
			if i>=MID_SAMPLES:
				var group_key:="%s_%d_%d"%[k,detail,var_id]
				if not detail_starts.has(group_key):
					detail_starts[group_key]=tables[group_key].size() if tables.has(group_key) else 0
			if k in CREEPERS:
				# Short creeping stems follow the slope at the same point as the root.
				var normal=Vector3(ground.height(p.x-.15,p.y)-ground.height(p.x+.15,p.y),.3,ground.height(p.x,p.y-.15)-ground.height(p.x,p.y+.15)).normalized()
				var tilt=Basis(Quaternion(Vector3.UP,normal))*Basis(Vector3.UP,rot)
				var key="%s_%d_%d"%[k,detail,var_id]
				if not tables.has(key):tables[key]=[]
				tables[key].append(Transform3D(tilt.scaled(Vector3.ONE*s),Vector3(p.x,h-(.005 if k=="clubmat" else .01),p.y)))
			else:
				put(tables,k,detail,var_id,p,h-(.028+m*.19),s,rot)
		bed.drawn=until
		if until<total:return used
	if bed.rows==null:
		clearance.meadow(tables,detail_starts)
		footprint.clear(tables,detail_starts,{},Rect2(origin,Vector2.ONE*TILE))
		if surveying():
			get_tree().survey_meadow(tables)
			bed.rows=[]
		else:
			bed.rows=tables.keys()
	while not bed.rows.is_empty() and used<quota:
		var key:String=bed.rows.pop_front()
		used+=tables[key].size()
		commit(bed.batch,{key:tables[key]},detail_starts)
	bed.ready=bed.rows.is_empty()
	return used

func resource(key:String):
	if plants.has(key):return plants[key]
	var k=key.get_slice("_",0)
	var base="res://art/shared/plants/"
	if k in ["reed","birch"]:base="res://art/d/"+k+"/"
	if k in STONES:base="res://art/d/stone/"
	return dressed(load(base+key+".res"))

# A three-cell circle first loses its shared roots at offset (3,1).
# It always covers the central five-cell square, hence the radius of two.
func meadow_range(foot:Vector2,shared:=false)->Color:
	return StreamGrid.meadow_range(foot,2 if shared else 1)

func commit(batch,tables,detail_starts:Dictionary={}):
	# The waterfall bank shares the crest batch.
	if batch==highland:
		clearance.meadow(tables,{},batch.transform)
		if is_inside_tree() and get_tree().has_method(&"survey_meadow"):
			get_tree().survey_meadow(tables,batch.transform,true)
	for key:String in tables:
		if not plants.has(key):
			plants[key]=resource(key)
			line.stand(plants[key])
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=plants[key]
		var is_tree:=key.get_slice("_",0) in ["oak","pine","maple","gold","cherry","birch","willow","hornbeam","zelkova"]
		var stone:=key.get_slice("_",0) in STONES
		var audit:bool=(is_tree or stone) and (batch==highland or batch.has_meta(&"survey")) and is_inside_tree() and get_tree().has_method(&"survey_instance")
		var detail_start:int=detail_starts.get(key,-1)
		var streamed_herb:bool=not is_tree and not stone and (batch.has_meta(&"lod") or detail_start>=0)
		var has_params:=is_tree or streamed_herb
		var bent:=false
		mm.use_custom_data=has_params
		# Explicit white instance tint keeps the custom data out of the
		# leaf color channels on GL Compatibility.
		mm.use_colors=has_params
		mm.instance_count=tables[key].size()
		for i in mm.instance_count:
			var pose:Transform3D=tables[key][i]
			# Ledger trees were fitted before streaming. Keep static local props
			# in their authored frame, outside the terrain relocation table.
			var ledger_tree:bool=is_tree and batch!=highland
			if stone or (is_tree and not ledger_tree):pose=clearance.fit(pose,stone)
			if is_tree and not ledger_tree:rooting.stand(pose.origin,level.get_world_3d().direct_space_state)
			mm.set_instance_transform(i,pose)
			var data=Color(0.,0.,0.,1.)
			if has_params:
				var anchor:Vector3=layout.source(pose.origin) if ledger_tree else pose.origin
				var foot:=Vector2(anchor.x,anchor.z)
				if streamed_herb:
					data=meadow_range(foot,detail_start<0 or i<detail_start)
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
		if not is_tree or "_0_" not in key:
			draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.add_child(draw)

# Fallen petals along the path. Blossom in the air belongs to one system for D, E and F (firstlight/blossom.gd).
func scatter(bed:Plot,quota:int)->int:
	var origin:=bed.origin
	var rng:=bed.rng
	var st:=bed.petals
	var palette=["ffc0c9","ffe3dd","ffa9c6","ffeaef","f9c4e0"]
	var effort:=0 # 4가 포기 후보 하나의 몫이다
	for i in range(bed.strewn,PETALS):
		if effort>=4*quota:
			bed.strewn=i
			return effort/4
		effort+=1
		var x=origin.x+rng.randf()*TILE
		var z=origin.y+rng.randf()*TILE
		var spot=Vector2(x,z)
		if not RECT.has_point(spot):continue
		if at(mask,spot).g>.46 or at(habitat,spot).g<.5:continue
		if i<18:
			# These once hung in the air. Spend their draws, or every petal below moves.
			for n in 5:rng.randf()
			rng.randi_range(0,palette.size()-1)
			for n in 3:rng.randf()
			continue
		var d=path_dist(spot)
		if d>2.65:continue
		if d<.78 and rng.randf()<.62+.31*sin(.85*z-.46*x): continue
		var radius=rng.randf_range(.021,.052)
		var pos=Vector3(x,ground.height(x,z)+.018,z)
		var angle=rng.randf_range(0,TAU)
		var u=Vector3(cos(angle),0,sin(angle))
		var v=Vector3(-sin(angle),0,cos(angle))
		u.y=(ground.height(x+.07*u.x,z+.07*u.z)-ground.height(x-.07*u.x,z-.07*u.z))/.14
		v.y=(ground.height(x+.07*v.x,z+.07*v.z)-ground.height(x-.07*v.x,z-.07*v.z))/.14
		var col=Color(palette[rng.randi_range(0,palette.size()-1)])
		var twist=rng.randf_range(.02,.23)
		st.set_uv(Vector2(rng.randf_range(0.,TAU),0.))
		st.set_uv2(Vector2(.018,0.))
		st.set_normal((Vector3.UP+.28*u).normalized())
		bed.fallen+=1
		effort+=16
		var prev=pos
		for j in 10:
			var t=TAU*float(j)/9
			var lateral=sin(t)*.56
			var p=pos+radius*(u*cos(t)+v*lateral+Vector3.UP*twist*absf(lateral))
			if j:
				st.set_color(col.darkened(.21))
				st.add_vertex(pos)
				st.set_color(col)
				st.add_vertex(prev)
				st.set_color(col.lightened(.11))
				st.add_vertex(p)
			prev=p
	bed.petals=null
	if not bed.fallen:return effort/4
	var petals=MeshInstance3D.new()
	petals.mesh=st.commit()
	petals.material_override=drift
	petals.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	petals.extra_cull_margin=6.2
	bed.batch.add_child(petals)
	return effort/4

# Only the D wall crest needs a second surface lookup. The top spans
# far above Ground.height(). Sample its walkable collider once, never add one.
func plant_ledge():
	var state=level.get_world_3d().direct_space_state
	var alt=level.anchor("d_w1").y
	var tables:={}
	# Measure the walkable top, not the valley floor. Leave the central view open.
	for item in [[8.67,-151.82,"cherry",.84,1.4,1],[-2.82,-149.9,"pine",.71,1.78,1],[-7.76,-151.82,"cherry",.84,.85,0]]:
		var root_pos=Vector2(item[0],item[1])
		var spot=state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(root_pos.x,alt+2.,root_pos.y),Vector3(root_pos.x,alt-4.,root_pos.y),1))
		if not spot.is_empty() and spot.normal.y>.76:
			put(tables,item[2],0,item[5],root_pos,spot.position.y-.09,item[3],item[4])
			print("LEDGE ",item[2]," ",spot.position)
	var rng=RandomNumberGenerator.new()
	rng.state=3196772659310933255 # 벼랑 위의 풀을 심을 때 쓴 난수의 자리. 바꾸면 모두 옮겨 선다
	var n=0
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
		if i%11==0 and band>.02 and edge>1.8:
			k="azalea"
			size*=.76
		elif i%17==0:k="fern"
		elif i%10==0:k="flower"
		var orient=rng.randf()*TAU
		if k=="grass":orient=1.6+.43*band+.23*orient
		put(tables,k,0 if i%4==0 else 1,i%3,p,h-.028,size,orient)
		n+=1
	print("WALL TOP ",n)
	var bank:={}
	preload("res://art/d/fall/bank.gd").fill(self,bank,state)
	dry_bank(bank,water_fx.get_node("Yeoul").mesh)
	for key:String in bank:
		if not tables.has(key):tables[key]=[]
		tables[key].append_array(bank[key])
	commit(highland,tables)

# The upper ledge and lower pool share XZ coordinates. Test the actual rendered
# triangles at the bank's support elevation before surveying rock clearance.
# Riparian reeds and stream stones can sit in shallow water.
func dry_bank(bank:Dictionary,water:Mesh):
	var bins:={}
	for layer in water.get_surface_count():
		if water.surface_get_name(layer) not in ["channel","fall"]:continue
		var arrays:=water.surface_get_arrays(layer)
		var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		for i in range(0,indices.size(),3):
			var a:=points[indices[i]]
			if a.y<119.:continue
			var b:=points[indices[i+1]]
			var c:=points[indices[i+2]]
			var lo:=a.min(b).min(c).floor()
			var hi:=a.max(b).max(c).floor()
			for x in range(int(lo.x),int(hi.x)+1):
				for z in range(int(lo.z),int(hi.z)+1):
					var cell:=Vector2i(x,z)
					if not bins.has(cell):bins[cell]=[]
					bins[cell].append([a,b,c])
	var removed:=0
	for key:String in bank.keys():
		var kind:=key.get_slice("_",0)
		if kind=="reed" or kind in STONES:continue
		var group:Array=bank[key]
		for i in range(group.size()-1,-1,-1):
			# bank.gd seats the pivots 39 mm into the measured shelf.
			var root:Vector3=group[i].origin+Vector3.UP*.039
			for tri in bins.get(Vector2i(floori(root.x),floori(root.z)),[]):
				if Geometry3D.segment_intersects_triangle(root+Vector3.UP,root,tri[0],tri[1],tri[2])!=null:
					group.remove_at(i)
					removed+=1
					break
		if group.is_empty():bank.erase(key)
	print("D HEADWATERS excluded wet land plants=",removed)
