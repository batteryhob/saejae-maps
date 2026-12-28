extends "res://art/d/trail/craft.gd"
# Dress the outer lip of the existing 5 by 4 by 5 m recess.
# Leave the approach, headroom and floor in the cavity open.
const MOUTH=Vector3(38.,139.6,-359.)
func build(field):
	var skirt=Node3D.new()
	skirt.name="PassShelter"
	field.scenery.add_child(skirt)
	skirt.position=MOUTH
	var colors=[Color("506174"),Color("61727e"),Color("758088"),Color("4a5b74"),Color("47566a")]
	# (x,y,z,half-width/rise/depth) relative to mouth.
	var rocks=[
		[-2.08,.67,-.38,.66,1.31,.87],[-2.15,1.97,-.38,.64,.74,.91],
		[-1.85,2.44,-.38,.63,.35,.74],[-2.49,.27,-2.16,.378,1.04,1.24],
		[1.99,.64,-.231,.653,1.21,.755],[1.84,1.94,-.31,.466,.72,.675],
		[2.26,1.5,-1.34,.476,1.18,1.13],[2.12,2.55,-.33,.525,.33,.79],
		[1.56,2.843,-1.17,.84,.511,1.56],[.19,2.887,-.477,1.11,.345,.95],
		[-.852,2.822,-.439,1.01,.327,.726],[-2.052,2.956,-.84,.786,.424,.924],
		[-1.41,3.407,-1.65,.928,.508,1.599],[.399,3.294,-1.103,.876,.389,1.207],
		[1.484,3.32,-1.803,.641,.416,1.279],[.241,3.788,-1.935,1.066,.378,1.106],
		[-2.63,.133,-.142,.722,.648,.757],[-2.85,.161,-1.36,.651,.95,.828],
		[2.844,.34,-.846,.65,.898,1.028],[2.748,.038,.201,.574,.416,.676],
		[-2.235,.118,.482,.48,.356,.458],[1.917,.139,.474,.563,.409,.436],
		[-2.609,.125,-3.882,.354,.741,1.22],[2.44,.317,-3.424,.465,1.34,1.672]]
	for i in rocks.size():
		var a=rocks[i]
		var p=Vector3(a[0],a[1],a[2])
		var half_size=Vector3(a[3],a[4],a[5])
		boulder(p,half_size,colors[i%5],rng.randf(),.924,9)
	# Dry stack by the two outside corners, within the visual talus.
	var n=0
	for k in [[-2.53,.237,.566,.301,6],[2.577,.207,.396,.242,5],[-3.036,.086,.328,.185,4]]:
		var y=k[1]
		for j in k[4]:
			var r=k[3]*(1.-.104*j)
			boulder(Vector3(k[0]+.032*sin(j*2.7),y,k[2]+.023*cos(j*2.2)),Vector3(r,r*.454,r*.93),colors[(j+2)%5],rng.randf(),.719,9)
			y+=r*.661
			n+=1
	bake(skirt,"JointedStone",113.)
	# Braided straw with strips, tied foliage and a red cord. The loose right end
	# lifts independently. Strips stay over 2.1 m high along the clear centre.
	for j in 3:
		for i in 94:
			var p=rope(i/94.,j)
			var q=rope((i+1)/94.,j)
			reed(p,q,.0175,.0187,[Color("af6526"),Color("df9d41"),Color("efc36a")][j],5)
	for t in [.015,.048,.329,.687,.961,.985]:
		var p=rope(t,0)
		reed(p-Vector3.RIGHT*.045,p+Vector3.RIGHT*.045,.047,.049,RED if t<.24 or t>.82 else MAROON)
	for j in 9:
		var t=[.08,.136,.229,.284,.395,.582,.662,.816,.899][j]
		var start=rope(t,1)
		var length=[.46,.284,.362,.27,.214,.352,.199,.488,.368][j]
		paper(start,length,.069 if j%3==0 else .052,CREAM if j not in [1,6] else RED,j*.64)
		if j in [1,3,7]:
			for i in 9:
				var a=i*.33
				leaf(start,Vector3(.171*cos(a),-.155-.063*sin(a),.045),Vector3(.028,.004,.014),PALM if i%2 else JADE)
	for x in [-1,1]:
		var root=rope(.021 if x==-1 else .982,2)
		for i in 4:
			paper(root+Vector3(.019*i,.016,-.024*i),.38+.186*i,.056,[GOLD,RED,CREAM,PALM][i],x*i*.46)
	bake(skirt,"StrawAndPaper",72.)
	var tables={}
	var areas=[[-3.22,.19,1.27],[-3.88,-1.58,1.36],[3.327,.188,1.123],[3.794,-1.811,1.477],[5.84,1.752,1.043],[-4.414,4.87,1.61],[5.989,6.426,1.43],[-3.17,8.527,1.354]]
	var n_grass=0
	for group in areas:
		for i in 34:
			var v=Vector2(group[0],group[1])+Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf())*group[2]
			var p=v+Vector2(MOUTH.x,MOUTH.z)
			if abs(v.x)<2.57 or p.distance_to(Vector2(31,-355.5))<1.78:continue
			if field.path_dist(p)<1.02 and v.y>1.17:continue
			var h=field.ground.height(p.x,p.y)
			var tilt=Vector2(field.ground.height(p.x+.27,p.y)-h,field.ground.height(p.x,p.y+.27)-h).length()
			if tilt>.29:continue
			var k="grass"
			var variant=i%3
			var s=rng.randf_range(.66,1.22)
			if field.winter:
				if i%2:continue
				s*=.61
			elif i%5==1:k="fern"
			elif field.autumn and i%6==0:k="silver"
			elif field.season=="spring" and i%9==0:
				k="azalea"
				variant=0 if i%2 else 2
			elif i%7==0:k="flower"
			field.put(tables,k,0,variant,p-Vector2(MOUTH.x,MOUTH.z),h-MOUTH.y-.04-.14*tilt,s,rng.randf()*TAU)
			n_grass+=1
	for group in [[-1.42,3.59,-.832,.525],[-2.011,3.278,-.38,.64],[1.029,3.561,-.471,.44],[1.917,3.456,-1.27,.494],[.268,3.971,-1.581,.67]]:
		for i in 7:
			if field.winter and i%2:continue
			var v=Vector2(group[0],group[2])+Vector2.from_angle(rng.randf()*TAU)*group[3]*rng.randf()
			var k="fern" if i%2==0 and not field.winter else "grass"
			field.put(tables,k,0,i%3,v,group[1]-.114,group[3]*rng.randf_range(1.05,1.51),rng.randf()*TAU)
			n_grass+=1
	field.commit(skirt,tables)
	print("D SHELTER stone=",rocks.size(),"+",n," vegetation=",n_grass)
	return skirt

func rope(t,j):
	var a=TAU*(t*18.73+j/3.)
	return Vector3(3.783*(t-.5),2.544+1.24*(t-.48)*(t-.48)+.018*cos(a),.641+.018*sin(a))
func paper(p,l,w,col,turn):
	for i in 6:
		var q=[]
		for j in [i,i+1]:
			var f=j/6.
			var u=p+Vector3(.071*sin(turn*2.+3.7*f)*f,-l*f,.014+f*.026)
			var d=Vector3(cos(turn*.43+f*.76)*w,0,sin(turn+f*2.13)*w)
			q.append(u-d)
			q.append(u+d)
		quad(q[0],q[1],q[3],q[2],col*(.91+.079*sin(i*1.1)),2.,i/6.,(i+1)/6.)
