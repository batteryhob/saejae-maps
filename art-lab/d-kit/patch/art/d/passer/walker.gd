extends "res://src/player/pose.gd"
# Original short travelling coat over a pleated blue robe.
# The arm/leg solution, physical contacts and stance are still the game's.
const COLOR_SHADER=preload("res://art/d/passer/cloth.gdshader")
const PAPER=preload("res://art/hanji.png")
const NAVY=Color("11396d")
const INDIGO=Color("155993")
const DARK=Color("172744")
const HEM=Color("167091")
const SILK=Color("ece0b9")
const TWINE=Color("ab5f29")
const CORAL=Color("eb371c")
const LACQUER=Color("422438")
const GOLD=Color("edb750")
const INK=Color("201827")
const FACE=Color("eaa371")
const STRAW=Color("b58442")
const BOOT=Color("302131")
const SHAFT=Vector3(.548,.836,-.04)
const AX=Vector3(-.032,-.122,.18)
var _costume=ShaderMaterial.new()
var _brush:SurfaceTool
var _headwear:MeshInstance3D
var _grip_hilt:MeshInstance3D
var _show=true

func _ready():
	super._ready()
	if OS.get_environment("D_TRAVELLER")=="off":
		_show=false
		return
	_costume.shader=COLOR_SHADER
	_costume.set_shader_parameter("paper",PAPER)
	_nose.visible=false
	bodice()
	skirt()
	portrait()
	parasol()
	sleeves()
	steel()
	print("D ART / original traveller")

func _process(delta:float) -> void:
	super._process(delta)
	if not _show:return
	var climb=_weld[0]>.37
	_headwear.visible=not climb
	_grip_hilt.visible=not _blade.visible
	var speed=clampf(_player.velocity.length()/6.,0.,1.)
	_costume.set_shader_parameter("running",speed if not climb else .0)
	_costume.set_shader_parameter("gait",_phase*TAU)
	_costume.set_shader_parameter("tucked",maxf(_weld[0],.84 if _state=="dodge" else .0))

func start_mesh():
	_brush=SurfaceTool.new()
	_brush.begin(Mesh.PRIMITIVE_TRIANGLES)

func store_mesh(part:MeshInstance3D):
	_brush.index()
	part.mesh=_brush.commit()
	part.material_override=_costume
	part.extra_cull_margin=.9

func extra(parent:Node3D)->MeshInstance3D:
	var part=MeshInstance3D.new()
	parent.add_child(part)
	return part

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

# y, lateral radius, front-back radius, colour, lateral centre, back centre, flute, motion 
func ring(r,angle):
	var f=r[6] if r.size()>6 else 0.
	var rad=1.+f*(sin(angle*9.0+.12)+sin(angle*5.+.97)*.52)
	var x=r[4] if r.size()>4 else 0.
	var z=r[5] if r.size()>5 else 0.
	var y=r[0]
	if r.size()>7:
		y+=r[7]*(.048+.052*sin(angle*3.0+.72)+.031*sin(angle*7.)+.083*maxf(0.,-cos(angle)))
	return Vector3(x+rad*r[1]*sin(angle),y,z+rad*r[2]*cos(angle))

func spin(rings:Array,n=16,sweep=TAU,offset=.0):
	for j in range(1,rings.size()):
		var low=rings[j-1];var high=rings[j]
		for i in n:
			var a=offset+sweep*float(i)/n
			var b=offset+sweep*float(i+1)/n
			var lighter=1.+.037*sin(21.*a+1.1)+.03*cos(7.*a)
			var col=low[3]*lighter
			var aux=high[3]*lighter
			quad(ring(low,a),ring(low,b),ring(high,b),ring(high,a),col,1. if low.size()>7 else 0.,low[7] if low.size()>7 else .0,high[7] if high.size()>7 else .0,aux)

func reed(a:Vector3,b:Vector3,r0:float,r1:float,col:Color,n=8):
	var t=(b-a).normalized()
	var right=t.cross(Vector3.UP if abs(t.y)<.8 else Vector3.FORWARD).normalized()
	var up=t.cross(right)
	for i in n:
		var u=TAU*i/n
		var v=TAU*(i+1)/n
		var a0=right*cos(u)+up*sin(u)
		var b0=right*cos(v)+up*sin(v)
		quad(a+a0*r0,a+b0*r0,b+b0*r1,b+a0*r1,col)
		face(b,b+a0*r1,b+b0*r1,col)

func shape(p:Vector3,size:Vector3,c:Color,n=10):
	var rr=[]
	for i in 7:
		var t=-PI*.5+PI*i/6.
		rr.append([p.y+size.y*sin(t),size.x*cos(t),size.z*cos(t),c,p.x,p.z])
	spin(rr,n)

func bodice():
	start_mesh()
	spin([[-.239,.149,.106,DARK],[-.142,.17,.114,NAVY],[-.079,.176,.119,NAVY],[.02,.191,.126,INDIGO],[.113,.216,.12,INDIGO],[.179,.191,.099,INDIGO],[.212,.101,.085,HEM],[.224,.074,.059,DARK]],24)
	spin([[.168,.068,.067,DARK],[.295,.062,.054,FACE]],16)
	spin([[.181,.118,.100,DARK],[.212,.114,.092,SILK],[.238,.09,.078,SILK]],18)
	# Overlapping bands cross the chest. A narrow, undyed collar lies above.
	quad(Vector3(-.132,.188,-.094),Vector3(-.1,.22,-.098),Vector3(.125,-.075,-.121),Vector3(.074,-.105,-.121),HEM)
	quad(Vector3(-.122,-.096,-.128),Vector3(-.067,-.12,-.134),Vector3(.128,.182,-.104),Vector3(.091,.204,-.099),INDIGO)
	for row in [[-.174,.177,.125,LACQUER],[-.150,.179,.124,TWINE],[-.111,.176,.122,LACQUER]]:
		spin([row,[row[0]+.031,row[1],row[2],row[3]]],24)
	spin([[-.115,.183,.131,GOLD],[-.104,.183,.131,GOLD]],24)
	spin([[-.15,.184,.131,CORAL],[-.132,.184,.131,CORAL]],24)
	shape(Vector3(.083,-.13,.124),Vector3(.036,.039,.022),GOLD)
	shape(Vector3(.083,-.13,.148),Vector3(.018,.021,.009),Color("2da39b"))
	var join=Vector3(.104,-.141,.135)
	reed(join,join+Vector3(.034,-.088,.024),.007,.008,CORAL)
	shape(join+Vector3(.035,-.092,.024),Vector3(.022,.022,.021),GOLD)
	reed(join+Vector3(.034,-.101,.027),join+Vector3(.054,-.212,.073),.008,.023,CORAL)
	# A dark lacquered sheath and brass ferrules. Keep the handle only when stowed.
	reed(AX-.617*SHAFT,AX+.426*SHAFT,.023,.032,LACQUER,10)
	for h in [-.617,-.579,-.252,-.015,.034,.113,.344,.404]:
		reed(AX+h*SHAFT,AX+(h+.018)*SHAFT,.034,.033,GOLD,10)
	for t in range(7):
		var point=AX+SHAFT*(t*.041+.083)
		reed(point,point+.009*SHAFT,.033,.034,TWINE,10)
	reed(AX-.63*SHAFT,AX-.6*SHAFT,.011,.029,GOLD)
	store_mesh(_torso)
	start_mesh()
	hilt(AX+SHAFT*.435,SHAFT)
	_grip_hilt=extra(_torso)
	store_mesh(_grip_hilt)

func hilt(a,b):
	reed(a-b*.023,a,.076,.069,GOLD)
	reed(a,a+b*.224,.024,.021,INK)
	for i in 6:
		reed(a+b*(i*.036+.014),a+b*(i*.036+.025),.025,.024,TWINE if i%2 else GOLD)
	reed(a+b*.205,a+b*.23,.03,.027,GOLD)

func skirt():
	start_mesh()
	# Front slit and wider back are traversable with a full stride.
	spin([[-.545,.319,.272,DARK,.0,.061,.115,.96],[-.402,.263,.237,INDIGO,0.,.042,.085,.48],[-.045,.18,.124,NAVY,.0,.018,.017,.05],[.158,.157,.109,INK,0.,.0,.0,.0]],32)
	spin([[-.590,.348,.299,NAVY,.0,.065,.114,1.],[-.578,.348,.299,HEM,.0,.065,.114,.98],[-.565,.344,.295,INDIGO,.0,.063,.112,.95],[-.505,.309,.271,INDIGO,.0,.056,.104,.68],[-.341,.267,.23,INDIGO,.0,.033,.082,.39],[-.109,.209,.154,NAVY,.0,.011,.078,.115],[.042,.184,.135,NAVY,.0,.0,.048,.03],[.154,.152,.113,DARK,.0,.0,.0,.0]],52,5.963,-2.974)
	store_mesh(_hips)

func portrait():
	start_mesh()
	spin([[-.125,.017,.035,FACE,0.,-.044],[-.098,.070,.075,FACE,0.,-.037],[-.035,.101,.102,FACE,0.,-.018],[.053,.109,.106,FACE,0.,-.011],[.118,.085,.074,FACE],[.132,0.,0.,FACE]],16)
	# Black hair gathered into a small topknot.
	shape(Vector3(0.,.045,.046),Vector3(.128,.13,.114),INK,18)
	shape(Vector3(0.,.182,.056),Vector3(.068,.073,.064),INK,14)
	spin([[.128,.074,.065,INK,.0,.057],[.147,.071,.061,CORAL,.0,.054]],14)
	for dir in [-1,1]:
		shape(Vector3(dir*.102,-.017,.003),Vector3(.02,.035,.02),FACE)
		reed(Vector3(dir*.081,.07,-.071),Vector3(dir*.114,-.106,-.014),.039,.003,INK)
		shape(Vector3(dir*.042,-.011,-.11),Vector3(.024,.009,.006),Color("3c2829"),8)
		reed(Vector3(dir*.07,.016,-.102),Vector3(dir*.025,.011,-.121),.005,.006,INK)
		reed(Vector3(dir*.095,-.014,-.028),Vector3(dir*.023,-.134,-.076),.005,.004,INK)
	shape(Vector3(0.,-.041,-.118),Vector3(.014,.019,.014),FACE)
	shape(Vector3(0.,-.077,-.11),Vector3(.022,.005,.006),Color("aa5245"))
	reed(Vector3(0.,.021,.124),Vector3(0.,-.134,.153),.064,.04,INK)
	spin([[-.107,.11,.094,LACQUER,0.,.077],[-.075,.114,.094,CORAL,0.,.077]])
	# Two ribbons tied at the nape, sculpted to be legible from the playing camera.
	for m in 2:
		var phase=m*.76
		for i in 18:
			var u=i/18.;var v=(i+1)/18.
			var a=tail(u,m);var b=tail(v,m)
			var da=Vector3(.002,.021+.004*sin(u*8.+phase),.013*cos(phase+u*5.))*(1.-.53*u*u)
			var db=Vector3(.002,.021+.004*sin(v*8.+phase),.013*cos(phase+v*5.))*(1.-.53*v*v)
			quad(a-da,a+da,b+db,b-db,(CORAL if m==0 else Color("c31a16"))*(.84+.24*sin(u*11.+phase)),2.+.53*m,u,v)
	store_mesh(_head)

func tail(t:float,n:int)->Vector3:
	return Vector3(-(.74-.165*n)*t,-.08-t*(.17+.16*n)+sin(t*8.+n*1.43)*.048*t,.162+(.19+.042*n)*t)

func parasol():
	start_mesh()
	# Woven bamboo hat. Narrow red tie, warm rim and alternating split canes.
	spin([[.032,.424,.412,Color("603823")],[.04,.427,.416,GOLD],[.052,.417,.404,STRAW],[.098,.28,.266,STRAW],[.137,.179,.172,TWINE],[.212,.102,.098,STRAW],[.266,.057,.052,TWINE],[.267,.0,.0,GOLD]],48)
	spin([[.031,.422,.409,Color("512e2b")],[.08,.16,.149,TWINE],[.11,.07,.07,INK]],36)
	for i in 28:
		var a=TAU*i/28.
		var line=Vector3(sin(a),0,cos(a)*.968)
		var c=Color("d6b368") if i%3 else Color("ad7434")
		reed(line*.408+Vector3.UP*.059,line*.178+Vector3.UP*.143,.0057,.0044,c,4)
		if i%2==1:reed(line*.173+Vector3.UP*.15,line*.052+Vector3.UP*.25,.0047,.0042,c,4)
	spin([[.142,.178,.174,LACQUER],[.16,.166,.155,Color("653024")]],32)
	reed(Vector3.UP*.264,Vector3.UP*.275,.051,.041,LACQUER,16)
	_headwear=extra(_head)
	store_mesh(_headwear)

func sleeves():
	for i in 4:
		if i<2:
			start_mesh()
			spin([[-.225,0.,0.,NAVY],[-.191,.094,.093,INDIGO],[-.087,.122,.115,INDIGO],[.06,.112,.11,INDIGO],[.152,.107,.099,NAVY],[.21,.06,.060,NAVY]],12)
			store_mesh(_uppers[i])
			start_mesh()
			spin([[-.218,.060,.06,INDIGO],[-.128,.122,.123,INDIGO],[-.036,.123,.123,INDIGO],[.037,.117,.123,NAVY],[.042,.116,.122,HEM],[.064,.111,.115,HEM],[.073,.1,.097,SILK],[.078,.065,.061,SILK],[.081,.059,.059,LACQUER],[.143,.053,.054,BOOT],[.151,.054,.053,GOLD],[.16,.052,.054,LACQUER],[.188,.047,.048,FACE]],14)
			store_mesh(_lowers[i])
			start_mesh()
			shape(Vector3(.0,-.021,.0),Vector3(.043,.069,.049),FACE)
			shape(Vector3(-.031*_side(i),-.005,-.033),Vector3(.022,.035,.023),FACE)
			store_mesh(_tips[i])
		else:
			start_mesh()
			spin([[-.27,.065,.069,DARK],[-.17,.102,.106,DARK],[.075,.094,.095,DARK],[.25,.069,.075,DARK]])
			store_mesh(_uppers[i])
			start_mesh()
			spin([[-.29,.047,.048,DARK],[-.19,.079,.084,DARK],[-.025,.071,.077,DARK],[.006,.076,.081,TWINE],[.021,.071,.08,LACQUER],[.20,.045,.054,BOOT],[.263,.043,.046,BOOT]])
			store_mesh(_lowers[i])
			start_mesh()
			spin([[-.036,.045,.086,INK],[-.023,.065,.126,INK],[.012,.059,.126,BOOT],[.048,.053,.095,BOOT,.0,.018],[.077,.048,.053,BOOT,.0,.054]],12)
			store_mesh(_tips[i])

func steel():
	start_mesh()
	var guard=Vector3(.0,0.,.41)
	hilt(guard,Vector3.BACK)
	quad(guard+Vector3.UP*.025,guard-Vector3.UP*.025,Vector3(.0,-.021,-.45),Vector3(.0,.012,-.445),Color("e2f5ef"))
	face(Vector3(.0,-.021,-.45),Vector3(.0,.0,-.51),Vector3(.0,.012,-.445),SILK)
	store_mesh(_blade)
