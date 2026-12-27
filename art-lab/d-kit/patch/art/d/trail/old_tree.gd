extends "res://art/d/trail/craft.gd"
# One fictional trail guardian, patterned after the planted Seonghwang grove.
# All wrap points are in local space of variant zero, including Mesh LOD swaps.
const COLORS=[Color("f7e1a3"),Color("e84425"),Color("f9edde"),Color("f5b52b"),Color("166eb1"),Color("fbe3ad"),Color("12807a")]
func twist(t:float,j:int)->Vector3:
	var h=1.556+.11*sin(t-.76)+.086*cos(2.*t-.42)
	var wave=t*18.+j*TAU/3.
	var radius=.508+.078*(1.5-h)+.026*sin(wave)
	return Vector3(.195+.081*(h-1.54)+radius*cos(t),h+.026*cos(wave),.061+.11*(h-1.5)+radius*sin(t))
func offering(t:float,l:float,w:float,c:Color,turn:float):
	var a=twist(t,0)
	var n=Vector3(cos(t),0,sin(t))
	var r=Vector3(sin(t),0,-cos(t))
	for i in 9:
		var q=[]
		for j in [i,i+1]:
			var k=j/9.
			var flutter=sin(turn+k*4.8)
			var m=a+Vector3.DOWN*l*k+n*(.034+k*(.25+flutter*.051))+r*(k*.118*sin(turn)+.043*flutter*k)
			var d=(r*cos(.72*flutter)+n*sin(.72*flutter))*w*(1.-.185*k)
			q.append(m-d)
			q.append(m+d)
		var col=c*(.887+.112*sin(i*1.12+turn))
		if i==6 and l>.53:col=GOLD
		quad(q[0],q[1],q[3],q[2],col,2.,i/9.,(i+1)/9.)
func build(field):
	var holder=Node3D.new()
	holder.name="Sanang"
	var sections=field.ledger.get("2,-2",[])
	var spot=false
	for row in sections:
		if row[0]!="zelkova" or row[5]!=0 or abs(row[1]-20.25)>.02 or abs(row[2]+17.75)>.02:continue
		var h=field.ground.height(row[1],row[2])
		var dy=absf(h-field.ground.height(row[1]+.29,row[2]))+absf(h-field.ground.height(row[1],row[2]+.29))
		holder.transform=Transform3D(Basis(Vector3.UP,row[4]).scaled(Vector3.ONE*row[3]),Vector3(row[1],h-.078-minf(.55,dy*.54),row[2]))
		spot=true
	if not spot:
		holder.free()
		return
	field.scenery.add_child(holder)
	for j in 3:
		for i in 144:
			reed(twist(TAU*i/144.,j),twist(TAU*(i+1)/144.,j),.027,.026,[Color("b8772c"),Color("f4c754"),Color("e69f49")][j],5)
	for j in 14:
		var t=j*TAU/14.+.056*sin(6.6*j)
		var root=twist(t,0)
		var up=.14+.26*rng.randf()
		if j%4==1:
			for i in 7:
				var vec=Vector3(cos(t+.28*i-.78),-.33+.05*i,sin(t+.28*i-.78))
				leaf(root,vec*.19-Vector3.UP*.14,Vector3(-vec.z,0,vec.x)*.025,PALM if i%2 else JADE)
		offering(t,up,.055,CREAM,.7*j)
		if j%2==0:
			offering(t+.065,.417+rng.randf()*.46,.061,COLORS[j%7],.78*j+.1)
			offering(t+.16,.32+rng.randf()*.39,.051,RED if j%4==0 else GOLD,j*1.33)
	bake(holder,"PrayerBraid",23.)
