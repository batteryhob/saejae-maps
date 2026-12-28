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
				# The old elm was on d_s5's new bed. Try the nearest dry arc.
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
	# Refill opened slopes with the local pine/oak/cherry community. The
	# riparian ribbon retains willow only on banks tall enough to stay dry.
	_survey(land)
	for z in range(-425,290,7):
		for x in range(-235,230,7):
			var q := Vector2(x+rng.randf_range(-3.,3.),z+rng.randf_range(-3.,3.))
			var px := Vector2i((q-Field.RECT.position).floor())
			if not low[px.y*474+px.x] or land.normal(q.x,q.y).y<.82:continue
			var h:float = ground.height(q.x,q.y)
			var shore:float = land.water.at(q.x,q.y).get("shore",INF)
			var kind:String
			var fill:=sin(q.x*.072+q.y*.093)+.66*cos(q.y*.20-q.x*.06)
			if shore<6.:
				kind="willow" if rng.randf()<.52 else "birch"
			elif fill<-.65:continue
			elif h>85. or fill>1.0:kind="pine"
			else:kind=["oak","hornbeam","deciduous","pine"][rng.randi_range(0,3)]
			var trial := [kind,q.x,q.y,rng.randf_range(.60,.97),rng.randf()*TAU,rng.randi_range(0,2)]
			if _admit(trial,q,true):planted+=1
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

func _admit(row: Array, p: Vector2, seedling:=false) -> bool:
	var tree: bool = not row[0] in Field.STONES
	var old := Vector2(row[1],row[2])
	var key := Vector2i((p/4.).floor())
	var shifted := p != old
	var group: Dictionary = stems if tree else occupied
	if shifted or seedling:
		for x in range(key.x-1,key.x+2):
			for z in range(key.y-1,key.y+2):
				for local: Vector2 in group.get(Vector2i(x,z),[]):
					if p.distance_squared_to(local)<(3.2*3.2 if tree else .85*.85):return false
	var copy := row.duplicate()
	copy[1]=p.x
	copy[2]=p.y
	var form: Array=[] if seedling else field.silhouettes.get(old,[]).duplicate()
	var variant:=int(row[5] if form.is_empty() else form[2])
	var model: String=field.stand(copy)+"_0_"+str(variant) if tree else row[0]+"_"+str(variant)
	if not catalog.has(model):
		catalog[model]=field.resource(model)
	var scale_value: float=siting.allow(catalog[model],p,row[3],tree)
	if scale_value<=0.:return false
	copy[3]=scale_value
	var tile:="%d,%d"%[floori(p.x/Field.TILE),floori(p.y/Field.TILE)]
	if not ledger.has(tile):ledger[tile]=[]
	ledger[tile].append(copy)
	if not form.is_empty():
		form[0]=p.x
		form[1]=p.y
		forms.append(form)
	if shifted:moved+=1
	if tree:
		if not stems.has(key):stems[key]=[]
		stems[key].append(p)
	if not occupied.has(key):occupied[key]=[]
	occupied[key].append(p)
	return true

func _save(name: String, data: PackedByteArray):
	FileAccess.open(output+"/"+name+".bin",FileAccess.WRITE).store_buffer(data)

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
	_save("shore",samples.to_byte_array())
	print("D BANK ",samples.size()/5)
