extends SceneTree
## Offline sampling for D. The assembled art/ground host is not loaded during this pass.
const Land = preload("res://src/geo/land.gd")
const Siting = preload("res://art/shared/siting.gd")
const Field = preload("res://art/d/field.gd")
const SITE := "res://art/d/site/"
const OLD_ZELKOVA := Vector2(20.25, -17.75)
var output: String
var field
var siting
var catalog := {}
var ledger := {}
var forms := []
var occupied := {}
var stems := {}
var zelkova := []
var moved := 0
var planted := 0

func _initialize():
	RenderingServer.render_loop_enabled = false
	output = OS.get_cmdline_user_args()[0]
	_run.call_deferred()

func _run():
	change_scene_to_file("res://maps/d.tscn")
	await scene_changed
	var stage = current_scene
	if not stage.snapshot().playable:
		await stage.playable
	var land = Land.of(stage)
	var ground = stage.ground
	if stage.data.bounds != Field.RECT or land.water.falls().size() != 2:
		push_error("Review D mask bounds and waterfalls before baking")
		quit(1)
		return
	var details := {"size":[ground.size.x,ground.size.y], "cell":ground.cell, "tracks":[]}
	for solid:Dictionary in stage.data.solids:
		if solid.id=="d_pine1":details.pines=solid.at
	for floor_data: Dictionary in stage.data.floors:
		if floor_data.kind == "stream" or not floor_data.has("pts"):
			continue
		var track := []
		for pt in ground.trace(floor_data.pts, .2):
			track.append([pt[0], pt[2]])
		details.tracks.append(track)
	_save("terrain", ground.heights.to_byte_array())
	# Reuse the same spring species, model variants and rotations as the draw loop.
	field = Field.new()
	siting = Siting.new(land)
	var source = JSON.parse_string(FileAccess.get_file_as_string(SITE + "ledger.json"))
	var late := []
	var deferred := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 192409
	for tile in source.values():
		for row in tile:
			var p := Vector2(row[1],row[2])
			if p == OLD_ZELKOVA:
				# The old zelkova now sits in the creek and the archived
				# crown exceeds the map API's span. Use the younger
				# 0.81 stand and validate it on the nearest dry arc.
				row=row.duplicate()
				row[3]=.81
				for ring in range(0, 17):
					for step in maxi(1,ring*8):
						var q := p + Vector2.from_angle(step*TAU/maxi(1,ring*8)) * ring
						if _admit(row,q):
							zelkova=[q.x,q.y]
							break
					if not zelkova.is_empty():break
			elif row[0] in Field.STONES:
				late.append(row)
			elif not _admit(row,p):
				deferred.append(row)
	if zelkova.is_empty():
		push_error("No dry and permitted zelkova tree site")
		quit(1)
		return
	for row in late:
		if not _admit(row,Vector2(row[1],row[2])):deferred.append(row)
	# Keep the original groups when possible. A blocked root can seed a suitable
	# site in the same patch. Never sidestep the protected volumes by reseeding.
	for row in deferred:
		var old := Vector2(row[1],row[2])
		var tree: bool = not row[0] in Field.STONES
		var start := rng.randf_range(0.,TAU)
		for trial in 5:
			var shift := Vector2.from_angle(start+trial*2.399963)
			var q := old + shift * (3.4+1.6*trial if tree else 1.8+1.4*trial)
			if not Field.RECT.grow(-1.).has_point(q):continue
			if _admit(row,q):break
	# Sample the actual dry bank before the upland stands. A creek's edge is
	# often too narrow for regular woodland spacing, so work at mask resolution.
	_survey(land)
	var grove_rng := RandomNumberGenerator.new()
	grove_rng.seed = 431210
	_banks(land, grove_rng)
	# Avoid replacing the crowns on safe original sites with a row of saplings.
	# Grow a mixed, irregular understorey around them on suitable ledges.
	_fill(land, grove_rng)
	_debris(grove_rng)
	details.planted=planted
	details.zelkova=zelkova
	details.siting=siting.stats()
	details.moved=moved
	details.ledger=ledger
	details.forms=forms
	print("D LEDGER ",siting.stats(), " moved=", moved," zelkova=", zelkova)
	FileAccess.open(output+"/sites.json",FileAccess.WRITE).store_string(JSON.stringify(details,"",true,true))
	for node in [field.scenery,field.highland,field.water_fx,field.valley,field]:
		node.free()
	var water_renderer = load("res://art/shared/hydro/d_water.gd")
	if water_renderer.bake(land.water, "res://art/shared/hydro/d_water.res") != OK:
		push_error("D water bake failed")
		quit(1)
		return
	quit()

func _banks(land, rng: RandomNumberGenerator):
	var candidates := []
	for i in range(0,shore_samples.size(),5):
		var gap := shore_samples[i+2]
		if gap < 1.15 or gap > 5.85:continue
		var point := Field.RECT.position + Vector2(shore_samples[i]+.5, shore_samples[i+1]+.5)*.5
		if land.normal(point.x,point.y).y<.8192:continue
		candidates.append(point)
	# Deterministic shuffle keeps neighbouring reaches from competing in order.
	for i in range(candidates.size()-1,0,-1):
		var j:=rng.randi_range(0,i)
		var q:Vector2=candidates[j]
		candidates[j]=candidates[i]
		var row:=["willow",q.x,q.y,rng.randf_range(.66,.93),rng.randf()*TAU,rng.randi_range(0,2)]
		if _admit(row,q,true):
			planted+=1

func _fill(land, rng: RandomNumberGenerator):
	var positions := []
	var origin: Vector2 = Field.RECT.position
	for z in int(Field.RECT.size.y):
		for x in int(Field.RECT.size.x):
			var q := origin+Vector2(x+rng.randf(),z+rng.randf())
			if not Field.RECT.grow(-1.).has_point(q) or land.normal(q.x,q.y).y<.8192:continue
			var here:Dictionary = land.at(q.x,q.y)
			if here.edge<=.6 or here.water.get("shore",INF)<=1.0:continue
			positions.append(here.pos)
	for i in range(positions.size()-1,0,-1):
		var j:=rng.randi_range(0,i)
		var sample:Vector3=positions[j]
		positions[j]=positions[i]
		var q:=Vector2(sample.x,sample.z)
		var h:=sample.y
		var fill:=sin(q.x*.072+q.y*.093)+.66*cos(q.y*.20-q.x*.06)
		var stand:=rng.randf()
		var k:String
		if stand<.12:k="hornbeam"
		elif stand<.17:k="zelkova"
		elif stand<.23:k="birch"
		elif stand<.49:k="deciduous" if fill>.12 else "oak"
		elif h>85. or fill>1.0 or stand<.85:k="pine"
		else:k="oak"
		var row:=[k,q.x,q.y,rng.randf_range(.72,1.02),rng.randf()*TAU,rng.randi_range(0,2)]
		if _admit(row,q,true):planted+=1

func _debris(rng: RandomNumberGenerator):
	# Group mixed fragments into streaks on low-plant shelves. Each individual
	# rock must then pass the footprint test at its own position.
	var origin := Vector2i(Field.RECT.position)
	var end := Vector2i(Field.RECT.end)
	for z in range(origin.y+2,end.y-1,6):
		for x in range(origin.x+2,end.x-2,6):
			var q:=Vector2(x+rng.randf_range(-1.,1.),z+rng.randf_range(-1.,1.))
			var cell:=Vector2i(int(q.x-origin.x),int(q.y-origin.y))
			if not low[cell.y*int(Field.RECT.size.x)+cell.x]:continue
			if sin(.22*q.x+.15*q.y)+cos(.075*q.x-.27*q.y)<.66:continue
			var axis:=Vector2.from_angle(rng.randf()*TAU)
			for i in rng.randi_range(2,4):
				var p:=q+axis*i*rng.randf_range(.96,1.33)
				if not Field.RECT.grow(-1.).has_point(p):continue
				var k:String=["shard","slab","gravel","talus"][rng.randi_range(0,3)]
				var scale:=rng.randf_range(.46,.93)
				var row:=[k,p.x,p.y,scale,axis.angle()+rng.randf(),rng.randi_range(0,2)]
				_admit(row,p,true)

# Reserve model & crown together *at the final coordinates*. A move may
# change not only the neighbours but an oak's spring flowering state.
func _admit(row: Array, p: Vector2, seedling:=false) -> bool:
	var tree: bool = not row[0] in Field.STONES
	var old := Vector2(row[1],row[2])
	var key := Vector2i((p/4.).floor())
	var shifted := p != old
	var copy := row.duplicate()
	copy[1]=p.x
	copy[2]=p.y
	var form: Array=[] if seedling else field.silhouettes.get(old,[]).duplicate()
	var variant:=int(row[5] if form.is_empty() else form[2])
	var kind:String=field.stand(copy) if tree else row[0]
	var style:int=(variant+floori(p.x*.73+p.y*.63))%3 if form.is_empty() else int(form[4])
	style=posmod(style,3)
	if tree:
		var nearby:=[]
		var limit:=3.61 if seedling else 9.0
		if kind=="willow":limit=24.
		for x in range(key.x-2,key.x+3):
			for z in range(key.y-2,key.y+3):
				for local in stems.get(Vector2i(x,z),[]):
					var d:=p.distance_squared_to(local[0])
					if d<limit:return false
					if d<=64. and local[1]==kind:nearby.append([d, local[2], local[3]])
		var choice:=_shape(variant,style,nearby,seedling)
		if choice.x<0:return false
		variant=choice.x
		style=choice.y
	elif shifted or seedling:
		for x in range(key.x-1,key.x+2):
			for z in range(key.y-1,key.y+2):
				for local: Vector2 in occupied.get(Vector2i(x,z),[]):
					if p.distance_squared_to(local)<.85*.85:return false
	var model: String=kind+"_0_"+str(variant) if tree else kind+"_"+str(variant)
	if not catalog.has(model):
		catalog[model]=field.resource(model)
	var scale_value: float=siting.allow(catalog[model],p,row[3],tree)
	if scale_value<=0. and seedling and tree:
		# Try the smaller, younger cohort using its real dimensions too.
		scale_value=siting.allow(catalog[model],p,row[3]*.68,true)
	if tree and scale_value>0.:scale_value=siting.tree_scale(model,field.resource,p,scale_value)
	if scale_value<=0.:return false
	copy[3]=scale_value
	var tile:="%d,%d"%[floori(p.x/Field.TILE),floori(p.y/Field.TILE)]
	if not ledger.has(tile):ledger[tile]=[]
	ledger[tile].append(copy)
	if shifted:moved+=1
	if tree:
		if not stems.has(key):stems[key]=[]
		stems[key].append([p,kind,variant,style])
		forms.append([p.x,p.y,variant,row[4] if form.is_empty() else form[3],style])
	if not occupied.has(key):occupied[key]=[]
	occupied[key].append(p)
	return true

func _shape(variant:int, style:int, neighbours:Array, strict:bool) -> Vector2i:
	# Use an unused base model within 8 m before changing crown profiles.
	# Only an archived stand may keep a shared base between 6 m and 8 m.
	for turn in 3:
		var v:=(variant+turn)%3
		var clear:=true
		for other in neighbours:
			if other[1]==v:
				clear=false
				break
		if clear:return Vector2i(v,style)
	if strict:return Vector2i(-1,-1)
	for turn in 3:
		var v:=(variant+turn)%3
		for alt in 3:
			var s:=(style+alt)%3
			var allowed:=true
			for other in neighbours:
				if other[1]==v and (other[0]<=36. or other[2]==s):
					allowed=false
					break
			if allowed:return Vector2i(v,s)
	return Vector2i(-1,-1)

func _save(name: String, data: PackedByteArray):
	FileAccess.open(output+"/"+name+".bin",FileAccess.WRITE).store_buffer(data)

var shore_samples:=PackedFloat32Array()
var low:=PackedByteArray()

func _survey(land):
	# A metre-wide low-vegetation cell must be safe over its full diagonal.
	# Stream shading uses a separate half-metre sample of the actual wet bank.
	var size := Vector2i(Field.RECT.size)
	var allowed := PackedByteArray()
	allowed.resize(size.x * size.y)
	var origin: Vector2=Field.RECT.position
	for z in size.y:
		for x in size.x:
			var centre:=origin+Vector2(x+.5,z+.5)
			if land.bars(centre.x,centre.y,"low",Vector2(.708,.5)).is_empty():
				allowed[z*size.x+x]=1
	low=allowed
	_save("allowed",allowed)
	print("D LOW ",allowed.count(1),"/",allowed.size())
	var samples := PackedFloat32Array()
	var region := {}
	for river in land.water.rivers():
		for id in river.reaches:
			for section in land.water.sections(id):
				var center := Vector2(section.center.x,section.center.z)
				var pad := int(ceil(section.width*.5+10.))
				var lo := Vector2i(((center-origin-Vector2.ONE*pad)/8.).floor())
				var hi := Vector2i(((center-origin+Vector2.ONE*pad)/8.).floor())
				for z in range(lo.y,hi.y+1):
					for x in range(lo.x,hi.x+1):region[Vector2i(x,z)]=true
	for block: Vector2i in region:
		for offset in 256:
			var pixel:=block*16+Vector2i(offset%16,offset>>4)
			var q:=origin+(Vector2(pixel)+Vector2(.5,.5))*.5
			if not Field.RECT.has_point(q):continue
			var w:Dictionary=land.water.at(q.x,q.y)
			if w.is_empty():continue
			samples.append_array(PackedFloat32Array([pixel.x,pixel.y,w.shore,w.dir.x,w.dir.z]))
	shore_samples=samples
	_save("shore",samples.to_byte_array())
	print("D BANK ",samples.size()/5)
