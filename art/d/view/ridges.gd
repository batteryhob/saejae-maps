extends RefCounted
# Far ridges are original meshes in world metres. Outside both the playable
# grid (-240, -432) to (234, 294) and the existing 300 m collar beyond it.
const PAPER=preload("res://art/shared/hanji.png")
const INK=preload("res://art/d/view/ranges.gdshader")
const N=896
const ROWS=17
const AXIS=Vector3(-3.,0.,-69.)

func curve(a:float, harmonics:Array)->float:
	var sum=0.
	for h in harmonics:
		sum+=h[0]*sin(a*h[1]+h[2])
	return sum

func massif(root,season,layer):
	var rng=RandomNumberGenerator.new()
	rng.seed=341739+layer*293
	var noise=FastNoiseLite.new()
	noise.seed=601+layer*424
	noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency=.021
	noise.fractal_octaves=3
	var peaks=[]
	var m=[29,41,33][layer]
	for k in m:
		peaks.append([TAU*(k+rng.randf_range(-.37,.37))/m,rng.randf_range(.032,.077),rng.randf_range(.57,1.08),rng.randf_range(-.56,.54)])
	# An open saddle down the river. Offset the summit and the counter-slope.
	if layer==1:
		peaks.append([-.363,.048,1.28,.29])
		peaks.append([-.298,.044,1.19,-.12])
		peaks.append([.178,.072,1.13,-.29])
	var vert=PackedVector3Array()
	var uv=PackedVector2Array()
	var index=PackedInt32Array()
	vert.resize(N*ROWS)
	uv.resize(N*ROWS)
	var r0=[803.,1034.,1368.][layer]
	var relief=[72.,114.,106.][layer]
	var base=[85.,132.,204.][layer]
	for i in N:
		var a=TAU*float(i)/N
		var b=a+layer*2.704
		var along=Vector3(sin(a),0,cos(a))
		var lobe=curve(b,[[.19,7.,.38],[.13,13.,1.4],[.056,23.,-2.2],[.071,39.,1.14]])
		var fold=curve(b,[[42.,4.,.7],[29.,7.,1.12],[13.,23.,3.1],[9.,53.,-.57]])
		var flank=curve(b,[[.36,17.,-.2],[.29,31.,.55],[.23,63.,1.65],[.15,136.,-.28]])
		var scalp=0.
		for peak in peaks:
			var u=wrapf(a-peak[0],-PI,PI)
			if abs(u)>.30:continue
			var w=peak[1]*(1.+peak[3]*sign(u))
			var ss=abs(u)/(w+.0001)
			scalp=maxf(scalp,peak[2]*max(0.,1.0-(sqrt(.021+ss*ss)-.145)*.65))
		var cap=base+relief*(lobe+scalp)+flank*19.0
		if layer==2:cap+=26.*cos(4.*a+1.6)+16.*sin(13.*a-.14)
		var radius=r0+fold
		for j in ROWS:
			# Fore slopes are narrow, deep flutes and buttresses, not a skyline strip.
			var v=(float(j)-11.)/11.
			var dist=radius+v*(158.+layer*21.+37.*flank)
			var origin=along*dist
			var t=abs(v)
			var irregularity=noise.get_noise_2d(origin.x,origin.z)
			var foot=8.+10.*flank
			var y=lerpf(cap,foot,min(1.,pow(t,.83)))+irregularity*(12.+.43*relief*t)+31.*flank*t
			if j==0 or j==ROWS-1:y=-54.
			if j==ROWS-2:y*=.51
			var k=i*ROWS+j
			vert[k]=AXIS+origin+Vector3.UP*y
			uv[k]=Vector2(float(layer),maxf(0.,y-46.)/maxf(50.,cap-46.))
			if j>0:
				var p=((i+1)%N)*ROWS+j
				index.append_array([k-1,p-1,k,k,p-1,p])
	var normals=PackedVector3Array()
	normals.resize(vert.size())
	for i in N:
		for j in ROWS:
			var k=i*ROWS+j
			var right=vert[((i+1)%N)*ROWS+j]-vert[((i+N-1)%N)*ROWS+j]
			var up=vert[i*ROWS+mini(ROWS-1,j+1)]-vert[i*ROWS+maxi(0,j-1)]
			normals[k]=up.cross(right).normalized()
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vert
	arrays[Mesh.ARRAY_INDEX]=index
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=uv
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat=ShaderMaterial.new()
	mat.shader=INK
	mat.set_shader_parameter("muk",OS.get_environment("D_MUK") not in ["off","palette"])
	mat.set_shader_parameter("sumuk",float(OS.get_environment("D_MUK")=="bold"))
	mat.set_shader_parameter("paper",PAPER)
	mat.set_shader_parameter("snow",season=="winter")
	var shape=MeshInstance3D.new()
	shape.mesh=mesh
	shape.material_override=mat
	shape.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shape.name="Crags"+str(layer+1)
	root.add_child(shape)

func build(parent,season):
	var peak=Node3D.new()
	peak.name="DistantSpurs"
	parent.add_child(peak)
	for i in 3:massif(peak,season,i)
