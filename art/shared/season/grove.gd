extends Node3D
## Terrain and foliage shared by A–C and E–O. D has its own field and waterfall.
const PAPER = preload("res://art/shared/hanji.png")
const HILLS = preload("res://art/shared/season/hills.gdshader")
# 남은 눈의 몫. 0이면 눈이 없는 철이고 .55를 넘으면 한겨울의 붓을 쓴다. 가을(J–L)도 0이라 AUTUMN으로 가른다.
const PHASE = {"a": .64, "b": .46, "c": .29, "e": 0., "f": 0., "g": 0., "h": 0., "i": 0.,
	"j": 0., "k": 0., "l": 0., "m": .80, "n": .84, "o": .88}
const StreamGrid = preload("res://art/shared/stream_grid.gd")
const StreamAhead = preload("res://art/shared/stream_ahead.gd")
const Vale = preload("res://art/shared/season/vale.gd")
const Wind = preload("res://art/shared/season/wind.gd")
const Air = preload("res://art/shared/season/air.gd")
# 큰 형태를 두르는 먹선
var ink = preload("res://art/shared/season/ink.gd").new()
# How much of the valley is still snow. Turns sky and mist from paper to grey ink.
const FROST = {"a": 1., "b": .85, "c": .22, "e": 0., "f": 0., "g": 0., "h": 0., "i": 0.,
	"j": 0., "k": 0., "l": 0., "m": 2., "n": 2., "o": 2.} # 1을 넘는 몫은 한겨울의 청회색 공기다(sansu.gdshaderinc)
const AUTUMN = ["j","k","l"]
const WINTER = ["m","n","o"] # 눈이 녹는 A–C와 달리 한겨울에 머무는 맵
# 물은 계절과 따로 가른다. 물이 흐르는 맵, 그중 풀과 젖은 흙이 실제 물가를 따르는 맵.
const RIVERS = ["a","f","g","h","i","j"]
const BANKS = ["g","h","i","j"]
const SummerFloor = preload("res://art/shared/season/summer_floor.gd")
const Footing = preload("res://art/shared/season/footing.gd")
const Footprint = preload("res://art/shared/footprint.gd")
var summer: SummerFloor
var footing: Footing
var footprint: Footprint # 관문과 기도굴처럼 지은 것이 스스로 지키는 자리
var dusk # 4스테이지의 해질녘. 다른 철에는 비어 있다
var frost # 5스테이지의 한겨울. 다른 철에는 비어 있다
const TILE = StreamGrid.SIZE
const STONE = ["gravel","shard","slab","talus","bedrock"]
var stage
var ground
var bounds:Rect2
var mask:Image
var site_wash:ImageTexture
var climate:float
var index:String
var built := false
var clearance
var rooting # 줄기의 물감마다 거는 땅. 밑동이 이것을 따라 앉는다(art/shared/rooting.gd)
var counts := {}
var meshes := {}
var paints := {}
var told := Vector3.INF # 물감에 마지막으로 적은 걷는 이의 자리(actor_base)
var told_count := 0 # 그 자리를 받은 물감의 수. paints는 늘기만 하므로 수가 같으면 새 물감이 없다
var tiles := {}
var mid_tiles := {}
var tree_rows := {}
var given:Array[Vector2]=[] # 바꿔 넣은 소나무(art/<맵>/<id>.tscn)가 선 자리. 숲은 여기를 비운다
var companions
var layout
var tree_blocks := {}
var forest := StreamGrid.new()
var ahead := StreamAhead.new(self)
var last := Vector2i(99999,99999)
var stem_seed := 0
var lower_counts := {}
var vale := {}
var land:ShaderMaterial
var cliff:ShaderMaterial
var backdrop:ShaderMaterial # 맵 밖의 산(Sky/Distance). 벼랑과 같은 물감이되 선 없이 색과 바림만 남긴다
var faces:Array[ShaderMaterial]=[] # 벽에서 따로 칠하는 면

func _ready():
	stage=get_parent()
	while stage and not stage.is_in_group(&"map"):
		stage=stage.get_parent()
	if not stage or not stage.data.map in PHASE:
		push_error("Unsupported study host")
		return
	if not stage.is_playable():await stage.playable
	if not is_inside_tree():return # 같은 신호를 먼저 받은 쪽이 맵을 떠났다. 해제는 프레임 끝이라 여기까지 깨어난다
	index=stage.data.map
	climate=PHASE[index]
	if index in SummerFloor.GRASS:summer=SummerFloor.new()
	if index in AUTUMN:dusk=load("res://art/shared/season/dusk/dusk.gd").new(index)
	if index in WINTER:frost=load("res://art/shared/season/frost/frost.gd").new()
	# A–F의 풀은 clearance.json이 자리마다 이미 비켜 두었다. 그 뒤의 맵은 돌을 세울 때 함께 비킨다.
	if index>="g":footing=Footing.new()
	clearance=preload("res://art/shared/clearance.gd").new(index)
	ground=stage.ground
	rooting=preload("res://art/shared/rooting.gd").new(ground)
	bounds=stage.data.bounds
	global_transform=Transform3D.IDENTITY
	stem_seed=hash("saejae-slope:"+index)
	footprint=Footprint.new(stage)
	_reserve()
	if get_tree().has_method(&"plan_sites"):
		get_tree().plan_sites(self)
		return
	var plan = JSON.parse_string(FileAccess.get_file_as_string("res://art/%s/siting.json" % index))
	if not plan is Dictionary or plan.get("version")!=2 or plan.get("map")!=index:
		stage.stop("나무와 돌의 배치표가 없거나 이 맵의 것이 아니다: art/%s/siting.json" % index)
		return
	companions=preload("res://art/shared/edge/stand.gd").new(index)
	layout=preload("res://art/shared/grove_layout.gd").new(index,clearance)
	var water
	if index in RIVERS:water=preload("res://src/geo/water.gd").of(stage)
	if footing:
		footing.solids(stage.data.solids)
		if index in BANKS:footing.banks(self,water)
	elif water:
		footing=Footing.new()
		footing.drown(water)
	_surfaces()
	var planted:=_woodland(plan.trees)
	_outcrops(plan.stones)
	preload("res://art/shared/season/landscape.gd").install(self, stage, planted, climate)
	if water:preload("res://art/shared/hydro/summer.gd").new().build(stage,self,water)
	if dusk:
		dusk.ranges(self)
		dusk.steep(self)
		var litter=dusk.litter(tree_rows,bounds)
		for skin in [land,cliff,backdrop]+faces:skin.set_shader_parameter("litter",litter)
	if frost:frost.ranges(self)
	companions.shrubs(self,self,ground)
	if dusk:dusk.stir(self)
	Vale.dress_tree(self,vale)
	built=true
	_process(0.)
	print("GROVE ", index, " ", JSON.stringify(counts))

# Red is only the painted trail centre. Green protects high silhouettes,
# Blue excludes herbs in clearings. Alpha keeps the axis of a dry gully low
# without turning it into an ochre trail or changing its snow cover.
func _stamp(a:Vector2,b:Vector2,radius:float,trail:bool,low:bool,walkable_gully:=false,passage:=Vector3.ZERO):
	var start=Vector2i((a.min(b)-bounds.position-Vector2.ONE*radius).floor()).max(Vector2i.ZERO)
	var end=Vector2i((a.max(b)-bounds.position+Vector2.ONE*radius).ceil()).min(mask.get_size())
	var ab=b-a
	var u=ab/maxf(.001,ab.length_squared())
	for z in range(start.y,end.y):
		for x in range(start.x,end.x):
			var q=bounds.position+Vector2(x+.5,z+.5)-a
			var d=(q-ab*clampf(q.dot(u),0.,1.)).length()
			if d>radius:continue
			var c=mask.get_pixel(x,z)
			if trail:c.r=maxf(c.r,1.-d/3.05)
			if passage.z>0.:
				# 문 아래서만 흙빛을 넓힌다. 굽은 길의 중심은 원래 바닥 점들을 따른다.
				var along=(a+ab*clampf(q.dot(u),0.,1.)).distance_to(Vector2(passage.x,passage.y))
				var weight=1.-smoothstep(passage.z*.8,passage.z*2.35,along)
				c.r=maxf(c.r,weight*(1.-d/(passage.z*.94)))
			if walkable_gully:c.a=maxf(c.a,1.-d/4.5)
			c.g=1.
			if low:c.b=1.
			mask.set_pixel(x,z,c)

func _circle(at:Vector3,r:float,low:bool):
	var p=Vector2(at.x,at.z)
	_stamp(p,p,r,false,low)

func _reserve():
	mask=Image.create(int(bounds.size.x),int(bounds.size.y),false,Image.FORMAT_RGBA8)
	mask.fill(Color(0,0,0,0))
	# 실제 문의 유효 폭을 마지막 주동선 한 줄에만 전달한다. 옆 샛길과 다른 맵은 그대로 둔다.
	var approaches: Dictionary = {}
	for gate in stage.props_of("gate"):
		var skin=gate.get_node_or_null("Skin")
		if not skin or not skin.has_method(&"passage_width"):continue
		if "tracks" in skin:
			var track:PackedVector2Array=skin.tracks
			for i in range(1,track.size()):
				_stamp(track[i-1],track[i],3.05,true,true)
		for route in stage.data.routes:
			if route.kind=="main" and route.via.size()>=2 and route.via[-1]==gate.row.id:
				var at:Vector3=gate.global_position
				approaches[route.via[-2]]=Vector3(at.x,at.z,skin.passage_width())
	var walking_axes={}
	if index=="c":
		for route in stage.data.routes:
			if route.kind in ["main","return"]:
				for key in route.via:walking_axes[key]=true
	for row in stage.data.floors:
		if row.has("pts"):
			for i in range(1,row.pts.size()):
				var a=row.pts[i-1]
				var b=row.pts[i]
				var width=maxf(maxf(a[3],a[4]),maxf(b[3],b[4]))
				_stamp(Vector2(a[0],a[2]),Vector2(b[0],b[2]),maxf(7.7,width+3.),row.kind=="trail",false,
					row.kind=="gully" and walking_axes.has(row.id),approaches.get(row.id,Vector3.ZERO))
		elif row.has("poly"):
			var rect=Rect2(Vector2(row.poly[0][0],row.poly[0][1]),Vector2.ZERO)
			for p in row.poly:rect=rect.expand(Vector2(p[0],p[1]))
			_stamp(rect.get_center(),rect.get_center(),.5*rect.size.length()+2.,false,false)
		# Follow the same curved stream corridor as Land, including bends
		# between the authored samples. Keep low cover out of the bed.
		# The planner reserves the broad channel for trees, rocks and shrubs.
		# Low grass in the running game follows the actual water cuts there.
		# M은 물이 아니라 걷는 언 개울이므로 넓은 바닥을 그대로 비운다.
		if row.kind=="stream" and (not index in BANKS or get_tree().has_method(&"plan_sites")):
			var trace = preload("res://src/geo/ground.gd").trace(row.pts,2.)
			for j in range(1,trace.size()):
				var a=trace[j-1]
				var b=trace[j]
				var radius=maxf(maxf(a[4],a[5]),maxf(b[4],b[5]))+1.15
				_stamp(Vector2(a[0],a[2]),Vector2(b[0],b[2]),radius,false,true)
	for link in stage.data.links:
		_stamp(Vector2(link.from.x,link.from.z),Vector2(link.to.x,link.to.z),link.w*.5+1.,false,true)
	for row in stage.data.walls:
		for i in range(1,row.line.size()):
			var a=row.line[i-1]
			var b=row.line[i]
			_stamp(Vector2(a[0],a[1]),Vector2(b[0],b[1]),8.,false,true)
	for row in stage.data.props:
		_circle(stage.where(row),5.8 if row.kind=="portal" else 3.8,true)
		_circle(stage.where(row),8.,false)
	for row in stage.data.beats:_circle(row.pos,7.,false)
	for row in stage.data.arenas:_circle(row.center,row.clear+2.,true)
	for row in stage.data.solids:
		for at in row.at:
			_circle(Vector3(at[0],at[1],at[2]),maxf(row.size.x,row.size.z)*.65+1.,false)

func _surfaces():
	vale=Vale.build(ground,bounds,FROST[index])
	land=ShaderMaterial.new()
	land.shader=HILLS
	if dusk:
		vale=Vale.lee(vale,ground,dusk.SUN)
		dusk.lay(self)
	land.set_shader_parameter("paper",PAPER)
	land.set_shader_parameter("paths",ImageTexture.create_from_image(mask))
	land.set_shader_parameter("bounds",Vector4(bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y))
	land.set_shader_parameter("thaw",climate)
	land.set_shader_parameter("summer_banks",index in BANKS)
	land.set_shader_parameter("aspect",-1. if index in ["e","g","h"] else (1. if index=="f" else 0.))
	var roots_image: Image = load("res://art/%s/contact.res" % index)
	land.set_shader_parameter("root_mask", ImageTexture.create_from_image(roots_image))
	var wash_image: Image = load("res://art/%s/wash.res" % index)
	site_wash=ImageTexture.create_from_image(wash_image)
	land.set_shader_parameter("wash_field",site_wash)
	Vale.dress(land,vale)
	preload("res://art/shared/season/fall_wash.gd").apply_to(land,stage)
	if frost:frost.lay(land,mask,stage)
	preload("res://art/shared/season/ground_wear.gd").bind(land,stage)
	cliff=land.duplicate() as ShaderMaterial
	cliff.set_shader_parameter("wall",true)
	backdrop=cliff.duplicate() as ShaderMaterial
	backdrop.set_shader_parameter("backdrop",true)
	for part in stage.get_node("Pieces").get_children():
		var kind=part.get_meta("kind","")
		var skin=part.get_node_or_null("Skin")
		if not skin or kind not in ["ground","wall","boulder","cave","pine"]:continue
		if kind=="pine":
			# Keep the original contact and use the exact solid positions below.
			# 감추는 것은 회색 대역뿐이다. 바꿔 넣은 그림이면 그 그림이 제자리의 나무다.
			if skin.scene_file_path.is_empty():skin.visible=false
			else:_give(part.get_meta("id"),skin)
			continue
		# 기도굴은 제 채색과 먹선을 쓰고 산으로 잇는 암반만 벼랑의 붓을 받는다.
		if skin.has_method(&"dress_bank"):
			skin.dress_bank(cliff)
			continue
		var slick=_slick(part,skin)
		# 땅의 그림에 딸린 성황당 같은 것에는 땅 물감을 덮지 않는다.
		var shell=skin.get_node("Surface") if kind=="ground" else skin
		for surface in shell.find_children("*","MeshInstance3D",true,false):
			if surface in slick:continue
			surface.material_override=land if kind=="ground" else cliff
			ink.trace(surface,kind,true)
	for link in stage.data.links:
		_stone_link(link)
	var air:=Air.new(stage)
	for ridge in air.hills:ridge.material_override=backdrop # 배경이라 먹선을 두르지 않는다
	air.open(.0022,44.,minf(FROST[index],1.))
	if dusk:dusk.air(air)
	if frost:frost.air(air)

# 바꿔 넣은 소나무. 그 자리에 숲의 나무를 겹쳐 세우지 않고, 숲과 나눠 쓰는 물감만 이 맵의 사본으로 잇는다.
# 장면이 따로 입힌 재질과 제 그물은 그대로 둔다. D의 paint()도 같은 약속을 지킨다.
func _give(id:String,skin:Node):
	for row in stage.data.solids:
		if row.id==id:
			for at in row.at:given.append(Vector2(at[0],at[2]))
	for tree in [skin]+skin.find_children("*","MeshInstance3D",true,false):
		if not tree is MeshInstance3D:continue
		for i in tree.get_surface_override_material_count():
			var paint:Material=tree.mesh.surface_get_material(i)
			if tree.get_surface_override_material(i)==null and paint is ShaderMaterial and paint.resource_path.begins_with("res://art/shared/plants/"):
				tree.set_surface_override_material(i,_paint(paint))

# 붙을 수 없는 면. 그물은 본뜬 충돌 물체의 이름을 메타 body에 갖고 있다(surface.gd의 shell).
# K의 마른폭포와 겨울 맵의 빙벽만 가려 칠하고, 칠한 그물을 돌려준다. 다른 벽은 전과 같이 한 붓이다.
func _slick(part:Node,skin:Node)->Array:
	var id:String=part.get_meta("id","")
	if part.get_meta("kind","")!="wall" or not (frost or (dusk and id==dusk.DRY_FALL)):return []
	if part.find_child("slick",true,false)==null:return []
	var shells=skin.find_children("*","MeshInstance3D",true,false)
	var on=shells.filter(func(s):return s.get_meta(&"body",&"")==&"slick")
	if on.is_empty():
		# 어느 그물이 붙을 수 없는 면인지 모른다. 잡히는 벼랑처럼 칠하지 않고 벽을 통째로 비워 둔다.
		push_error("Slick wall %s has no mesh with body = slick"%id)
		return shells
	for shell in on:
		if frost:
			faces.append_array(frost.freeze(shell,stage.data.walls.filter(func(row):return row.id==id)[0],cliff))
			continue
		shell.material_override=cliff.duplicate()
		shell.material_override.set_shader_parameter("dry_fall",true)
		faces.append(shell.material_override)
	return on

# Dress the plain slab under its existing Skin,
# but leave a bespoke art/<map>/<id>.tscn in the artist's hands.
func _stone_link(link: Dictionary) -> void:
	var skin: Node = stage.piece(link.id).get_node_or_null("Skin")
	if not skin or not skin.scene_file_path.is_empty():return
	var stone := ShaderMaterial.new()
	stone.shader=preload("res://art/shared/season/stone_link.gdshader")
	if dusk or frost:stone.shader=(dusk if dusk else frost).relight(stone.shader)
	stone.set_shader_parameter("paper",PAPER)
	stone.set_shader_parameter("span",Vector4(link.from.x,link.from.z,link.to.x,link.to.z))
	stone.set_shader_parameter("width",link.w)
	Vale.dress(stone,vale)
	for surface in skin.find_children("*","MeshInstance3D",true,false):
		surface.material_override=stone
		ink.trace(surface,"link")

# Copy materials per scene. Crossing into D must never change the retained
# blade, branch or bud uniforms via the ResourceLoader cache.
func _paint(original:ShaderMaterial):
	if paints.has(original):return paints[original]
	var mat=original.duplicate()
	var name_only=original.shader.resource_path.get_file()
	# 눈 덮인 풀과 한겨울의 소나무만 눈의 붓으로 바꾼다. 재질에 적힌 값은 셰이더를 갈아도 남는다.
	var rime=climate>.35 and name_only=="herbs.gdshader"
	var dust=climate>.6 and original.resource_path.ends_with("/pine.tres")
	if rime or dust:mat.shader=load("res://art/d/snow/"+name_only)
	# Replace any exposure map retained by the shared material, even
	# when this build has no local survey texture.
	if name_only=="herbs.gdshader":
		mat.set_shader_parameter("site",site_wash)
		mat.set_shader_parameter("site_bounds",Vector4(bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y))
	# The green-season grass uses the same fern rib and tuft brush in summer.
	mat.set_shader_parameter("spring",climate==0. and not index in AUTUMN and (not summer or name_only=="herbs.gdshader"))
	if summer and name_only in ["leaves.gdshader","grove.gdshader"]:
		mat.set_shader_parameter("summer",true)
	mat.set_shader_parameter("winter",climate>0.)
	mat.set_shader_parameter("autumn",index in AUTUMN)
	if dusk:dusk.dye(mat,original)
	if frost:mat.shader=frost.relight(mat.shader)
	Vale.dress(mat,vale)
	Wind.dress(mat,index)
	rooting.dress(mat)
	paints[original]=mat
	mat.next_pass=null
	# A의 눈 소나무는 먹선 없이 그려 왔다. 한겨울 맵에서만 수관을 두른다.
	var line=ink.back(mat) if frost or not mat.shader.resource_path.ends_with("/snow/leaves.gdshader") else null
	if line:paints[line]=line
	return mat

func _mesh(key:String):
	if meshes.has(key):return meshes[key]
	var birch=key.begins_with("birch_")
	var base="res://art/d/birch/" if birch else "res://art/shared/plants/"
	if key=="berry":
		# 열매는 _paint()를 거치지 않는다. 골안개와 밤빛이 여러 맵이 함께 쓰는 원본에 남지 않게 재질까지 이 맵의 사본으로 세운다.
		var bush:ArrayMesh=preload("res://art/d/looks/berry.res").duplicate()
		for i in bush.get_surface_count():bush.surface_set_material(i,bush.surface_get_material(i).duplicate())
		meshes[key]=bush
		return bush
	if key.get_slice("_",0) in STONE:base="res://art/d/stone/"
	var source=load(base+key+".res")
	var mesh=source.duplicate()
	if birch and climate>0.:
		mesh=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,source.surface_get_arrays(0))
	var role:=key.get_slice("_",0)
	var sown=null
	if role=="grass":
		sown=_sward(source,int(key.get_slice("_",2)))
	elif role=="azalea":
		# A shrub grows out of the meadow, not out of a bare floor.
		sown=_sward(load(base+"grass_1_"+key.get_slice("_",2)+".res"),int(key.get_slice("_",2)),source)
	elif role=="silver":
		mesh=_feather(source)
	if sown!=null:mesh=sown
	elif role in ["grass","azalea"]:
		# _sward()가 까닭을 알렸다. 원본 그물을 대신 세우지 않고 이 포기를 비운다.
		meshes[key]=null
		return null
	for i in mesh.get_surface_count():
		var ink=_paint(source.surface_get_material(i))
		# Grass shares blade.tres with the flowers. Never tint their petals.
		var tinted:bool=role=="grass" and (index in ["e","f"] or summer!=null or dusk!=null)
		if tinted or sown!=null:
			ink=ink.duplicate()
			if sown!=null:ink.set_shader_parameter("sward",1.)
			if tinted:
				# E is the jade gorge, F the sunward meadow.
				var tint:=Color(.865,.99,1.065) if index=="e" else Color(1.06,1.01,.925)
				if summer:tint=SummerFloor.GRASS[index]
				if dusk:tint=dusk.TURF[index]
				ink.set_shader_parameter("tint",tint)
				ink.set_shader_parameter("tuft",0. if dusk else 1.)
			paints[key+str(i)]=ink
		mesh.surface_set_material(i,ink)
	self.ink.stand(mesh)
	if dusk and role in ["silver","azalea"]:
		if not paints.has("plume"):paints["plume"]=dusk.plume(_paint(source.surface_get_material(0)))
		if role=="silver":mesh.surface_set_material(0,paints["plume"])
		else:mesh=dusk.shrub(mesh,paints["plume"])
	meshes[key]=mesh
	return mesh

const GOLDEN := 2.39996323

# 원화 9의 풀은 발목과 무릎 사이, 원화 12의 억새는 허리께다. The meshes themselves are drawn
# lower. So the height holds under any shader and at every LOD, and no root, count or transform
# moves. A and B keep theirs, the snow shader already presses them down by 13 to 25 percent.
const TURF := .75
const PLUME := .80

# The strokes of one authored fan. Three points on the spine carry its whole arc.
func _blades(source:Mesh)->Array:
	var data:=source.surface_get_arrays(0)
	var at:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var face:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
	var uv:PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
	var hue:PackedColorArray=data[Mesh.ARRAY_COLOR]
	var rows:=[]
	var first:=0
	for i in at.size():
		if absf(uv[i].x-.5)>.1:continue
		# Two edges at every knot, then one free tip.
		var knots:int=(i-first)>>1
		if knots<2 or knots*2!=i-first:return []
		var k:int=first+2*(knots>>1)
		rows.append({
			"root":(at[first]+at[first+1])*.5,
			"belly":(at[k]+at[k+1])*.5,
			"tip":at[i],
			"when":(fposmod(uv[k].y,1.)-.065)/.87,
			"side":(at[first+1]-at[first]).normalized(),
			"turn":(at[k+1]-at[k]).normalized(),
			"face":(face[first]+face[first+1]).normalized(),
			"press":clampf(((hue[i].g-.14)/.72-.35)/.58,0.,1.),
		})
		first=i+1
	return rows if first==at.size() else []

# Pull one of those strokes again, with its own width and its own load of pigment. A pointed
# stroke starts from one touch of the brush. Its neighbours hide that, and it saves a triangle.
func _pull(out:Dictionary,row:Dictionary,pose:Transform3D,half:float,knots:Array,press:float,kind:float,pointed:=false):
	var m:float=row.when
	var turn:Basis=pose.basis.orthonormalized()
	var face:Vector3=turn*row.face
	var before:=0
	for t:float in knots:
		var p:Vector3=row.root*((t-m)*(t-1.)/m)+row.belly*(t*(t-1.)/(m*(m-1.)))+row.tip*(t*(t-m)/(1.-m))
		var across:Vector3=(turn*row.side.lerp(row.turn,minf(t/m,1.5))).normalized()
		var wide:float=half*(.60+.58*sin(PI*minf(1.08*t,1.)))*(1.-pow(t,2.1))
		var tone:float=.10+.56*t+.20*sin(2.7*t)+.58*(press-.69)
		var bearing:=Vector2(atan2(across.z,across.x),asin(clampf(across.y,-1.,1.)))
		var i:int=out.v.size()
		var edges:Array=[.5] if t>=1. or (pointed and t<=0.) else [0.,1.]
		for edge:float in edges:
			var sway:float=2.*edge-1.
			out.v.append(pose*p+across*(wide*sway))
			out.n.append((face+across*(.21*sway)).normalized())
			out.uv.append(Vector2(edge,.065+.87*t))
			out.across.append(bearing)
			out.c.append(Color(press,.14+.72*clampf(tone+.044*sway,0.,1.),kind,1.))
		if before==1:out.i.append_array([i-1,i+1,i])
		elif before==2 and edges.size()==1:out.i.append_array([i-2,i-1,i])
		elif before==2:out.i.append_array([i-2,i-1,i+1,i-2,i+1,i])
		before=edges.size()

# A root keeps its place, yaw and size, and there are no more of them. Only the drawing on
# it changes. Snow keeps its fine withered blades and stays a bare sheet between tufts.
# 원화 9 everywhere else: one broad leaf closes what three hairs leave open. No root costs
# more triangles than the authored fan did (54 in the common mesh, 175 in the close one).
# meadow.gdshaderinc reads COLOR as R pressure, G tone, B kind (0 crown, .5 loose or low).
func _sward(source:Mesh,variant:int,shrub:Mesh=null):
	var fan:=_blades(source)
	if fan.is_empty():
		push_error("Unreadable grass fan: "+source.resource_path)
		return null
	var snow:=climate>.35
	var close:=fan.size()>20
	var rng:=RandomNumberGenerator.new()
	rng.seed=7193+variant
	var out:={"v":[],"n":[],"uv":[],"across":[],"c":[],"i":[]}
	if snow:
		if shrub==null:
			for row:Dictionary in fan:
				var step:Vector3=Vector3(row.root.x,0.,row.root.z)*.2
				var pose:=Transform3D(Basis.from_scale(Vector3(1.,rng.randf_range(1.,1.16),1.)),step)
				_pull(out,row,pose,rng.randf_range(.0085,.0145),[0.,.24,.5,.76,1.] if close else [0.,.34,.7,1.],row.press,0.)
		for i in 6:
			var row:Dictionary=fan[(i*7+3*variant)%fan.size()]
			var a:float=GOLDEN*i+1.1*variant
			var size:float=rng.randf_range(.56,.94)
			var basis:=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(size,size*rng.randf_range(1.,1.2),size))
			var foot:Vector3=Vector3(cos(a),0.,sin(a))*lerpf(.15,.25,sqrt((i+.5)/6.))
			var pose:=Transform3D(basis,foot-basis*Vector3(row.root.x,0.,row.root.z))
			_pull(out,row,pose,rng.randf_range(.0075,.0125),[0.,.30,.66,1.] if close else [0.,.44,1.],rng.randf_range(.08,.96),.5)
	else:
		# Feet step off the common point and leaves cross, or a root stands alone like an aloe.
		# The longest rise from its heart with a full arc. The most bent lie low under the rest,
		# loaded darker, and reach for the next root.
		fan.sort_custom(func(p,q):return p.root.distance_squared_to(p.tip)>q.root.distance_squared_to(q.tip))
		var bent:=fan.duplicate()
		bent.sort_custom(func(p,q):return (p.tip-p.root).normalized().y<(q.tip-q.root).normalized().y)
		var tall:int=0 if shrub!=null else (20 if close else 16)
		var lead:int=10 if close else 4
		var low:int=7 if shrub!=null else (6 if close else 5)
		for i in tall+low:
			var lies:bool=i>=tall
			var n:int=i-tall if lies else i
			var row:Dictionary=bent[n] if lies else fan[n]
			var a:float=GOLDEN*n+1.1*variant+(.9 if lies else 0.)
			var way:float=a+rng.randf_range(-.5,.5)*(1. if lies else 2.3)
			var size:=Vector3(1.,rng.randf_range(1.04,1.20),1.)
			if lies:
				# Pressed flat, these arcs ran in and out of the soil and left loose dark triangles.
				# The waist stands clear of the ground and its wash, and the tip droops over them.
				var span:float=rng.randf_range(1.05,1.35)
				var waist:float=rng.randf_range(.19,.27)
				size=Vector3(span,1.,span)
				row=row.duplicate()
				row.belly.y=waist
				row.tip.y=.64*waist
			else:
				# Shorter from its own root, which stays as deep in the soil as it was.
				row=row.duplicate()
				row.belly.y=lerpf(row.root.y,row.belly.y,TURF)
				row.tip.y=lerpf(row.root.y,row.tip.y,TURF)
			var lean:float=atan2(row.tip.z-row.root.z,row.tip.x-row.root.x)
			var basis:=Basis(Vector3.UP,lean-way).scaled(size)
			var out_by:float=lerpf(.05,.17,fposmod(.618*n+.2,1.)) if lies else .19*sqrt((n+.5)/tall)
			var foot:=Vector3(cos(a),0.,sin(a))*out_by
			var pose:=Transform3D(basis,foot-basis*Vector3(row.root.x,0.,row.root.z))
			if lies:_pull(out,row,pose,rng.randf_range(.028,.036),[0.,.45,1.],rng.randf_range(0.,.5),.5,true)
			elif n<lead:_pull(out,row,pose,rng.randf_range(.029,.035),[0.,.30,.66,1.],row.press,0.,true)
			else:_pull(out,row,pose,rng.randf_range(.023,.031),[0.,.42,1.],row.press,0.,true)
	if shrub!=null:
		var own:=shrub.surface_get_arrays(0)
		var k:int=out.v.size()
		for p in own[Mesh.ARRAY_VERTEX]:
			out.v.append(p)
			out.across.append(Vector2.ZERO)
		for n in own[Mesh.ARRAY_NORMAL]:out.n.append(n)
		for q in own[Mesh.ARRAY_TEX_UV]:out.uv.append(q)
		for c in own[Mesh.ARRAY_COLOR]:out.c.append(c)
		for j in own[Mesh.ARRAY_INDEX]:out.i.append(k+j)
	var data:=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=PackedVector3Array(out.v)
	data[Mesh.ARRAY_NORMAL]=PackedVector3Array(out.n)
	data[Mesh.ARRAY_TEX_UV]=PackedVector2Array(out.uv)
	data[Mesh.ARRAY_TEX_UV2]=PackedVector2Array(out.across)
	data[Mesh.ARRAY_COLOR]=PackedColorArray(out.c)
	data[Mesh.ARRAY_INDEX]=PackedInt32Array(out.i)
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return mesh

# 억새. The barbs of a plume are pulled broader until they close into one feather, and the
# straps at its foot finer. Off the snow the whole plant then stands lower.
func _feather(source:Mesh):
	var data:=source.surface_get_arrays(0)
	var at:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var uv:PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
	for i in at.size()-1:
		# The two edges of one knot follow each other.
		if uv[i].x>.01 or uv[i+1].x<.99 or absf(uv[i].y-uv[i+1].y)>.001:continue
		var part:=floorf(uv[i].y)
		if part!=1. and part!=3.:continue
		var spine:Vector3=(at[i]+at[i+1])*.5
		var half:Vector3=(at[i+1]-at[i])*(.95 if part==3. else .35)
		at[i]=spine-half
		at[i+1]=spine+half
	if climate<=.35:
		# 원화 12. The plume keeps its long arc and comes down whole. All of the loss is taken
		# under the lowest plume, on one scale for stalk and strap, so no head leaves its stem.
		# What is buried stays buried.
		var top:=0.
		var collar:=INF
		for i in at.size():
			top=maxf(top,at[i].y)
			if floorf(uv[i].y)==3.:collar=minf(collar,at[i].y)
		var drop:=top*(1.-PLUME)
		collar=clampf(collar,2.*drop,top)
		for i in at.size():
			if at[i].y>0.:at[i]-=Vector3(0.,drop*minf(1.,at[i].y/collar),0.)
	data[Mesh.ARRAY_VERTEX]=at
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return mesh

# 겹친 먹그늘. Two triangles of thin ink lie on the slope under each near root and mix into
# whatever ground is there. Where roots stand close the washes add up, and in a big shade they
# stop at the deep green of the blades' own feet. In the sun a tenth of it is left, so turf and
# ground read as one sheet. The rim is dry brush and ends at zero.
const SHADE = """shader_type spatial;
render_mode unshaded,depth_draw_never,cull_disabled,shadows_disabled,fog_disabled;
uniform sampler2D paper:filter_linear_mipmap,repeat_enable;
uniform sampler2D site:hint_default_white,filter_linear,repeat_disable;
uniform vec4 site_bounds=vec4(-240.,-432.,474.,726.);
uniform vec3 pigment;
uniform vec3 actor_base=vec3(9999.);
varying vec2 place;
varying float ink;
void vertex(){
	place=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
	// The big shade at this root, measured as deep in meadow.gdshaderinc.
	float bank=1.-smoothstep(.21,.66,textureLod(site,(MODEL_MATRIX[3].xz-site_bounds.xy)/site_bounds.zw,0.).b);
	// Gone before the tile that carries it is replaced. The middle distance pays nothing.
	ink=INSTANCE_CUSTOM.b*mix(.10,1.,smoothstep(.35,.85,bank))*(1.-smoothstep(10.,INSTANCE_CUSTOM.g,length(MODEL_MATRIX[3].xz-actor_base.xz)));
	if(ink<.01)VERTEX=vec3(0.);
}
void fragment(){
	float r=length(UV*2.-1.);
	float fibre=(texture(paper,place*vec2(.47,.21)).r-.57)*3.9;
	ALBEDO=pigment;
	ALPHA=ink*(1.-smoothstep(.12,.98,r+.24*fibre))*(1.-smoothstep(.70,1.,r));
}
"""

func _shade_under(pools:Array,t:Transform3D,rise:Vector2):
	var foot:=Vector2(t.origin.x,t.origin.z)
	var size:float=t.basis.y.length()
	# Thin on the fringe of a trail and where turf gives way to rock.
	var ink:float=.78*(1.-smoothstep(.10,.45,_reserve_cell(foot).r))*(1.-smoothstep(.45,.75,rise.length()))
	if ink<.05:return
	# As far as the low leaves of the same root reach in meadow.gdshaderinc.
	var sweep:=sin(.96*foot.x-.52*foot.y)+.68*sin(.97*foot.y+.464*foot.x)+.4*sin(2.4*foot.x)
	var span:float=.66*size*(1.+.45*smoothstep(.55,.80,size)*(1.-smoothstep(.20,.95,.72+.29*sweep)))
	var x:Vector3=t.basis.x.normalized()*span
	var z:Vector3=t.basis.z.normalized()*span
	x.y=rise.x*x.x+rise.y*x.z
	z.y=rise.x*z.x+rise.y*z.z
	var limit:=StreamGrid.meadow_range(foot,2)
	pools.append([Transform3D(Basis(x,Vector3.UP,z),Vector3(foot.x,ground.height(foot.x,foot.y)+.045,foot.y)),
		Color(limit.r,limit.g,ink,0.)])

func _shade_view(pools:Array):
	if not meshes.has("shade"):
		var mat:=ShaderMaterial.new()
		mat.shader=Shader.new()
		mat.shader.code=SHADE
		mat.render_priority=-8
		mat.set_shader_parameter("paper",PAPER)
		mat.set_shader_parameter("site",site_wash)
		mat.set_shader_parameter("site_bounds",Vector4(bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y))
		mat.set_shader_parameter("pigment",Vector3(.045,.215,.145) if index=="e" else (Vector3(.070,.160,.165) if dusk else Vector3(.062,.235,.105)))
		paints["shade"]=mat
		var sheet:=PlaneMesh.new()
		sheet.size=Vector2(2.,2.)
		sheet.material=mat
		meshes["shade"]=sheet
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=meshes["shade"]
	mm.use_custom_data=true
	mm.instance_count=pools.size()
	for i in pools.size():
		mm.set_instance_transform(i,pools[i][0])
		mm.set_instance_custom_data(i,pools[i][1])
	var view:=MultiMeshInstance3D.new()
	view.multimesh=mm
	view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view

# gather를 주면 발치의 먹그늘을 거기에 모으기만 한다. 나눠 세우는 칸은 그물을 다 세운 뒤 한 장으로 건다.
func _submit(parent:Node,tables:Dictionary,low:bool,detail_starts:Dictionary={},shaded:=false,gather=null):
	var pools:Array=[] if gather==null else gather
	for key in tables:
		var list=tables[key]
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=_mesh(key)
		mm.use_colors=true
		mm.use_custom_data=true
		mm.instance_count=list.size()
		var stone=key.get_slice("_",0) in STONE
		var audit=not low and get_tree().has_method(&"survey_instance")
		var sown:bool=low and String(key).get_slice("_",0) in ["grass","azalea"]
		var first_detail:int=detail_starts.get(key,list.size())
		for i in list.size():
			var t:Transform3D=list[i]
			if stone:
				t=clearance.fit(t,true)
				if index>="g":footing.mark_stone(key,mm.mesh,t)
			mm.set_instance_transform(i,t)
			mm.set_instance_color(i,Color.WHITE)
			var seed_position:Vector3=layout.source(t.origin) if not low and not stone and key!="berry" else t.origin
			var data=Color(0,0,0,float(posmod(hash(seed_position),3))*.31)
			if low:
				var foot:=Vector2(t.origin.x,t.origin.z)
				data=StreamGrid.meadow_range(foot,3 if i<first_detail else 2)
				if sown:
					# The range leaves two channels free. They lay the turf on its slope,
					# the transform of the root itself is never touched.
					var rise:Vector2=_slope(foot).limit_length(.9)
					data.b=rise.x
					data.a=rise.y
					if shaded:_shade_under(pools,t,rise)
			mm.set_instance_custom_data(i,data)
			if audit and key!="berry":get_tree().survey_instance(key,mm.mesh,t,data,stone)
		var view=MultiMeshInstance3D.new()
		view.multimesh=mm
		view.set_meta(&"catalog",key)
		if low or key=="berry":
			view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if sown:view.extra_cull_margin=.6
		if not low:
			if stone or key=="berry":
				view.visibility_range_end=112.
				view.visibility_range_end_margin=6.
			else:
				# The shared block window already owns the far cutoff. The
				# extra margin accommodates the wide crown shader profile.
				view.extra_cull_margin=2.85
				if key.get_slice("_",1)!="0":
					view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(view)
	if gather==null and not pools.is_empty():parent.add_child(_shade_view(pools))

func _add(tables:Dictionary,key:String,p:Vector2,h:float,scale_amount:float,rot:float):
	if not tables.has(key):tables[key]=[]
	var transform3=Transform3D(Basis(Vector3.UP,rot).scaled(Vector3.ONE*scale_amount),Vector3(p.x,h,p.y))
	tables[key].append(transform3)

func _slope(p:Vector2):
	return Vector2(ground.height(p.x+.5,p.y)-ground.height(p.x-.5,p.y),
		ground.height(p.x,p.y+.5)-ground.height(p.x,p.y-.5))

func _reserve_cell(p:Vector2):
	return mask.get_pixelv(Vector2i(p-bounds.position))

# Resolve the placement plan once. Only the middle component of a tree key
# is a LOD. Species, base shape, world transform and colour seed stay fixed.
# 지은 것의 발자리에 드는 나무는 세우지 않는다. 실제로 선 줄만 돌려준다.
func _woodland(rows:Array)->Array:
	var planted:=[]
	var space:=get_world_3d().direct_space_state
	for row in rows:
		var p = Vector2(row[1],row[2])
		if given.any(func(spot):return spot.distance_squared_to(p)<.01):continue
		var h=ground.height(p.x,p.y)-.10-minf(.72,_slope(p).length()*.53)
		var basis:=Basis(Vector3.UP,row[4]).scaled(Vector3.ONE*row[3])
		var tree:Transform3D=layout.pose(Transform3D(basis,Vector3(p.x,h,p.y)))
		if footprint.takes(tree.origin):continue
		planted.append(row)
		rooting.stand(tree.origin,space)
		if dusk and dusk.burn and not get_tree().has_method(&"survey_instance") and dusk.burn.take(row[0],tree):continue
		var dest:=Vector2(tree.origin.x,tree.origin.z)
		var id:=Vector2i((dest/TILE).floor())
		if not tree_rows.has(id):tree_rows[id]={}
		if not tree_rows[id].has(row[0]):tree_rows[id][row[0]]=[]
		tree_rows[id][row[0]].append(tree)
		var k = row[0].get_slice("_",0)
		counts[k]=counts.get(k,0)+1
	if get_tree().has_method(&"survey_instance"):
		# Submit through the real material, crown and clearance path. As in D,
		# the contact bake consumes the first (near) mesh of each root.
		var batch:=Node3D.new()
		for lod in 3:
			var tables:={}
			for id in tree_rows:_tree_models(tables,id,lod)
			_submit(batch,tables,false)
		batch.free()
		return planted
	var blocks:={}
	for id in tree_rows:
		var block:=StreamGrid.tree_block(id)
		if not blocks.has(block):blocks[block]={}
		_tree_models(blocks[block],id,2)
	for block in blocks:
		var batch:=Node3D.new()
		tree_blocks[block]=batch
		add_child(batch)
		_submit(batch,blocks[block],false)
	if dusk and dusk.burn:
		dusk.burn.plant()
		counts.merge(dusk.burn.counts)
	return planted

func _tree_models(tables:Dictionary,id:Vector2i,lod:int):
	for key:String in tree_rows[id]:
		var model:="%s_%d_%s"%[key.get_slice("_",0),lod,key.get_slice("_",2)]
		if not tables.has(model):tables[model]=[]
		tables[model].append_array(tree_rows[id][key])

func _outcrops(rows:Array):
	var groups={}
	for row in rows:
		var key:String=row[0]
		var p=Vector2(row[1],row[2])
		if key!="berry" and not clearance.keep(p):continue
		if footprint.takes(Vector3(p.x,ground.height(p.x,p.y),p.y)):continue
		var size:float=row[3]
		var block=Vector2i((p/38.).floor())
		if not groups.has(block):groups[block]={}
		var group=groups[block]
		if not group.has(key):group[key]=[]
		var grad=_slope(p)
		var normal=Vector3(-grad.x,1.,-grad.y).normalized()
		if key=="berry":normal=Vector3.UP
		var tilt=Basis(Quaternion(Vector3.UP,normal))*Basis(Vector3.UP,row[4])
		var h=ground.height(p.x,p.y)-size*(.04 if key=="berry" else .069)
		group[key].append(Transform3D(tilt.scaled(Vector3.ONE*size),Vector3(p.x,h,p.y)))
		var k=key.get_slice("_",0)
		counts[k]=counts.get(k,0)+1
	for group in groups:
		var tables: Dictionary = groups[group]
		# The winter berry shrubs live in the stone batches, outside the
		# streamed meadow. Do not change the random draws or stone transforms.
		if tables.has("berry"):
			var removed = clearance.meadow(tables,{})
			footprint.clear(tables,{},removed)
			counts.berry -= removed.get("berry",0)
			if get_tree().has_method(&"survey_meadow") and tables.has("berry"):
				get_tree().survey_meadow({"berry":tables.berry},Transform3D.IDENTITY,true)
		_submit(self,tables,false)

# Estimate shelter from uphill relief towards the key light. Short samples
# also pick up shoulders. This is an art mask, independent of dynamic shadows.
func _shelter(p:Vector2,grad:Vector2):
	var towards=Vector2(-.386,.559).normalized()
	var y=ground.height(p.x,p.y)
	var rise=grad.dot(towards)
	for step in [4.,10.]:
		var q=p+towards*step
		if bounds.has_point(q):rise=maxf(rise,(ground.height(q.x,q.y)-y)/step)
	return smoothstep(.10,.92,rise)

func _spring_herb(p:Vector2,grad:Vector2,f:float,sweep:float):
	var patch=sin(.45*p.x+.24*p.y)+.77*sin(.75*p.y-.27*p.x)
	var shade=_shelter(p,grad)
	# Cool gorge. Arching fern groups back the prostrate mats.
	if index=="e":
		if shade>.36 and sweep>-.46:
			if f<.28:return "fern"
			if f<.43 and grad.length()<.24:return "clubmat"
		if patch>-.28 and sweep>.04:
			if f<.077:return "azalea"
			if f<.34:return "flower"
	# Sunward edge. Keep distinct pink masses apart from the yellow drifts.
	elif shade<.65:
		if patch>.29 and sweep>-.21:
			if f<.155:return "azalea"
			if f<.35:return "flower"
		elif patch<-.32 and sweep>-.12 and f<.39:return "yellow"
	elif f<.14 and sweep>-.21:return "fern"
	return "grass"

# The rhythm of the sheet. Every tuft of the source meadow stays, on the exact
# origin that the clearance ledger knows. Between the stands it is only shorter.
# meadow.gdshaderinc reads the same field and keeps that turf calm.
func _stand(p:Vector2)->float:
	var tide:=sin(.137*p.x+.094*p.y)+.71*sin(.121*p.y-.083*p.x+1.7)
	return lerpf(.72,1.08,smoothstep(-.62,.70,tide))

const EFFORT:=[760,160] # 가까운 칸과 바깥 고리의 칸에 드는 일(stream_ahead.gd)

# 짓는 중인 풀밭 한 칸. 나눠 지어도 난수와 차례가 이어지므로 한 번에 지은 칸과 같다.
class Plot:
	var id:Vector2i
	var middle:bool # 앞부분의 포기만 서는 바깥 고리
	var batch:=Node3D.new()
	var ready:=false
	var tables:={}
	var detail_starts:={}
	var live:={} # 종마다 선 포기 수
	var rng:=RandomNumberGenerator.new()
	var drawn:=0 # 지금까지 고른 포기 후보
	var rows:=[] # 다 고른 뒤 아직 세우지 않은 그물
	var pools:=[]

# 칸은 다 고르기 전부터 트리에 감춰 둔다. 도중에 맵을 떠나도 맵과 함께 풀린다.
func plot(key:Vector3i)->Plot:
	var bed:=Plot.new()
	bed.id=Vector2i(key.x,key.y)
	bed.middle=key.z==1
	bed.batch.hide()
	add_child(bed.batch)
	bed.rng.seed=hash(Vector3i(bed.id.x,bed.id.y,stem_seed))
	companions.plant(bed.id,bed.tables,{},bed.live)
	if dusk and dusk.burn:dusk.burn.graze(bed.tables,{},bed.live)
	return bed

func till(bed:Plot,quota:int)->int:
	var used:=0
	var samples:=495 if index in ["b","c"] else 568
	var prefix:=StreamGrid.meadow_prefix(samples)
	var total:=prefix if bed.middle else samples
	if bed.drawn<total:
		used=mini(quota,total-bed.drawn)
		_pick(bed,bed.drawn+used,prefix)
		if bed.drawn<total:return used
		_weed(bed)
	while not bed.rows.is_empty() and used<quota:
		var key:String=bed.rows.pop_front()
		used+=bed.tables[key].size()
		_submit(bed.batch,{key:bed.tables[key]},true,bed.detail_starts,not bed.middle and climate==0.,bed.pools)
	if bed.rows.is_empty():
		if not bed.pools.is_empty():bed.batch.add_child(_shade_view(bed.pools))
		bed.batch.set_meta(&"live",bed.live)
		bed.ready=true
	return used

# 후보를 until번째 앞까지 고른다.
func _pick(bed:Plot,until:int,prefix:int):
	var id:=bed.id
	var middle:=bed.middle
	var tables:=bed.tables
	var detail_starts:=bed.detail_starts
	var rng:=bed.rng
	for i in range(bed.drawn,until):
		var p=(Vector2(id)+Vector2(rng.randf(),rng.randf()))*TILE
		if not bounds.grow(-.6).has_point(p):continue
		var c=_reserve_cell(p)
		if c.r>.57 or c.b>.5:continue
		var slope=_slope(p)
		if slope.length()>.81:continue
		var sweep=sin(.96*p.x-.52*p.y)+.68*sin(.97*p.y+.464*p.x)+.4*sin(2.4*p.x)
		var r=rng.randf()
		var density=.72+.29*sweep-.50*climate
		if r>density:continue
		var species="grass"
		var f=rng.randf()
		if climate>0.:
			if f<.092 and sweep>.04:species="silver"
			if climate<.36 and f<.055 and sweep>.91:species="azalea"
		elif c.r<.25:
			if dusk:species=dusk.herb(p,ground.height(p.x,p.y),f,c.g>.5)
			else:species=summer.herb(p,slope,f,sweep,_shelter(p,slope)) if summer else _spring_herb(p,slope,f,sweep)
		var scale_amount=(.79+.16*sweep+.27*rng.randf())*(1.-c.r*.74)
		if species=="grass" and climate==0.:scale_amount*=_stand(p)
		if c.a>.38:
			# Consume the same random draws before trimming. Keep the next
			# patch at exactly the same world location when the lane changes.
			if c.a>.83:continue
			species="grass"
			scale_amount*=lerpf(1.,.19,smoothstep(.38,.84,c.a))
		if species=="azalea":scale_amount*=.82 if index=="f" else .71
		if dusk and dusk.burn:
			scale_amount*=dusk.burn.crop(p,f)
			if scale_amount<=0.:continue
		if footing and not footing.clear(p,species,scale_amount):continue
		var variant=i%3
		if species=="azalea" and index in ["c","f"] and variant==1:variant=(i%2)*2
		# Change the mesh, never the seed stream or the position. Common
		# grass and silver keep their exact fans on both sides of the seam.
		var detail:=1 if middle else 0
		if species=="grass":detail=0 if i>=prefix and i%7==0 else 1
		if species=="silver":detail=1 if dusk else 0
		var key="%s_%d_%d"%[species,detail,variant]
		if i>=prefix and not detail_starts.has(key):
			detail_starts[key]=tables[key].size() if tables.has(key) else 0
		var y=ground.height(p.x,p.y)
		var rot=1.4+.42*sweep+.63*f
		if species=="clubmat":
			var normal=Vector3(-slope.x,1.,-slope.y).normalized()
			var basis=Basis(Quaternion(Vector3.UP,normal))*Basis(Vector3.UP,rot)
			if not tables.has(key):tables[key]=[]
			tables[key].append(Transform3D(basis.scaled(Vector3.ONE*scale_amount),Vector3(p.x,y-.005,p.y)))
		else:
			_add(tables,key,p,y-.035-.06*slope.length(),scale_amount,rot)
		bed.live[species]=bed.live.get(species,0)+1
	bed.drawn=until

# 돌과 지은 것의 자리에 든 포기를 걷고, 남은 것을 그물마다 세울 차례로 둔다.
func _weed(bed:Plot):
	var removed = clearance.meadow(bed.tables,bed.detail_starts)
	footprint.clear(bed.tables,bed.detail_starts,removed,Rect2(Vector2(bed.id)*TILE,Vector2.ONE*TILE))
	for kind in removed:bed.live[kind]-=removed[kind]
	if get_tree().has_method(&"survey_meadow"):
		get_tree().survey_meadow(bed.tables)
	else:
		bed.rows=bed.tables.keys()

# 한 칸을 한 번에 짓는다. 배치 도구와 검사가 부른다.
func _meadow(id:Vector2i,middle:=false):
	var batch:=ahead.take(Vector3i(id.x,id.y,int(middle)))
	if not middle:_census(id,batch)
	return batch

func _census(id:Vector2i,batch:Node3D):
	lower_counts[id]=batch.get_meta(&"live")
	for kind in lower_counts[id]:counts[kind]=counts.get(kind,0)+lower_counts[id][kind]

# 5x5칸은 모든 포기(0), 그 바깥 고리는 앞부분만(1) 선다.
func tier(id:Vector2i,center:Vector2i)->int:
	var edge:=(id-center).abs()
	var ring:=maxi(edge.x,edge.y)
	return 0 if ring<=2 else (1 if ring==3 else -1)

func fresh(center:Vector2i)->Array[Vector3i]:
	var out:Array[Vector3i]=[]
	for z in range(-3,4):
		for x in range(-3,4):
			var id:=center+Vector2i(x,z)
			var level:=tier(id,center)
			if not (mid_tiles if level else tiles).has(id):out.append(Vector3i(id.x,id.y,level))
	return out

func _stream_tiles(point: Vector2, delta := 0.):
	var center := StreamGrid.center(point, last)
	if not tree_blocks.is_empty():
		forest.stream_trees(point,center,tree_rows,self,_submit.bind(false))
	if dusk and dusk.burn:dusk.burn.follow(point,center)
	if center == last:
		ahead.walk(point, delta)
		return
	var due := ahead.cross(point, center, delta)
	last = center
	for block in tree_blocks:
		tree_blocks[block].visible=StreamGrid.show_block(block,center)
	for id in tiles.keys():
		if tier(id,center) == 0:
			continue
		for kind in lower_counts[id]:
			counts[kind] -= lower_counts[id][kind]
		lower_counts.erase(id)
		ahead.leave(Vector3i(id.x,id.y,0),tiles[id])
		tiles.erase(id)
	# The outer ring renders only the prefix. Keep it separate from the
	# 5x5 census so returning across a seam never double-counts plants.
	for id in mid_tiles.keys():
		if tier(id,center)==1:continue
		ahead.leave(Vector3i(id.x,id.y,1),mid_tiles[id])
		mid_tiles.erase(id)
	for key in due:
		var id:=Vector2i(key.x,key.y)
		if key.z==1:
			mid_tiles[id]=ahead.take(key)
			continue
		tiles[id]=ahead.take(key)
		_census(id,tiles[id])

func _process(delta):
	if not built:
		return
	var actor: Vector3 = stage.player.global_position
	_stream_tiles(Vector2(actor.x, actor.z), delta)
	# 서 있고 새 물감도 없으면 모두 이 자리를 이미 받았다. 위에서 칸을 지으며 생긴 물감은 이 프레임에 받는다.
	if actor == told and paints.size() == told_count:
		return
	told = actor
	told_count = paints.size()
	for mat in paints.values():
		mat.set_shader_parameter("actor_base", actor)
