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
var climate:float
var index:String
var built := false
var clearance
var counts := {}
var meshes := {}
var paints := {}
var tiles := {}
var last := Vector2i(99999,99999)
var roots := {}
var stem_seed := 0
var lower_counts := {}
var siting := {}

# Apply the reviewed plan before the independent tree / boulder fitter.
# Landmark trees come from existing game solids, not automatic planting.
func _scale_at(key:String, p:Vector2, amount:float, tree:bool) -> float:
	if get_tree().has_method(&"fit_site"):
		return get_tree().fit_site(stage,_mesh(key),p,amount,tree)
	return siting.get(p,amount)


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
	if not get_tree().has_method(&"fit_site"):
		var plan = JSON.parse_string(FileAccess.get_file_as_string("res://art/%s/siting.json" % index))
		if not plan is Dictionary or not plan.has("edits"):
			push_error("Missing siting plan " + index)
			return
		for edit in plan.edits:siting[Vector2(edit[0],edit[1])] = edit[2]
	_reserve()
	_surfaces()
	_woodland()
	_outcrops()
	siting.clear()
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
		# D writes its own exposure texture into a cached resource. Other
		# maps use their own terrain and the default white exposure.
		if name_only=="herbs.gdshader":mat.set_shader_parameter("site",null)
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

func _submit(parent:Node,tables:Dictionary,low:bool):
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
		for i in list.size():
			var t:Transform3D=list[i]
			if not low and key!="berry":t=clearance.fit(t,stone)
			mm.set_instance_transform(i,t)
			mm.set_instance_color(i,Color.WHITE)
			var tag=float(posmod(hash(t.origin),3))*.31
			var data=Color(0,0,0,tag)
			if low:data=Color(14.,19.,0.,1.)
			mm.set_instance_custom_data(i,data)
			if audit and key!="berry":get_tree().survey_instance(key,mm.mesh,t,data,stone)
		var view=MultiMeshInstance3D.new()
		view.multimesh=mm
		if not low:
			view.visibility_range_end=112. if key.get_slice("_",0) in STONE or key=="berry" else 325.
			view.visibility_range_end_margin=6.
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

func _tree(groups:Dictionary,p:Vector2,k:String,scale_amount:float,rot:float,rng:RandomNumberGenerator,landmark=false):
	# A 9 m neighbourhood rejects the previous profile of the same species.
	var cell=Vector2i((p/9.).floor())
	var skip={}
	for dz in range(-1,2):
		for dx in range(-1,2):
			for other in roots.get(cell+Vector2i(dx,dz),[]):
				var d=p.distance_squared_to(other[0])
				if d<17.64 and not landmark:return
				if d<81. and other[1]==k:skip[other[2]]=true
	var variant=rng.randi_range(0,2)
	for j in 3:
		if not skip.has(variant):break
		variant=(variant+1)%3
	if skip.has(variant) and not landmark:return
	var key="%s_%d_%d"%[k,0 if landmark else 1,variant]
	if not landmark:
		scale_amount=_scale_at(key,p,scale_amount,true)
		if scale_amount<=0.:return
	if not roots.has(cell):roots[cell]=[]
	roots[cell].append([p,k,variant])
	var batch=Vector2i((p/64.).floor())
	if not groups.has(batch):groups[batch]={}
	var h=ground.height(p.x,p.y)-.10-minf(.72,_slope(p).length()*.53)
	_add(groups[batch],key,p,h,scale_amount,rot)
	counts[k]=counts.get(k,0)+1

func _woodland():
	var groups={}
	var rng=RandomNumberGenerator.new()
	rng.seed=stem_seed
	for row in stage.data.solids:
		if row.kind!="pine":continue
		for at in row.at:
			var p=Vector2(at[0],at[2])
			_tree(groups,p,"pine",row.size.y/8.5,deg_to_rad(at[3])+.73*rng.randf(),rng,true)
	# Jitter the candidates, then favour recurring stands along the same shoulder.
	for i in int(bounds.get_area()/29.):
		var p=bounds.position+Vector2(rng.randf(),rng.randf())*bounds.size
		if not bounds.grow(-1.5).has_point(p) or _reserve_cell(p).g>.5:continue
		var n=_slope(p)
		if n.length()>1.14:continue
		var habitat=sin(.082*p.x+.042*p.y)+.79*sin(.112*p.y-.051*p.x)+.33*cos(.227*p.x-.081*p.y)
		if habitat<-.85 or rng.randf()>.55+.32*habitat:continue
		var k="pine"
		if climate>0.:
			if n.length()<.87 and rng.randf()<.45:k="birch"
		else:
			if n.length()<.89:
				var patch=sin(.061*p.x+.108*p.y)+cos(.068*p.x-.097*p.y)
				k="cherry" if patch>.46 else ("oak" if patch>-.66 else "pine")
			if n.length()<.34 and rng.randf()<.3:k="zelkova"
		_tree(groups,p,k,rng.randf_range(.66,1.21),rng.randf()*TAU,rng)
	for group in groups:_submit(self,groups[group],false)

# Cluster weathered fragments at trail shoulders. Blue is a hard exclusion,
# red is a distance field. The short grass and every stone share the same grid.
func _outcrops():
	var rng=RandomNumberGenerator.new()
	rng.seed=stem_seed ^ 78113
	var groups={}
	for i in int(bounds.get_area()/13.):
		var anchor=bounds.position+Vector2(rng.randf(),rng.randf())*bounds.size
		if not bounds.grow(-3.).has_point(anchor):continue
		var m=_reserve_cell(anchor)
		if m.g<.5 or m.b>.5 or m.r>.35:continue
		var roll=sin(.21*anchor.x+.39*anchor.y)+.65*cos(.5*anchor.y-.16*anchor.x)
		if roll<-.25:continue
		var axis=rng.randf()*TAU
		var primary=2+i%3
		for j in rng.randi_range(2,5):
			var p=anchor+Vector2.from_angle(axis+.48*rng.randf_range(-1.,1.))*j*.54
			var cell=_reserve_cell(p)
			if cell.b>.5 or cell.r>.39:continue
			var grad=_slope(p)
			if grad.length()>.91:continue
			var size=rng.randf_range(.62,1.05) if j==0 else rng.randf_range(.28,.65)
			var k=STONE[primary if j==0 else rng.randi_range(0,1)]
			if climate>.35 and j==2 and roll>.39 and grad.length()<.58 and i%3==0:
				k="berry"
				size=rng.randf_range(.64,.99)
			var key=k if k=="berry" else k+"_"+str(rng.randi_range(0,2))
			var block=Vector2i((p/38.).floor())
			var normal=Vector3(-grad.x,1.,-grad.y).normalized()
			if k=="berry":normal=Vector3.UP
			var tilt=Basis(Quaternion(Vector3.UP,normal))*Basis(Vector3.UP,axis+rng.randf()*.93)
			# Test both the anchor and each fragment after the random draws
			# to keep unrelated outcrops in exactly their earlier positions.
			if maxf(m.a,cell.a)>.60 or (k!="berry" and not clearance.keep(p)):continue
			if k!="berry":
				size=_scale_at(key,p,size,false)
				if size<=0.:continue
			if not groups.has(block):groups[block]={}
			var group=groups[block]
			if not group.has(key):group[key]=[]
			var h=ground.height(p.x,p.y)-size*(.04 if k=="berry" else .069)
			group[key].append(Transform3D(tilt.scaled(Vector3.ONE*size),Vector3(p.x,h,p.y)))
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

func _meadow(id:Vector2i):
	var batch=Node3D.new()
	add_child(batch)
	var tables={}
	var rng=RandomNumberGenerator.new()
	rng.seed=hash(Vector3i(id.x,id.y,stem_seed))
	lower_counts[id]={}
	for i in 495:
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
		var key="%s_%d_%d"%[species,1 if species=="grass" else 0,variant]
		var y=ground.height(p.x,p.y)
		var rot=1.4+.42*sweep+.63*f
		if species=="clubmat":
			var normal=Vector3(-slope.x,1.,-slope.y).normalized()
			var basis=Basis(Quaternion(Vector3.UP,normal))*Basis(Vector3.UP,rot)
			if not tables.has(key):tables[key]=[]
			tables[key].append(Transform3D(basis.scaled(Vector3.ONE*scale_amount),Vector3(p.x,y-.005,p.y)))
		else:
			_add(tables,key,p,y-.035-.06*slope.length(),scale_amount,rot)
		lower_counts[id][species]=lower_counts[id].get(species,0)+1
		counts[species]=counts.get(species,0)+1
	var removed = clearance.meadow(tables,{})
	for kind in removed:
		lower_counts[id][kind]-=removed[kind]
		counts[kind]-=removed[kind]
	if get_tree().has_method(&"survey_meadow"):
		get_tree().survey_meadow(tables)
	else:
		_submit(batch,tables,true)
	return batch

func _stream_tiles(point: Vector2):
	var center := StreamGrid.center(point, last)
	if center == last:
		return
	last = center
	for id in tiles.keys():
		var edge: Vector2i = (id - center).abs()
		if maxi(edge.x, edge.y) <= 2:
			continue
		for kind in lower_counts[id]:
			counts[kind] -= lower_counts[id][kind]
		lower_counts.erase(id)
		tiles[id].free()
		tiles.erase(id)
	for z in range(-2, 3):
		for x in range(-2, 3):
			var id := center + Vector2i(x, z)
			if not tiles.has(id):
				tiles[id] = _meadow(id)

func _process(_delta):
	if not built:
		return
	var actor: Vector3 = stage.player.global_position
	_stream_tiles(Vector2(actor.x, actor.z))
	for mat in paints.values():
		mat.set_shader_parameter("actor_base", actor)
