extends Node3D
# Rites and training use different silhouettes. The training marker is a
# tightly-bound reed post with two red bands. Existing events drive its tilt.
const Carver=preload("res://art/d/trail/craft.gd")
const BROWN=Color("694535")
const STRAW=Color("d8a957")
const HAY=Color("e1bc6c")
var post:Node3D
var loop:Node3D
var state_name=""
var weave:ShaderMaterial
var actor
func _ready():
	var c=Carver.new()
	var row=get_parent().row
	match row.kind:
		"dummy":
			post=Node3D.new()
			add_child(post)
			actor=get_parent().map.player
			weave=c.paint
			bundle(c)
			ring(c)
		"portal":threshold(c,row.w)
		"npc":
			if row.role=="midboss":scar(c)
	if state_name!="":on_state(state_name)
	if not post:set_process(false)

func _process(_delta):
	if post and actor:weave.set_shader_parameter("actor_base",actor.global_position)

func on_state(value):
	state_name=value
	if post and loop:
		var stunned=value=="stunned"
		post.rotation_degrees=Vector3(14. if stunned else .0,.0,.0)
		loop.visible=stunned

func bundle(c):
	c.reed(Vector3.UP*-.156,Vector3.UP*1.691,.173,.147,BROWN,13)
	for j in 17:
		var a=TAU*j/17.
		var dir=Vector3(cos(a),0,sin(a))
		var low=dir*.287+Vector3.UP*(.415+.059*sin(j*5.7))
		var high=dir*.24+Vector3.UP*(1.721+.063*sin(j*4.62))
		c.reed(low,high,.062,.054,[STRAW,HAY,Color("c68a42")][j%3],6)
		c.reed(high,high+Vector3.UP*.13+.034*dir,.043,.005,[HAY,STRAW][j%2],5)
	for b in [[.255,.067,.202,c.MAROON],[.522,.042,.352,c.NAVY],[.572,.043,.356,STRAW],[.612,.032,.354,BROWN],[.665,.062,.355,c.RED],[1.195,.044,.338,c.MAROON],[1.23,.038,.341,c.NAVY],[1.266,.151,.353,c.CREAM],[1.417,.025,.342,c.NAVY],[1.479,.064,.333,c.RED],[1.58,.024,.314,BROWN],[1.608,.025,.316,c.GOLD]]:
		c.reed(Vector3.UP*b[0],Vector3.UP*(b[0]+b[1]),b[2],b[2]*.992,b[3],21)
	for k in 6:
		var a=TAU*k/6.
		var n=Vector3(sin(a),0,cos(a))
		var h=n.cross(Vector3.UP)
		var center=n*.363+Vector3.UP*1.34
		c.quad(center-h*.125,center+Vector3.UP*.064,center+h*.125,center-Vector3.UP*.064,c.RED)
		var p=n*.335+Vector3.UP*.711
		c.reed(p,p+Vector3.UP*.5-.023*n,.016,.013,BROWN,5)
		c.boulder(p+.024*n,Vector3.ONE*.047,c.GOLD,0.,.16,7,.0)
	for i in 2:
		var s=Vector3(.269,.714+i*.02,.177)
		c.quad(s,s+Vector3(.043,0,.03),s+Vector3(.112-.067*i,-.445,.171),s+Vector3(.055-.065*i,-.468,.154),c.RED if i else c.MAROON,2.,0.,1.)
	c.bake(post,"WovenTarget",112.)

func ring(c):
	for i in 24:
		var a=TAU*i/24.
		var b=TAU*(i+1)/24.
		c.reed(.42*Vector3(cos(a),0,sin(a)),.42*Vector3(cos(b),0,sin(b)),.024,.026,c.GOLD if i%2 else c.CREAM,5)
	for i in 3:
		var a=TAU*i/3.
		c.boulder(.416*Vector3(cos(a),.0,sin(a)),Vector3(.065,.098,.065),c.GOLD,.0,.14,6,3.)
	loop=c.bake(post,"Daze")
	loop.position.y=2.1
	var twirl=create_tween().set_loops()
	twirl.tween_property(loop,"rotation:y",TAU,1.56).from(.0)

func threshold(c,width):
	for signum in [-1,1]:
		var root=Vector3(signum*.5*width,0,0)
		c.boulder(root,Vector3(.369,.38,.38),c.STONE,.73,.77)
		c.reed(root-Vector3.UP*.39,root+Vector3.UP*2.7,.155,.112,BROWN,9)
		for a in [[.194,.392,.177,c.PALM],[.397,.443,.179,c.GOLD],[1.932,2.117,.138,c.RED],[2.125,2.179,.139,c.GOLD],[2.18,2.449,.178,c.PALM],[2.451,2.523,.174,c.RED]]:
			c.reed(root+a[0]*Vector3.UP,root+a[1]*Vector3.UP,a[2],a[2]*.96,a[3],12)
		c.boulder(root+Vector3.UP*2.703,Vector3(.246,.161,.233),c.NAVY,.63,.88,9,.0)
		c.reed(root+Vector3.UP*2.735,root+Vector3.UP*2.98,.104,.0,c.GOLD,8)
		for j in 3:
			var start=root+Vector3(.06*signum,2.095-j*.042,.084+.019*j)
			var end=start+Vector3(.442-.12*j,-.51-.22*j,.128)
			c.quad(start-Vector3.RIGHT*.054,start+Vector3.RIGHT*.054,end+Vector3.RIGHT*.052,end-Vector3.RIGHT*.052,[c.CREAM,c.RED,c.JADE][j],2.,.0,1.)
	c.bake(self,"Waymark",172.)

func scar(c):
	for side in [-1.,1.]:
		var d=Vector3(.86,0,.86*side)
		var t=d.cross(Vector3.UP)*.094
		c.quad(-d-t+Vector3.UP*.043,-d+t+Vector3.UP*.049,d+t+Vector3.UP*.039,d-t+Vector3.UP*.044,c.MAROON)
		for k in [-1.,1.]:
			var q=1.36*d*k
			c.boulder(q,Vector3(.244,.281,.188),c.STONE)
			c.reed(q,q+.79*Vector3.UP,.11,.08,BROWN)
			c.reed(q+.51*Vector3.UP,q+.68*Vector3.UP,.108,.103,c.RED)
			c.reed(q+.684*Vector3.UP,q+.706*Vector3.UP,.123,.119,c.GOLD)
	c.bake(self,"Scar",111.)
