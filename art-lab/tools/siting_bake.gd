extends SceneTree
## Habitat planning runs once on the current terrain, never while travelling.
const Land = preload("res://src/geo/land.gd")
const Siting = preload("res://art/shared/siting.gd")
const WIND = ["pine","pine","pine","birch"]
const SPRING = ["oak","cherry","pine","zelkova"]
var host
var guard
var trees := []
var stones := []
var roots := {}
var rng := RandomNumberGenerator.new()
var boulders := {}

func _initialize():
	_run.call_deferred()

func _run():
	var args := OS.get_cmdline_user_args()
	if change_scene_to_file("res://maps/" + args[0] + ".tscn") != OK:
		quit(2)
		return
	await scene_changed
	if not current_scene.snapshot().playable:await current_scene.playable
	for tick in 4:await physics_frame
	if not guard or not guard.accepted.tree or not guard.accepted.rock or guard.rejected.has("invalid"):
		push_error("Incomplete siting pass " + args[0])
		quit(3)
		return
	var f := FileAccess.open(args[1],FileAccess.WRITE)
	f.store_string(JSON.stringify({"version":2,"map":args[0],"trees":trees,"stones":stones,"stats":guard.stats()}, "", true, true)+"\n")
	f.close()
	print("SITING ",args[0]," ",JSON.stringify(guard.stats()))
	quit()

func _register(key:String, p:Vector2, size:float, angle:float):
	var cell = Vector2i((p/8.).floor())
	if not roots.has(cell):roots[cell]=[]
	roots[cell].append([p,key.get_slice("_",0),int(key.get_slice("_",2))])
	trees.append([key,p.x,p.y,size,angle])

func _species(p:Vector2, n:float) -> String:
	# Pines on exposed shoulders, light bark and early buds in the hollows.
	if host.climate>0.:
		return "birch" if n<.48 and rng.randf()<.23 else "pine"
	var patch=sin(.061*p.x+.108*p.y)+cos(.068*p.x-.097*p.y)
	if n<.37 and rng.randf()<.26:return "zelkova"
	if n>.53:return "pine"
	return "cherry" if patch>.46 else ("oak" if patch>-.66 else "pine")

func _sapling(p:Vector2,n:float):
	var cell=Vector2i((p/8.).floor())
	var skip={}
	var roll=sin(.082*p.x+.042*p.y)+.79*sin(.112*p.y-.051*p.x)+.33*cos(.227*p.x-.081*p.y)
	var spacing=clampf(3.35-.56*roll,2.85,4.35)
	for dz in range(-1,2):
		for dx in range(-1,2):
			for other in roots.get(cell+Vector2i(dx,dz),[]):
				var d=p.distance_squared_to(other[0])
				if d<spacing*spacing:return
				if d<=64.:skip[other[1]+str(other[2])]=true
	var kind=_species(p,n)
	var alt=SPRING if host.climate==0. else WIND
	var start=rng.randi_range(0,alt.size()-1)
	for trial in range(alt.size()+1):
		var k=kind if not trial else alt[(start+trial-1)%alt.size()]
		var v=rng.randi_range(0,2)
		for j in 3:
			if not skip.has(k+str(v)):break
			v=(v+1)%3
		if skip.has(k+str(v)):continue
		var key=k+"_1_"+str(v)
		var size=rng.randf_range(.78,1.04) if trial==0 else rng.randf_range(.56,.82)
		if k=="zelkova":size=rng.randf_range(.66,.82)
		if trial>=3:size=rng.randf_range(.45,.65)
		var mesh=host._mesh(key)
		var before=guard.checked
		if guard.allow(mesh,p,size,true)>0.:
			size=guard.tree_scale(key,host._mesh,p,size)
			if size<=0.:continue
			_register(key,p,size,rng.randf()*TAU)
			return
		if before==guard.checked:break

func _rocks(p:Vector2,fall:Vector2):
	# A fractured slab with an asymmetric train of smaller fragments.
	var axis=fall.angle()+rng.randf_range(-.91,.91)
	var k=host.STONE[rng.randi_range(2,4)]
	var count=rng.randi_range(3,6)
	for i in count:
		var a=axis+rng.randf_range(-.57,.57)
		var q=p+Vector2.from_angle(a)*i*.54
		if not host.bounds.grow(-1.).has_point(q):continue
		var cell=host._reserve_cell(q)
		if cell.b>.5 or cell.a>.60 or cell.r>.35:continue
		var slot=Vector2i((q/.48).floor())
		if boulders.has(slot):continue
		var kind=k if i==0 else host.STONE[rng.randi_range(0,1)]
		var size=rng.randf_range(.65,1.48) if i==0 else rng.randf_range(.26,.65)
		var key=kind+"_"+str(rng.randi_range(0,2))
		if i==2 and host.climate>.35 and rng.randf()<.33:
			if not guard.land.bars(q.x,q.y,"low",Vector2(.6,.5)).is_empty():continue
			key="berry"
			size=rng.randf_range(.7,1.04)
		elif guard.allow(host._mesh(key),q,size,false)<=0.:continue
		boulders[slot]=true
		stones.append([key,q.x,q.y,size,a])

func plan_sites(layer):
	host=layer
	rng.seed=host.stem_seed
	guard=Siting.new(Land.of(host.stage))
	for row in host.stage.data.solids:
		if row.kind!="pine":continue
		for at in row.at:
			var p=Vector2(at[0],at[2])
			var variant=rng.randi_range(0,2)
			for other in trees:
				if p.distance_to(Vector2(other[1],other[2]))<=8. and int(other[0].get_slice("_",2))==variant:
					variant=(variant+1)%3
			_register("pine_0_"+str(variant),p,row.size.y/8.5,deg_to_rad(at[3])+.73*rng.randf())

	# One jittered proposal per terrain cell, followed by gap filling. An
	# individual failed site never cancels planting on the rest of the slope.
	var land=guard.land
	var cells=[]
	var mineral=[]
	var box:Rect2=host.bounds.grow(-1.6)
	var step:float=host.ground.cell
	for z in int(box.size.y/step):
		for x in int(box.size.x/step):
			var p=box.position+Vector2(x+rng.randf(),z+rng.randf())*step
			var n=land.normal(p.x,p.y)
			if n.y<.643:continue
			var cell=host._reserve_cell(p)
			if cell.a>.60:continue
			if n.y>.81916:cells.append(p)
			if cell.b<.5 and cell.r<.35 and rng.randf()<.33:
				mineral.append(p)
	# Stable random order avoids regular strips beside the path.
	for i in range(cells.size()-1,0,-1):
		var j=rng.randi_range(0,i)
		var p=cells[i]
		cells[i]=cells[j]
		cells[j]=p
	for p in cells:
		var here=land.at(p.x,p.y)
		if here.edge<=.6 or here.area & (Land.KEEP|Land.CLIFF|Land.BRINK):continue
		var n=host._slope(p).length()
		if n<=.98:_sapling(p,n)
	for p in mineral:
		var here=land.at(p.x,p.y)
		if here.edge<.85 or here.area & (Land.KEEP|Land.CLIFF|Land.BRINK):continue
		var n=host._slope(p)
		if n.length()<.94:_rocks(p,n)
