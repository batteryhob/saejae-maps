extends RefCounted
# Far ridges are original meshes in world metres. Outside both the playable
# grid (-240, -432) to (234, 294) and the existing 300 m collar beyond it.
# 첩첩산중. Not a row of lone peaks but ridge behind ridge, long and round-shouldered. One end
# of every ridge is drawn forward, so its falling shoulder crosses the rise of the next.
const PAPER=preload("res://art/shared/hanji.png")
const INK=preload("res://art/d/view/ranges.gdshader")
const AXIS=Vector3(-3.,0.,-69.)
# r: radius of the crests. top: height they climb to. wide: depth of the near slope. skew: how
# far the two ends stand before and behind r. All in metres. n: ridges round the circle, 1 is
# a closed ring. long: length of one (rad). along: points on its crest. gap: metres from spur
# to spur. fold: how deep the spurs are cut. crag: how far granite domes break the crest.
# landscape.gd fits the first and last belt to each map, so keep the nearest foot near 685
# and the farthest near 1455. Then every map gets the belts at about this spacing.
const BELTS=[
	{"r":905.,"top":190.,"wide":150.,"skew":42.,"n":10,"long":1.53,"along":128,"gap":84.,"fold":1.,"crag":1.},
	{"r":1050.,"top":236.,"wide":150.,"skew":-44.,"n":9,"long":1.70,"along":128,"gap":104.,"fold":.8,"crag":.5},
	{"r":1200.,"top":288.,"wide":145.,"skew":40.,"n":8,"long":1.92,"along":120,"gap":128.,"fold":.4,"crag":.15},
	{"r":1368.,"top":335.,"wide":96.,"skew":0.,"n":1,"long":TAU,"along":720,"gap":150.,"fold":0.,"crag":0.},
]
# Neighbours cross at about .7 of their height. From a high trail the belts then step up
# one behind another, and from a valley floor they stay close together over the near one.
# Rows across a ridge: 1 the foot on the walkers' side, 0 the crest, -1 the far foot.
const DOWN=[1.,.86,.70,.54,.39,.26,.15,.06,0.,-.12,-.45,-1.]
const CREST=8

func curve(a:float, harmonics:Array)->float:
	var sum=0.
	for h in harmonics:
		sum+=h[0]*sin(a*h[1]+h[2])
	return sum

# The other ridges of the belt whose slopes this crest passes over. x: 1 while the crest stands
# well clear of the slope, 0 where it goes under it, y: height of the other ridge.
# The mist climbs each ridge by its own height, so where two meet they have to agree on it.
# Otherwise the falling end shows as a straight cut, dark on one side and lost on the other.
func passes(ridges:Array,own:Dictionary,a:float,cap:float,radius:float,wide:float)->PackedVector2Array:
	var met=PackedVector2Array()
	for other in ridges:
		if is_same(other,own):continue
		var u:float=.5*angle_difference(other.middle,a)/other.half+.5
		if u<=0. or u>=1.:continue
		var at:float=u*(other.caps.size()-1)
		var i:int=int(at)
		var down:float=(lerpf(other.radii[i],other.radii[i+1],at-i)-radius)/wide
		if down<0.:down/=-.55
		if down>=1.:continue
		var top:float=lerpf(other.caps[i],other.caps[i+1],at-i)
		var clear:float=smoothstep(4.,58.,cap-lerpf(top,-54.,pow(down,.82)))
		if clear<1.:met.append(Vector2(clear,top))
	return met

func massif(root,layer,snow,profile:Callable):
	var belt:Dictionary=BELTS[layer]
	var far:float=belt.r
	var wide:float=belt.wide
	var count:int=belt.n
	var along:int=belt.along
	var gap:float=belt.gap
	var fold:float=belt.fold
	var crag:float=belt.crag
	var ring:bool=count==1
	var rows:int=DOWN.size()
	var rng=RandomNumberGenerator.new()
	rng.seed=341739+layer*293
	var vert=PackedVector3Array()
	var uv=PackedVector2Array() # x: 0 the first belt, 1 the last. y: height within its own ridge.
	var crest=PackedVector2Array() # x: steps across the ridge, 0 on the crest. y: height in 100 m.
	var normals=PackedVector3Array()
	var index=PackedInt32Array()
	var ridges=[]
	for k in count:
		var middle:float=TAU*(float(k)+rng.randf_range(-.24,.24))/float(count)
		var half:float=.5*belt.long*(1. if ring else rng.randf_range(.86,1.16))
		var summit:float=rng.randf_range(.34,.66)
		var high:float=belt.top*(1. if ring else rng.randf_range(.86,1.13))
		var skew:float=belt.skew*rng.randf_range(.8,1.15)
		var rake:float=rng.randf_range(.25,.75)*(1. if rng.randf()<.5 else -1.)
		var ph:Array[float]=[]
		for i in 9:ph.append(rng.randf()*TAU)
		var caps=PackedFloat32Array()
		var radii=PackedFloat32Array()
		for i in along:
			var u:float=float(i)/float(along if ring else along-1)
			var a:float=middle+half*(2.*u-1.)
			var cap:float
			var radius:float
			if ring:
				# Whole turns, or half turns under absf, so the ring closes. Folded waves
				# give it summits where a plain sine would only make it a round hill.
				var swell:float=curve(a,[[.055,5.,ph[0]],[.040,8.,ph[1]],[.018,29.,ph[2]],[.008,53.,ph[3]]])
				var summits:float=.11*(.64-absf(sin(6.5*a+ph[4])))+.05*(.64-absf(sin(11.*a+ph[7])))
				cap=high*(1.+swell+summits)
				radius=far+curve(a,[[22.,4.,ph[5]],[12.,9.,ph[6]]])
			else:
				# A whale's back: round on top, one long shoulder, both ends down in the mist.
				var x:float=(summit-u)/summit if u<summit else (u-summit)/(1.-summit)
				var bulk:float=1.-pow(clampf((sqrt(x*x+.014)-.1183)/.8887,0.,1.),1.2)
				var wave:float=curve(u*TAU,[[.055,2.3,ph[0]],[.040,4.3,ph[1]],[.022,8.9,ph[2]],[.010,17.3,ph[3]]])
				var dome:float=.080*(absf(sin(PI*8.3*u+ph[4]))-.64)+.032*(absf(sin(PI*19.1*u+ph[5]))-.64)
				cap=high*(bulk+(wave+crag*dome)*smoothstep(0.,.34,bulk))
				radius=far+skew*(2.*u-1.)+curve(u*TAU,[[11.,1.3,ph[6]],[5.,3.7,ph[7]]])
			# Scaled here, not when the rows are laid: passes() has to compare the crests as they stand.
			if profile.is_valid():
				cap*=profile.call(layer,Vector3(sin(a),0.,cos(a))*radius)
			caps.append(cap)
			radii.append(radius)
		ridges.append({"middle":middle,"half":half,"rake":rake,"ph":ph,"caps":caps,"radii":radii})
	for ridge in ridges:
		var first:int=vert.size()
		var ph:Array[float]=ridge.ph
		var rake:float=ridge.rake
		for i in along:
			var a:float=ridge.middle+ridge.half*(2.*float(i)/float(along if ring else along-1)-1.)
			var cap:float=ridge.caps[i]
			var radius:float=ridge.radii[i]
			var met:=passes(ridges,ridge,a,cap,radius,wide)
			var way=Vector3(sin(a),0.,cos(a))
			var s:float=a*far
			for j in rows:
				var v:float=DOWN[j]
				var t:float=absf(v)
				# Round spurs with a crease between them, running down aslant.
				var spur:float=fold*(absf(sin(PI*(s+rake*wide*t)/gap+ph[8]+.6*sin(s*.0093+ph[3])))-.62)
				var dist:float=radius-v*wide*(1. if v>0. else .55)-signf(v)*spur*26.*sqrt(t)*(1.-.35*t)
				var y:float=-54. if t>=1. else lerpf(cap,-54.,pow(t,.82))+spur*22.*sin(PI*minf(1.,1.12*t))
				vert.append(AXIS+way*dist+Vector3.UP*y)
				var up:float=(y-46.)/maxf(60.,cap-46.)
				for slope in met:up=lerpf((y-46.)/maxf(60.,slope.y-46.),up,slope.x)
				uv.append(Vector2(clampf((radius-880.)/500.,0.,1.),clampf(up,0.,1.)))
				crest.append(Vector2(v,y*.01))
		for i in along:
			var before:int=(i+along-1)%along if ring else maxi(0,i-1)
			var after:int=(i+1)%along if ring else mini(along-1,i+1)
			for j in rows:
				# The crest itself takes the light of the near slope, not of the sky above it.
				var above:int=j if j==CREST else mini(rows-1,j+1)
				var right:Vector3=vert[first+after*rows+j]-vert[first+before*rows+j]
				var up:Vector3=vert[first+i*rows+above]-vert[first+i*rows+maxi(0,j-1)]
				normals.append(up.cross(right).normalized())
				if j>0 and (ring or i<along-1):
					var q:int=first+i*rows+j
					var p:int=first+after*rows+j
					index.append_array([q-1,p-1,q,q,p-1,p])
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vert
	arrays[Mesh.ARRAY_INDEX]=index
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_TEX_UV2]=crest
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat=ShaderMaterial.new()
	mat.shader=INK
	mat.set_shader_parameter("paper",PAPER)
	mat.set_shader_parameter("snow",snow)
	var shape=MeshInstance3D.new()
	shape.mesh=mesh
	shape.material_override=mat
	shape.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shape.name="Crags"+str(layer+1)
	root.add_child(shape)

func build(parent,snow:=false,profile:=Callable()):
	var peak=Node3D.new()
	peak.name="DistantSpurs"
	parent.add_child(peak)
	for i in BELTS.size():massif(peak,i,snow,profile)
