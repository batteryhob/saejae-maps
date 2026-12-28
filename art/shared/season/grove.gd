extends Node3D
## Disposable surface study. Rebuild all masks from the active map, keep the D ledger separate.
const PAPER = preload("res://art/shared/hanji.png")
const HILLS = preload("res://art/shared/season/hills.gdshader")
const PHASE = {"a": .64, "b": .46, "c": .29, "e": 0., "f": 0.}
const StreamGrid = preload("res://art/shared/stream_grid.gd")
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
var root_fitter = preload("res://art/shared/root_fit.gd").new()
var counts := {}
var meshes := {}
var paints := {}
var tiles := {}
var mid_tiles := {}
var tree_rows := {}
var tree_blocks := {}
var tree_cells := {}
var last := Vector2i(99999,99999)
var stem_seed := 0
var lower_counts := {}

func _ready():
	stage=get_parent()
	while stage and not stage.is_in_group(&"map"):
		stage=stage.get_parent()
	if not stage or not stage.data.map in PHASE:
		push_error("Unsupported study host")
		return
	if not stage.snapshot().playable:await stage.playable
	index=stage.data.map
	climate=PHASE[index]
	clearance=preload("res://art/shared/clearance.gd").new(index)
	ground=stage.ground
	bounds=stage.data.bounds
	global_transform=Transform3D.IDENTITY
	stem_seed=hash("saejae-slope:"+index)
	_reserve()
	if get_tree().has_method(&"plan_sites"):
		get_tree().plan_sites(self)
		return
	var plan = JSON.parse_string(FileAccess.get_file_as_string("res://art/%s/siting.json" % index))
	if not plan is Dictionary or plan.get("version")!=2 or plan.get("map")!=index:
		push_error("Missing or stale habitat rows " + index)
		return
	_surfaces()
	_woodland(plan.trees)
	_outcrops(plan.stones)
	preload("res://art/shared/season/landscape.gd").install(self, stage, plan.trees, climate)
	if index in ["a","f"]:
		preload("res://art/shared/hydro/af_water.gd").install(self, stage)
	built=true
	_process(0.)
	print("GROVE ", index, " ", JSON.stringify(counts))

# Red is only the painted trail centre. Green protects high silhouettes,
# Blue excludes herbs in clearings. Alpha keeps the axis of a dry gully low
# without turning it into an ochre trail or changing its snow cover.
func _stamp(a:Vector2,b:Vector2,radius:float,trail:bool,low:bool,walkable_gully:=false):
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
					row.kind=="gully" and walking_axes.has(row.id))
		elif row.has("poly"):
			var rect=Rect2(Vector2(row.poly[0][0],row.poly[0][1]),Vector2.ZERO)
			for p in row.poly:rect=rect.expand(Vector2(p[0],p[1]))
			_stamp(rect.get_center(),rect.get_center(),.5*rect.size.length()+2.,false,false)
		# Follow the same curved stream corridor as Land, including bends
		# between the authored samples. Keep low cover out of the bed.
		if row.kind=="stream":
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
	var origins={}
	for row in stage.data.props:
		if row.kind in ["fire","kickrock"]:origins[row.arena]=Vector2(row.pos.x,row.pos.z)
	for row in stage.data.props:
		if row.kind=="dummy" and origins.has(row.arena):
			_stamp(origins[row.arena],Vector2(row.pos.x,row.pos.z),3.,false,true)
		_circle(stage.where(row),5.8 if row.kind=="portal" else 3.8,true)
		_circle(stage.where(row),8.,false)
	for row in stage.data.beats:_circle(row.pos,7.,false)
	for row in stage.data.arenas:_circle(row.center,row.clear+2.,true)
	for row in stage.data.solids:
		for at in row.at:
			_circle(Vector3(at[0],at[1],at[2]),maxf(row.size.x,row.size.z)*.65+1.,false)

func _surfaces():
	var land=ShaderMaterial.new()
	land.shader=HILLS
	land.set_shader_parameter("paper",PAPER)
	land.set_shader_parameter("paths",ImageTexture.create_from_image(mask))
	land.set_shader_parameter("bounds",Vector4(bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y))
	land.set_shader_parameter("thaw",climate)
	land.set_shader_parameter("aspect",-1. if index=="e" else (1. if index=="f" else 0.))
	var roots_image: Image = load("res://art/%s/contact.res" % index)
	land.set_shader_parameter("root_mask", ImageTexture.create_from_image(roots_image))
	var wash_image: Image = load("res://art/%s/wash.res" % index)
	site_wash=ImageTexture.create_from_image(wash_image)
	land.set_shader_parameter("wash_field",site_wash)
	var cliff=land.duplicate()
	cliff.set_shader_parameter("wall",true)
	for part in stage.get_node("Pieces").get_children():
		var kind=part.get_meta("kind","")
		var skin=part.get_node_or_null("Skin")
		if not skin or kind not in ["ground","wall","boulder","cave","pine"]:continue
		if kind=="pine":
			# Keep the original contact and use the exact solid positions below.
			skin.visible=false
			continue
		for surface in skin.find_children("*","MeshInstance3D",true,false):
			surface.material_override=land if kind=="ground" else cliff
	for node in stage.get_node("Sky").get_children():
		if node is MeshInstance3D:node.material_override=cliff
		if node is WorldEnvironment:
			var env=node.environment
			env.fog_density=.004
			env.fog_light_color=Color("99c8ed")
			env.fog_sky_affect=0.
			env.background_mode=Environment.BG_SKY
			env.sky=Sky.new()
			env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
			var sky=ShaderMaterial.new()
			sky.shader=load("res://art/d/looks/light/summer.gdshader")
			sky.set_shader_parameter("paper",PAPER)
			sky.set_shader_parameter("elevation",-.052)
			env.sky.sky_material=sky
		if node is DirectionalLight3D and node.shadow_enabled:
			node.directional_shadow_max_distance=44.
			node.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS

# Copy materials per scene. Crossing into D must never change the retained
# blade, branch or bud uniforms via the ResourceLoader cache.
func _paint(original:ShaderMaterial):
	if paints.has(original):return paints[original]
	var mat=original.duplicate()
	var params={}
	for u in original.shader.get_shader_uniform_list():
		var v=original.get_shader_parameter(u.name)
		if v!=null:params[u.name]=v
	var name_only=original.shader.resource_path.get_file()
	if name_only in ["leaves.gdshader","herbs.gdshader","wood.gdshader"]:
		var rime=climate>.35 and name_only=="herbs.gdshader"
		var dust=climate>.6 and original.resource_path.ends_with("/pine.tres")
		var look="snow" if rime or dust else "looks/light"
		mat.shader=load("res://art/d/"+look+"/"+name_only)
		for key in params:mat.set_shader_parameter(key,params[key])
		# Replace any exposure map retained by the shared material, even
		# when this build has no local survey texture.
		if name_only=="herbs.gdshader":
			mat.set_shader_parameter("site",site_wash)
			mat.set_shader_parameter("site_bounds",Vector4(bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y))
	mat.set_shader_parameter("spring",climate==0.)
	mat.set_shader_parameter("winter",climate>0.)
	mat.set_shader_parameter("autumn",false)
	paints[original]=mat
	return mat

func _mesh(key:String):
	if meshes.has(key):return meshes[key]
	var birch=key.begins_with("birch_")
	var base="res://art/d/birch/" if birch else "res://art/shared/plants/"
	if key=="berry":return preload("res://art/d/looks/berry.res")
	if key.get_slice("_",0) in STONE:base="res://art/d/stone/"
	var source=load(base+key+".res")
	var mesh=source.duplicate()
	if birch and climate>0.:
		mesh=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,source.surface_get_arrays(0))
	for i in mesh.get_surface_count():
		var ink=_paint(source.surface_get_material(i))
		# Grass shares blade.tres with the flowers. Never tint their petals.
		if key.begins_with("grass_") and index in ["e","f"]:
			ink=ink.duplicate()
			ink.set_shader_parameter("tint",Color(.61,.96,1.27) if index=="e" else Color(1.34,1.03,.82))
			paints[key+str(i)]=ink
		mesh.surface_set_material(i,ink)
	meshes[key]=mesh
	return mesh

func _submit(parent:Node,tables:Dictionary,low:bool,detail_starts:Dictionary={}):
	for key in tables:
		var list=tables[key]
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=_mesh(key)
		mm.use_colors=true
		mm.use_custom_data=true
		mm.instance_count=list.size()
		var stone=key.get_slice("_",0) in STONE
		var shape:=String(key).get_slice("_",0)+"_"+String(key).get_slice("_",2)
		var fit_roots:bool=not low and String(key).get_slice("_",1) in ["0","1"] and root_fitter.ROOT_ENDS.has(shape)
		var audit=not low and get_tree().has_method(&"survey_instance")
		var first_detail:int=detail_starts.get(key,list.size())
		for i in list.size():
			var t:Transform3D=list[i]
			if not low and key!="berry":t=clearance.fit(t,stone)
			mm.set_instance_transform(i,t)
			mm.set_instance_color(i,Color.WHITE)
			var tag=float(posmod(hash(t.origin),3))*.31
			var data=Color(0,0,0,tag)
			if fit_roots:
				data=root_fitter.fit(shape,t,ground)
				data.a=tag
			if low:
				var foot:=Vector2(t.origin.x,t.origin.z)
				data=StreamGrid.meadow_range(foot,3 if i<first_detail else 2)
			mm.set_instance_custom_data(i,data)
			if audit and key!="berry":get_tree().survey_instance(key,mm.mesh,t,data,stone)
		var view=MultiMeshInstance3D.new()
		view.multimesh=mm
		view.set_meta(&"catalog",key)
		if low or key=="berry":
			view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
func _woodland(rows:Array):
	for row in rows:
		var p = Vector2(row[1],row[2])
		var id:=Vector2i((p/TILE).floor())
		if not tree_rows.has(id):tree_rows[id]={}
		var h=ground.height(p.x,p.y)-.10-minf(.72,_slope(p).length()*.53)
		_add(tree_rows[id],row[0],p,h,row[3],row[4])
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
		return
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

func _tree_models(tables:Dictionary,id:Vector2i,lod:int):
	for key:String in tree_rows[id]:
		var model:="%s_%d_%s"%[key.get_slice("_",0),lod,key.get_slice("_",2)]
		if not tables.has(model):tables[model]=[]
		tables[model].append_array(tree_rows[id][key])

func _stream_trees(center:Vector2i):
	if tree_blocks.is_empty():return
	for block in tree_blocks:
		tree_blocks[block].visible=StreamGrid.show_block(block,center)
	for id in tree_cells.keys():
		if StreamGrid.stream_cell(id,center):continue
		tree_cells[id].free()
		tree_cells.erase(id)
	for z in range(-StreamGrid.TREE_WINDOW,StreamGrid.TREE_WINDOW+1):
		for x in range(-StreamGrid.TREE_WINDOW,StreamGrid.TREE_WINDOW+1):
			var id:=center+Vector2i(x,z)
			if not tree_rows.has(id) or not StreamGrid.stream_cell(id,center):continue
			var lod:=StreamGrid.tree_lod(id,center)
			if tree_cells.has(id):
				if tree_cells[id].get_meta(&"lod")==lod:continue
				tree_cells[id].free()
			var tables:={}
			_tree_models(tables,id,lod)
			var batch:=Node3D.new()
			batch.set_meta(&"lod",lod)
			tree_cells[id]=batch
			add_child(batch)
			_submit(batch,tables,false)

func _outcrops(rows:Array):
	var groups={}
	for row in rows:
		var key:String=row[0]
		var p=Vector2(row[1],row[2])
		if key!="berry" and not clearance.keep(p):continue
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

func _meadow(id:Vector2i,middle:=false):
	var batch=Node3D.new()
	add_child(batch)
	var tables={}
	var detail_starts:={}
	var rng=RandomNumberGenerator.new()
	rng.seed=hash(Vector3i(id.x,id.y,stem_seed))
	var samples:=568 if index in ["a","e","f"] else 495
	var prefix:=StreamGrid.meadow_prefix(samples)
	if not middle:lower_counts[id]={}
	for i in (prefix if middle else samples):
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
		elif c.r<.25:species=_spring_herb(p,slope,f,sweep)
		var scale_amount=(.79+.16*sweep+.27*rng.randf())*(1.-c.r*.74)
		if c.a>.38:
			# Consume the same random draws before trimming. Keep the next
			# patch at exactly the same world location when the lane changes.
			if c.a>.83:continue
			species="grass"
			scale_amount*=lerpf(1.,.19,smoothstep(.38,.84,c.a))
		if species=="azalea":scale_amount*=.82 if index=="f" else .71
		var variant=i%3
		if species=="azalea" and index in ["c","f"] and variant==1:variant=(i%2)*2
		# Change the mesh, never the seed stream or the position. Common
		# grass and silver keep their exact fans on both sides of the seam.
		var detail:=1 if middle else 0
		if species=="grass":detail=0 if i>=prefix and i%7==0 else 1
		if species=="silver":detail=0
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
		if not middle:
			lower_counts[id][species]=lower_counts[id].get(species,0)+1
			counts[species]=counts.get(species,0)+1
	var removed = clearance.meadow(tables,detail_starts)
	if not middle:
		for kind in removed:
			lower_counts[id][kind]-=removed[kind]
			counts[kind]-=removed[kind]
	if get_tree().has_method(&"survey_meadow"):
		get_tree().survey_meadow(tables)
	else:
		_submit(batch,tables,true,detail_starts)
	return batch

func _stream_tiles(point: Vector2):
	var center := StreamGrid.center(point, last)
	if center == last:
		return
	last = center
	_stream_trees(center)
	for id in tiles.keys():
		var edge: Vector2i = (id - center).abs()
		if maxi(edge.x, edge.y) <= 2:
			continue
		for kind in lower_counts[id]:
			counts[kind] -= lower_counts[id][kind]
		lower_counts.erase(id)
		tiles[id].free()
		tiles.erase(id)
	# The outer ring renders only the prefix. Keep it separate from the
	# 5x5 census so returning across a seam never double-counts plants.
	for id in mid_tiles.keys():
		var edge:Vector2i=(id-center).abs()
		if maxi(edge.x,edge.y)==3:continue
		mid_tiles[id].free()
		mid_tiles.erase(id)
	for z in range(-3, 4):
		for x in range(-3, 4):
			var id := center + Vector2i(x, z)
			if maxi(absi(x),absi(z))==3:
				if not mid_tiles.has(id):mid_tiles[id]=_meadow(id,true)
			elif not tiles.has(id):
				tiles[id] = _meadow(id)

func _process(_delta):
	if not built:
		return
	var actor: Vector3 = stage.player.global_position
	_stream_tiles(Vector2(actor.x, actor.z))
	for mat in paints.values():
		mat.set_shader_parameter("actor_base", actor)
