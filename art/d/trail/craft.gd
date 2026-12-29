extends RefCounted
# Small reliefs built into a single coloured mesh per moving part.
const MATERIAL=preload("res://art/d/trail/mineral.gdshader")
const PAPER=preload("res://art/shared/hanji.png")
var _brush:SurfaceTool
var rng=RandomNumberGenerator.new()
var paint=ShaderMaterial.new()
func _init():
	rng.seed=40137
	paint.shader=MATERIAL
	paint.set_shader_parameter("paper",PAPER)
	paint.set_shader_parameter("snow",OS.get_environment("D_SEASON")=="winter")
	start_mesh()
func start_mesh():
	_brush=SurfaceTool.new()
	_brush.begin(Mesh.PRIMITIVE_TRIANGLES)
func bake(parent,label:String,limit=89.):
	var piece=MeshInstance3D.new()
	piece.name=label
	_brush.index()
	piece.mesh=_brush.commit()
	piece.material_override=paint
	piece.visibility_range_end=limit
	piece.visibility_range_end_margin=4.
	piece.extra_cull_margin=.15
	parent.add_child(piece)
	start_mesh()
	return piece
func face(a:Vector3,b:Vector3,c:Vector3,col:Color,style=0.,w=Vector3.ZERO,other=Color(-1,0,0)):
	var normal=(b-a).cross(c-a)
	if normal.length_squared()<.0000000000001:return
	_brush.set_normal(normal.normalized())
	_brush.set_color(col)
	_brush.set_uv2(Vector2(w.x,style))
	_brush.add_vertex(a)
	_brush.set_uv2(Vector2(w.z,style))
	if other.r>=0:_brush.set_color(other)
	_brush.add_vertex(c)
	_brush.set_uv2(Vector2(w.y,style))
	_brush.add_vertex(b)

func quad(a,b,c,d,col,style=0.,wa=.0,wb=.0,secondary=Color(-1,0,0)):
	face(a,b,d,col,style,Vector3(wa,wa,wb),secondary)
	face(b,c,d,col,style,Vector3(wa,wb,wb),secondary)

func boulder(p:Vector3,r:Vector3,dye:Color,turn:float=0.,grain=1.,sides=10,style=1.):
	var last=[]
	var profile=[[.0,-.96],[.81,-.86],[1.,-.24],[.94,.56],[.69,.89],[.0,.95]]
	var v=Vector3.UP
	var shift=Vector3(.112,0.,-.115)*grain
	for row in profile:
		var ring=[]
		for j in sides:
			var a=TAU*(j+.29*grain*rng.randf())/sides+turn
			var x=signf(cos(a))*pow(abs(cos(a)),1.-.38*grain)
			var z=signf(sin(a))*pow(abs(sin(a)),1.-.38*grain)
			var pt=Vector3(x,0,z)*row[0]*(1.+grain*rng.randf_range(-.105,.091))
			pt+=shift*row[1]
			pt.y=row[1]+grain*row[0]*rng.randf_range(-.13,.14)
			ring.append(p+r*pt)
		if last:
			for i in sides:
				var k=(i+1)%sides
				quad(last[k],last[i],ring[i],ring[k],dye*rng.randf_range(.91,1.05),style)
		last=ring
