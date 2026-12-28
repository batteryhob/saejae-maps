extends Node3D
# All state comes from the game's prop. No trigger, polling or saved state.
const Carver=preload("res://art/d/trail/craft.gd")
const DOVE=Color("abb3a6")
const FUR=Color("ed7024")
const WHEAT=Color("f7c66f")
var tiers=[]
var glimmer:Node3D
var whisk:Node3D
var decoy:Node3D
var animal:Node3D
var _kind:String
var _state=""
func _ready():
	var c=Carver.new()
	var row=get_parent().row
	_kind=row["kind"]
	match _kind:
		"prayer":votive(c)
		"plinth":stones(c)
		"loot":forage(c,row["item"])
		"fox":little_fox(c)
		"stone":
			c.boulder(Vector3(0,.181,0),Vector3(.302,.19,.29),DOVE,.0,.61,12,.0)
			c.reed(Vector3.UP*.163,Vector3.UP*.192,.315,.312,c.PALM,14)
			c.reed(Vector3.UP*.192,Vector3.UP*.202,.313,.31,c.GOLD,14)
			c.bake(self,"Offering")
	if _state!="":on_state(_state)

func on_state(value:String):
	_state=value
	match _kind:
		"plinth":
			for i in tiers.size():tiers[i].visible=i<int(value)
		"loot":visible=value=="there"
		"fox":
			decoy.visible=value=="hidden"
			animal.visible=value=="found"
		"stone":visible=value!="stacked"

func votive(c):
	var center=Vector3(0,0,-1.)
	c.boulder(Vector3(0,-.013,0),Vector3(.58,.095,.46),c.MOSS,.6,.85)
	c.boulder(center+Vector3.UP*.092,Vector3(.525,.165,.36),c.NAVY,.16,.68)
	c.boulder(center+Vector3.UP*.216,Vector3(.427,.106,.313),DOVE,.23,.74)
	c.boulder(center+Vector3.UP*.664,Vector3(.316,.47,.165),c.MOSS,.15,.4,14,.0)
	c.boulder(center+Vector3.UP*1.093,Vector3(.379,.102,.218),c.NAVY,.5,.61)
	c.boulder(center+Vector3.UP*1.162,Vector3(.437,.115,.259),c.STONE,.3,.73)
	c.boulder(center+Vector3.UP*1.239,Vector3(.251,.115,.191),DOVE,.4,.65)
	c.reed(center+Vector3.UP*1.313,center+Vector3.UP*1.475,.09,.0,c.GOLD)
	for d in [-1,1]:
		var edge=center+Vector3(d*.241,.334,.117)
		c.reed(edge,edge+Vector3.UP*.677,.031,.034,c.PALM)
		c.reed(edge+Vector3.UP*.523,edge+Vector3.UP*.633,.034,.039,c.RED)
		c.reed(edge+Vector3.UP*.639,edge+Vector3.UP*.664,.039,.037,c.GOLD)
		var wax=center+Vector3(d*.329,.265,.182)
		c.reed(wax,wax+Vector3.UP*.19,.043,.039,c.CREAM)
		c.boulder(wax+Vector3.UP*.237,Vector3(.024,.067,.025),c.GOLD,.0,.1,7,3.)
	c.medallion(center+Vector3(0,.739,.173),.223)
	for i in 11:
		var pos=center+Vector3(.25*sin(i*.36),.413,.18)
		
		pos.x=-.22+.043*i
		pos.y+=.038*sin(i*.827)
		c.reed(pos,pos+Vector3.UP*.018,.027,.025,c.GOLD)
	c.bake(self,"SunSeal",142.)
	var lamp=OmniLight3D.new()
	lamp.light_color=Color("ffd183")
	lamp.omni_range=2.8
	lamp.light_energy=.34
	lamp.position=Vector3(0,1.3,-.48)
	add_child(lamp)

func stones(c):
	c.boulder(Vector3(0,.122,0),Vector3(.754,.253,.716),c.MOSS,.25,.8,11)
	c.boulder(Vector3(0,.256,0),Vector3(.659,.102,.598),DOVE,.73,.77,11)
	c.reed(Vector3.UP*.19,Vector3.UP*.23,.743,.748,c.PALM,16)
	c.reed(Vector3.UP*.23,Vector3.UP*.246,.749,.748,c.GOLD,16)
	c.bake(self,"Pedestal")
	for i in 4:
		var r=.489-.067*i
		c.boulder(Vector3(.047*sin(i*3.1),.462+.241*i,.031*cos(i*4.77)),Vector3(r,.15,r*.89),[DOVE,c.STONE,c.WARM,DOVE][i],i*.589,.63,11)
		tiers.append(c.bake(self,"Tier"+str(i+1)))

func forage(c,item):
	var o=Vector3.UP*.185
	match item:
		"gotgam":
			c.boulder(o,Vector3(.195,.146,.175),Color("f5721c"),.0,.22,14,.0)
			o+=Vector3.UP*.135
			c.reed(o,o+Vector3(.047,.094,.0),.021,.017,c.NAVY)
			for i in 5:
				var dir=Vector3(sin(TAU*i/5.),0,cos(TAU*i/5.))
				c.leaf(o,.114*dir-Vector3.UP*.032,dir.cross(Vector3.UP)*.041,c.PALM)
		"herb","sansam":
			var root=item=="sansam"
			var p=Vector3.UP*(.354 if root else .059)
			if root:
				for i in 3:
					var v=Vector3(sin(TAU*i/3.),0,cos(TAU*i/3.))
					c.reed(p+v*.025,p-Vector3.UP*.21+v*.076,.066,.028,c.CREAM)
					c.reed(p-Vector3.UP*.21+v*.076,p-Vector3.UP*.283+v*.13,.028,.002,c.CREAM)
			for i in 9:
				var d=Vector3(sin(TAU*i/9.),0,cos(TAU*i/9.))
				var end=.244*d+Vector3.UP*(.11+.171*sin(i*1.5))
				if not root:end+=Vector3.UP*.142
				var tint=[Color("bad839"),Color("45cb5a"),Color("51b67f")][i%3]
				c.leaf(p,end,.066*d.cross(Vector3.UP),tint)
				c.reed(p,p+end,.01,.004,c.PALM,4)
			var tip=p+Vector3.UP*(.265 if root else .405)
			c.reed(p,tip,.01,.009,c.PALM)
			for i in 7:
				var a=Vector3(.049*sin(i*1.83),.09*i/7.,.049*cos(i*1.83))
				c.boulder(tip+a,Vector3.ONE*.038,c.RED if root else c.CREAM,.0,.22,6,3.)
	c.bake(self,"Gather",54.)
	var r=.063
	var y= .848 if item=="sansam" else .666
	for turn in 3:
		var u=Vector3(sin(PI*turn/3.),0,cos(PI*turn/3.))
		c.quad(-u*r,.22*Vector3.UP,u*r,-.22*Vector3.UP,c.GOLD,3.)
	glimmer=c.bake(self,"Glint",36.)
	glimmer.position.y=y
	var shine=create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	shine.tween_property(glimmer,"scale",Vector3(.17,.117,.17),.79)
	shine.tween_property(glimmer,"scale",Vector3(.9,.64,.9),.61)

func little_fox(c):
	decoy=Node3D.new()
	add_child(decoy)
	animal=Node3D.new()
	add_child(animal)
	var rng=c.rng
	for i in 148:
		var a=i*2.39996
		var dir=Vector3(sin(a),0,cos(a))
		var low=dir*sqrt(rng.randf())*1.57-Vector3.UP*.24
		var high=low+Vector3.UP*rng.randf_range(.91,1.44)+dir*.27
		var tone=[Color("a58e3f"),Color("a39f43"),Color("c49f4b"),Color("c9be66")][i%4]
		c.reed(low,high,.016,.005,tone,3)
		for j in 3:
			var mid=low.lerp(high,.21+.21*j)
			var d=Vector3(sin(i+3.1*j),.65,cos(i+3.1*j))
			c.leaf(mid,d*.43,.031*d.cross(Vector3.UP),tone)
		if i%2==0:
			for j in 4:
				var v=Vector3(.086+j*.059,.26-.023*j,cos(a+.4*j)*.084)
				c.leaf(high-.038*j*Vector3.UP,v,v.cross(Vector3.FORWARD).normalized()*.022,c.CREAM if j%2 else WHEAT)
	c.bake(decoy,"Reeds",72.)
	var origin=Vector3(0,0,.0)
	c.reed(origin,Vector3(.012,.889,0),.057,.162,FUR,11)
	c.reed(Vector3(.012,.889,0),Vector3(-.103,1.23,.0),.162,.125,FUR,11)
	c.reed(Vector3(-.103,1.23,.0),Vector3(-.211,1.483,0),.125,.001,c.CREAM,10)
	whisk=c.bake(decoy,"Whisk",77.)
	whisk.position.y=.2
	var wave=create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	wave.tween_property(whisk,"rotation:z",.22,.93)
	wave.tween_property(whisk,"rotation:z",-.17,.86)
	c.boulder(Vector3(0,.327,0),Vector3(.207,.362,.206),FUR,0.,.24,13,.0)
	c.boulder(Vector3(0,.377,-.084),Vector3(.139,.301,.159),c.CREAM,0.,.3,12,.0)
	c.boulder(Vector3(0,.745,-.094),Vector3(.211,.183,.182),FUR,0.,.17,13,.0)
	c.boulder(Vector3(0,.694,-.208),Vector3(.118,.078,.147),c.CREAM,0.,.1,10,.0)
	c.boulder(Vector3(0,.71,-.339),Vector3(.034,.024,.021),c.NAVY,0.,.1,8,.0)
	for signum in [-1.,1.]:
		var root=Vector3(.123*signum,.83,-.094)
		var tip=root+Vector3(.063*signum,.207,.033)
		c.reed(root,tip,.082,.003,FUR,6)
		c.reed(root-Vector3.BACK*.041,tip-Vector3.BACK*.017,.055,.001,c.MAROON,6)
		c.boulder(Vector3(.095*signum,.771,-.249),Vector3(.022,.031,.02),c.NAVY,0.,.0,6,.0)
		c.boulder(Vector3(.077*signum,.051,-.183),Vector3(.066,.06,.098),c.NAVY,0.,.16,8,.0)
	c.reed(Vector3(0,.211,.052),Vector3(.288,.299,.341),.062,.129,FUR)
	c.reed(Vector3(.288,.299,.341),Vector3(.355,.408,.546),.129,.097,FUR)
	c.reed(Vector3(.355,.408,.546),Vector3(.333,.645,.669),.097,.0,c.CREAM)
	c.bake(animal,"Fox",72.)
