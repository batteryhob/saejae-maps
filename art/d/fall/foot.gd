extends RefCounted
# The foot of the waterfall cliff, after image 10. Stones, low shrubs and grass break
# the ruled line where the lawn met the rock, and a meadow climbs from the edge of the
# trail to the pine. Paint only: nothing here has a body, moves the ground or touches a
# row that was planted before. The ways across the yard and the climbs stay open.
# Having no body, no stone may fill a place where a person can be, and the whole cliff
# east of the fall can be climbed. So a boulder at the rock is carved on it (lean), and
# one in the open is a paving stone below the ankle (lay). Shrubs and grass give the height.
# u runs along d_w1 from its west end. `out` is measured from the rock face itself.
const CLIMBS=[40.,56.,78.]
const OPEN=4.6      # bare rock on both sides of a climb, in metres
const PATH_ROOM=2.9 # stones and shrubs keep this far from the survey's path
const HUG=.7        # stones of ROCKS nearer to the rock than this are carved on it
const RELIEF=.10    # how far a carving stands out. The capsule holds a body .35 off the rock
const SLANT=.24     # its top slopes down to the front by this much, so the moss still shows
const GRAIN=.45     # longest edge of a carving, short enough to follow the folds of the rock
const TREAD=.13     # how far a paving stone stands out of the turf around it
const TRAIL=Vector2(-2.,-109.)
const GOALS=[Vector2(-5.75,-149.4),Vector2(10.2,-148.4),Vector2(31.,-141.6)]
const TRUNKS=[Vector2(4.59,-100.73),Vector2(6.50,-100.89)]
const ROCKS=[
    # u, out, stone, variant, width, yaw, vertical squash
    [3.4,.55,"talus",1,1.7,.4,1.],
    [5.3,.40,"tor",1,2.5,1.9,.92],
    [7.2,.75,"slab",0,1.5,-.6,1.],
    [8.9,.35,"tor",2,2.0,2.7,1.],
    [10.4,.40,"talus",1,2.3,.8,1.1],     # from here to 21.5 the dark rocks at the water, on both sides of the fall
    [12.2,.35,"stream",2,1.9,2.2,1.1],
    [13.8,.40,"talus",0,2.5,-1.1,1.2],
    [18.7,.35,"tor",1,1.7,.9,1.],
    [20.3,.40,"talus",1,2.5,2.4,1.15],
    [21.5,.35,"stream",2,1.7,1.0,1.15],
    [22.6,.45,"tor",2,3.0,.5,1.1],
    [23.9,1.9,"slab",0,1.3,.3,1.],
    [24.6,.35,"tor",1,2.6,2.2,.95],
    [25.9,1.15,"bedrock",0,1.7,1.1,1.],
    [26.6,1.75,"stream",0,.8,.9,1.],
    [27.2,.50,"talus",1,1.9,-.9,1.05],
    [30.2,.45,"talus",0,2.2,.7,1.1],
    [32.0,.35,"tor",0,1.9,-1.2,.9],
    [33.2,1.0,"slab",0,1.4,.2,1.],
    [34.4,.50,"stream",1,.9,1.6,.9],
    [45.6,.55,"talus",2,1.6,2.0,1.1],
    [47.3,.40,"tor",2,2.4,.6,1.15],
    [48.9,.50,"talus",1,2.3,-.4,1.],
    [50.2,1.25,"slab",0,1.2,1.3,1.],
    [51.0,.45,"talus",0,1.4,2.6,1.],
    [61.8,.45,"talus",0,2.4,.9,1.],
    [63.6,.40,"tor",1,3.0,-.7,.95],
    [65.2,1.3,"bedrock",0,1.6,.2,1.],
    [68.8,.45,"tor",0,2.2,1.4,1.],
    [70.6,.55,"talus",1,1.8,-1.9,1.],
    [83.8,.50,"talus",1,2.0,.5,1.],
    [86.2,.40,"tor",2,2.6,-.8,1.05],
    [88.9,.60,"talus",0,1.7,1.7,1.],
]
const SHRUBS=[
    # u, out, young tree, variant, scale, yaw, depth of the hidden stem
    [4.3,1.0,"zelkova",0,.21,.6,.50],
    [7.9,.5,"hornbeam",1,.19,2.1,.35],
    [25.3,.9,"hornbeam",0,.25,1.2,.45],
    [28.3,.7,"zelkova",2,.15,2.8,.32],
    [31.1,.9,"hornbeam",2,.26,-.5,.50],
    [33.9,.6,"zelkova",1,.14,1.4,.30],
    [46.5,1.0,"hornbeam",1,.27,.9,.50],
    [49.7,.7,"zelkova",0,.19,2.3,.42],
    [62.8,1.3,"zelkova",2,.24,.3,.55],
    [67.2,.9,"hornbeam",0,.30,1.9,.60],
    [70.0,1.1,"zelkova",1,.16,-.8,.35],
    [84.9,1.0,"hornbeam",2,.29,-1.1,.55],
    [88.0,1.1,"zelkova",1,.22,.8,.50],
]
const RIM=[
    # x, z, stone, variant, width, yaw. Wet paving and shingle around the pool.
    [-22.6,-139.6,"bedrock",2,1.8,.8],
    [-24.4,-136.4,"stream",0,1.2,2.1],
    [-21.0,-142.4,"bedrock",0,2.4,-.5],
    [-25.0,-132.6,"stream",0,1.1,.4],
    [-33.9,-138.4,"bedrock",2,2.6,1.3],
    [-33.6,-133.4,"slab",0,2.2,2.7],
    [-34.8,-141.6,"bedrock",0,2.6,-.9],
    [-22.6,-122.1,"bedrock",2,2.0,.6],
    [-22.4,-141.2,"gravel",0,1.7,1.9],
    [-23.7,-138.1,"gravel",0,1.5,.3],
    [-33.2,-136.2,"gravel",0,1.9,2.4],
]
const BRUSH=[
    # x, z, young tree, variant, scale, yaw, depth of the hidden stem
    [-24.7,-121.8,"hornbeam",1,.14,1.0,.24],
    [-21.4,-144.3,"zelkova",0,.15,2.2,.30],
    [-35.0,-139.6,"hornbeam",0,.22,.7,.40],
    [-35.9,-141.2,"zelkova",2,.19,1.6,.40],
    [-34.9,-132.9,"hornbeam",2,.17,2.9,.30],
    [4.35,-103.5,"hornbeam",1,.10,.4,.12],
    [7.4,-103.9,"hornbeam",0,.15,1.9,.20],
    [9.3,-107.2,"zelkova",0,.13,.8,.22],
    [11.2,-111.6,"hornbeam",2,.19,2.6,.30],
    [8.9,-126.5,"zelkova",1,.12,-.3,.20],
    [11.6,-131.5,"hornbeam",0,.13,1.1,.18],
    [2.4,-138.5,"zelkova",2,.10,2.0,.16],
]
# Edges of the meadow, x at each z, from the pine down to the cliff.
const LEFT=[[-96.5,2.7],[-100.,2.0],[-104.,1.8],[-109.,2.3],[-114.,1.7],[-120.,1.0],[-128.,.2],[-136.,.3],[-142.,1.1],[-147.5,2.0]]
const RIGHT=[[-96.5,6.4],[-100.,9.2],[-104.,11.6],[-112.,13.2],[-122.,13.8],[-132.,12.2],[-139.,9.2],[-143.,5.8],[-147.5,4.6]]
# The bank of the pool and the stream, on the side of the yard.
const BANK=[[-111.,-20.6],[-113.,-22.5],[-122.,-26.0],[-136.5,-26.3],[-139.5,-21.6],[-142.,-16.5]]

var field
var wall
var knots:=PackedVector2Array()
var reach:=PackedFloat32Array()
var foot:=PackedFloat32Array()
var solid:={}
var soft:={}
var carved:=[]   # one entry for each bay of the cliff: [origin, points, normals, uv, uv2, stones]
var seats:=[]
var refused:=0

func build(host)->Node3D:
    field=host
    for row:Dictionary in host.level.data.walls:
        if row.id!="d_w1":continue
        for knot in row.line:
            var p:=Vector2(knot[0],knot[1])
            reach.append(0. if knots.is_empty() else reach[-1]+knots[-1].distance_to(p))
            knots.append(p)
            foot.append(knot[2])
    wall=host.level.walls["d_w1"]
    var last:=-INF
    for row in ROCKS:
        var u:float=row[0]
        if not clear_of_climbs(u):continue
        if row[1]>=HUG:
            lay(face(u,row[1]),row[2],row[3],row[4],row[5])
            continue
        if u-last>4.5:carved.append([Vector3.INF,PackedVector3Array(),PackedVector3Array(),PackedVector2Array(),PackedVector2Array(),0])
        last=u
        lean(carved[-1],u,row[1],row[2],row[3],row[4],row[5],row[6])
    for row in RIM:lay(Vector2(row[0],row[1]),row[2],row[3],row[4],row[5])
    for row in SHRUBS:
        if clear_of_climbs(row[0]):shrub(face(row[0],row[1]),row[2],row[3],row[4],row[5],row[6])
    for row in BRUSH:shrub(Vector2(row[0],row[1]),row[2],row[3],row[4],row[5],row[6])
    var stand:=Node3D.new()
    stand.name="CliffFoot"
    host.scenery.add_child(stand)
    host.commit(stand,solid)
    for draw:GeometryInstance3D in stand.get_children():
        if draw.get_meta("catalog").get_slice("_",0) not in host.STONES:
            draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    var hung:=0
    for bay:Array in carved:
        hung+=bay[5]
        carve(stand,bay)
    meadow()
    belt()
    banks()
    var turf:=Node3D.new()
    turf.name="CliffMeadow"
    host.scenery.add_child(turf)
    host.commit(turf,soft)
    print("D CLIFF FOOT stones=",total(solid,true)," carved=",hung," shrubs=",total(solid,false)," herbs=",total(soft,false)," refused=",refused)
    return turf

func total(table:Dictionary,stone:bool)->int:
    var n:=0
    for key:String in table:
        if (key.get_slice("_",0) in field.STONES)==stone:n+=table[key].size()
    return n

func clear_of_climbs(u:float)->bool:
    return climb_gap(u)>=OPEN

func climb_gap(u:float)->float:
    var gap:=INF
    for root:float in CLIMBS:gap=minf(gap,absf(u-root))
    return gap

# A point in front of the rock, measured on the wall the map itself has built.
func face(u:float,out:float)->Vector2:
    var k:=0
    while k<knots.size()-2 and u>reach[k+1]:k+=1
    var along:=(knots[k+1]-knots[k]).normalized()
    var t:=clampf((u-reach[k])/(reach[k+1]-reach[k]),0.,1.)
    var skin:Vector3=wall.point(clampf(u,.2,reach[-1]-.2),lerpf(foot[k],foot[k+1],t)+.5)
    return Vector2(skin.x,skin.z)+Vector2(-along.y,along.x)*out

static func at_z(table:Array,z:float)->float:
    if z>=table[0][0]:return table[0][1]
    for i in range(1,table.size()):
        if z>=table[i][0]:
            return lerpf(table[i][1],table[i-1][1],(z-table[i][0])/(table[i-1][0]-table[i][0]))
    return table[-1][1]

static func colony(p:Vector2)->float:
    return sin(.76*p.x-.39*p.y)+.72*cos(1.15*p.y+.52*p.x)+.34*sin(2.27*p.x+.97*p.y)

# The pose of a stone on its own ground.
func seat(p:Vector2,width:float,yaw:float,squash:float,tilt:float)->Transform3D:
    var ground=field.ground
    var span:=maxf(.16,width*.30)
    var n:=Vector3(ground.height(p.x-span,p.y)-ground.height(p.x+span,p.y),2.*span,ground.height(p.x,p.y-span)-ground.height(p.x,p.y+span)).normalized()
    var b:=Basis(Quaternion(Vector3.UP,Vector3.UP.slerp(n,tilt)))*Basis(Vector3.UP,yaw)
    return Transform3D(b.scaled_local(Vector3(1.,squash,1.)*width),Vector3(p.x,ground.height(p.x,p.y),p.y))

# A paving stone in the open. It lies in the slope of the ground, and its highest corner
# stands TREAD out of the turf that is under that corner. The foot passes over it.
func lay(p:Vector2,kind:String,variant:int,width:float,yaw:float):
    if field.path_dist(p)<PATH_ROOM:
        refused+=1
        return
    var key:="%s_%d"%[kind,variant]
    var points:PackedVector3Array=field.resource(key).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    var crown:=0.
    for v in points:crown=maxf(crown,v.y*width)
    var pose:=seat(p,width,yaw,minf(1.,(TREAD+.04*width)/crown),1.)
    var over:=-INF
    for v in points:
        var q:=pose*v
        over=maxf(over,q.y-field.ground.height(q.x,q.z))
    pose.origin.y+=TREAD-over
    if not solid.has(key):solid[key]=[]
    solid[key].append(pose)
    seats.append(Vector3(p.x,width*.40,p.y))

# A boulder at the cliff, as a carving. It keeps the outline, the planes and the moss of the
# whole stone, and each of its corners is pressed back to within RELIEF of the rock behind
# it. A body that walks along the cliff or climbs it is held farther off than that.
func lean(bay:Array,u:float,gap:float,kind:String,variant:int,width:float,yaw:float,squash:float):
    var p:=face(u,gap)
    if field.path_dist(p)<PATH_ROOM:
        refused+=1
        return
    var data:Array=field.resource("%s_%d"%[kind,variant]).surface_get_arrays(0)
    var pose:=seat(p,width,yaw,squash,.7)
    pose.origin.y-=float(field.SINK.get(kind,.048))*width
    var turn:=pose.basis.inverse().transposed()
    var away:=face(u,1.)-face(u,0.)
    var n0:=Vector3(away.x,0.,away.y)
    var spots:=PackedVector3Array()
    var ways:=PackedVector3Array()
    var marks:PackedVector2Array=data[Mesh.ARRAY_TEX_UV2]
    for i in marks.size():
        var q:Vector3=pose*data[Mesh.ARRAY_VERTEX][i]
        q.y-=SLANT*maxf(0.,(q-pose.origin).dot(n0)+.4)
        spots.append(q)
        ways.append((turn*data[Mesh.ARRAY_NORMAL][i]).normalized())
    # The side that looks out of the rock, in pieces small enough to follow the rock.
    var todo:=[]
    var faces:PackedInt32Array=data[Mesh.ARRAY_INDEX]
    for i in range(0,faces.size(),3):
        var plane:=Plane(spots[faces[i]],spots[faces[i+1]],spots[faces[i+2]]).normal
        if plane.dot(n0)>0.:todo.append([Vector3i(faces[i],faces[i+1],faces[i+2]),plane])
    var pieces:=[]
    var halves:={}
    while not todo.is_empty():
        var row:Array=todo.pop_back()
        var t:Vector3i=row[0]
        var k:=0
        for j in [1,2]:
            if spots[t[j]].distance_to(spots[t[(j+1)%3]])>spots[t[k]].distance_to(spots[t[(k+1)%3]]):k=j
        if spots[t[k]].distance_to(spots[t[(k+1)%3]])<=GRAIN:
            pieces.append(row)
            continue
        var m:=part(t[k],t[(k+1)%3],.5,halves,spots,ways,marks)
        todo.append([Vector3i(t[k],m,t[(k+2)%3]),row[1]])
        todo.append([Vector3i(m,t[(k+1)%3],t[(k+2)%3]),row[1]])
    var skin:={}
    var out:={}
    var deep:=.01
    for row in pieces:
        for k in 3:
            var i:int=row[0][k]
            if skin.has(i):continue
            skin[i]=behind(spots[i],p,n0)
            out[i]=(spots[i]-skin[i]).dot(n0)-.05   # a stone that hardly comes out is no stone
            deep=maxf(deep,out[i])
    # Cut along the line where the stone comes out of the rock.
    var cuts:={}
    var shown:=[]
    var rim:={}
    for row in pieces:
        var ring:=[]
        for k in 3:
            var i:int=row[0][k]
            var j:int=row[0][(k+1)%3]
            if out[i]>0.:ring.append(i)
            if (out[i]>0.)==(out[j]>0.):continue
            var m:=part(i,j,out[i]/(out[i]-out[j]),cuts,spots,ways,marks)
            if not skin.has(m):
                skin[m]=behind(spots[m],p,n0)
                out[m]=0.
            ring.append(m)
        for k in range(2,ring.size()):
            var t:=Vector3i(ring[0],ring[k-1],ring[k])
            shown.append([t,row[1]])
            for j in 3:rim[Vector2i(t[j],t[(j+1)%3])]=true
    # The rim turns sideways. There the brush sets its line, and the stone has an edge.
    var side:={}
    for edge:Vector2i in rim.keys():
        if rim.has(Vector2i(edge.y,edge.x)):continue
        if maxf(spots[edge.x].y,spots[edge.y].y)<field.ground.height(p.x,p.y)-.02:continue
        var turned:=n0.cross(skin[edge.y]-skin[edge.x])
        for i in [edge.x,edge.y]:side[i]=side.get(i,Vector3.ZERO)+turned
    if bay[0]==Vector3.INF:bay[0]=pose.origin
    # Beside the fall a stone is dark with spray up to its top, along the pool only at the
    # foot, and out on the lawn it is dry.
    var spray:=1.-smoothstep(5.5,10.,absf(u-16.))
    var dry:=.28*smoothstep(32.,38.,u)
    var tint:={}
    for i:int in skin:tint[i]=Vector2(lerpf(maxf(marks[i].x,dry),.5*marks[i].x-.2,spray),marks[i].y)
    for row in shown:
        var t:Vector3i=row[0]
        for k in 3:
            var i:=t[k]
            var n:Vector3=(side[i].normalized()-.06*n0) if side.has(i) else (ways[i]*.4+row[1]*.6+n0*.5)
            bay[1].append(skin[i]+n0*(RELIEF*pow(out[i]/deep,.7))-bay[0])
            bay[2].append(n.normalized())
            bay[3].append(Vector2(0. if row[1].y>.72 else 1.,variant))
            bay[4].append(tint[i])
    for edge:Vector2i in rim:
        if rim.has(Vector2i(edge.y,edge.x)) or not side.has(edge.x) or not side.has(edge.y):continue
        var a:Vector3=skin[edge.x]-bay[0]
        var b:Vector3=skin[edge.y]-bay[0]
        var high:=n0*(RELIEF*pow(out[edge.x]/deep,.7))
        var next:=n0*(RELIEF*pow(out[edge.y]/deep,.7))
        var low:=n0*-.015
        for row in [[b+next,edge.y],[a+high,edge.x],[a+low,edge.x],[b+next,edge.y],[a+low,edge.x],[b+low,edge.y]]:
            bay[1].append(row[0])
            bay[2].append(side[row[1]].normalized())
            bay[3].append(Vector2(1.,variant))
            bay[4].append(tint[row[1]])
    bay[5]+=1
    seats.append(Vector3(p.x,width*.26,p.y))

# One more corner on the edge from i to j. The pieces on both sides share it.
func part(i:int,j:int,t:float,made:Dictionary,spots:PackedVector3Array,ways:PackedVector3Array,marks:PackedVector2Array)->int:
    var key:=Vector2i(mini(i,j),maxi(i,j))
    if not made.has(key):
        made[key]=spots.size()
        spots.append(spots[i].lerp(spots[j],t))
        ways.append(ways[i].lerp(ways[j],t).normalized())
        marks.append(marks[i].lerp(marks[j],t))
    return made[key]

# The skin of the cliff straight behind q. What is under the turf takes the skin just above it.
func behind(q:Vector3,p:Vector2,n0:Vector3)->Vector3:
    var state:PhysicsDirectSpaceState3D=field.level.get_world_3d().direct_space_state
    var off:float=n0.x*(q.x-p.x)+n0.z*(q.z-p.y)
    var turf:float=field.ground.height(q.x-n0.x*off,q.z-n0.z*off)
    var from:=Vector3(q.x,maxf(q.y,turf+.05),q.z)
    var query:=PhysicsRayQueryParameters3D.create(from+n0*3.,from-n0*3.,1)
    for i in 4:
        var hit:=state.intersect_ray(query)
        if hit.is_empty():break
        if hit.collider.get_meta(&"id","")=="d_w1":return Vector3(hit.position.x,q.y,hit.position.z)
        query.exclude=query.exclude+[hit.rid]
    return q

# One bay of the cliff is one draw. It stays in the catalogue of stones.
func carve(stand:Node3D,bay:Array):
    if bay[1].is_empty():return
    var data:=[]
    data.resize(Mesh.ARRAY_MAX)
    data[Mesh.ARRAY_VERTEX]=bay[1]
    data[Mesh.ARRAY_NORMAL]=bay[2]
    data[Mesh.ARRAY_TEX_UV]=bay[3]
    data[Mesh.ARRAY_TEX_UV2]=bay[4]
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
    mesh.surface_set_material(0,field.resource("tor_0").surface_get_material(0))
    var sheet:=MultiMesh.new()
    sheet.transform_format=MultiMesh.TRANSFORM_3D
    sheet.mesh=mesh
    sheet.instance_count=1
    sheet.set_instance_transform(0,Transform3D(Basis.IDENTITY,bay[0]))
    var draw:=MultiMeshInstance3D.new()
    draw.multimesh=sheet
    draw.set_meta("catalog","tor_carved")
    draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    stand.add_child(draw)

func shrub(p:Vector2,kind:String,variant:int,size:float,yaw:float,stem:float):
    if field.path_dist(p)<PATH_ROOM-.6:
        refused+=1
        return
    # At this size the few broad fans of the far tree are the leaves of a near shrub.
    field.put(solid,kind,2,variant,p,field.ground.height(p.x,p.y)-stem,size,yaw)

func herb(p:Vector2,kind:String,variant:int,size:float,yaw:float,dry:=.25)->bool:
    if size<.24 or (.5-field.at(field.mask,p).g)*20.<dry:return false
    for seat:Vector3 in seats:
        if Vector2(p.x-seat.x,p.y-seat.z).length_squared()<seat.y*seat.y:return false
    var h:float=field.ground.height(p.x,p.y)
    var m:=Vector2(field.ground.height(p.x+.24,p.y)-h,field.ground.height(p.x,p.y+.24)-h).length()
    if m>.22:return false
    # Beside the trail and the pool every blade is drawn. In the thick of the meadow and
    # under the cliff one broad leaf does the work of two.
    var detail:=1 if kind=="reed" or p.x<-15. or field.path_dist(p)<4.4 else 2
    var key:="%s_%d_%d"%[kind,detail,variant]
    var broad:=1.3 if detail==2 and kind=="grass" else 1.
    if not soft.has(key):soft[key]=[]
    soft[key].append(Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3(broad,1.,broad)*size),Vector3(p.x,h-.028-m*.19,p.y)))
    return true

# Tall grass right of the trail. Ankle high at the path and along the three ways that
# are walked to the climbs, at the hip only under the pine and between the ways.
func meadow():
    var rng:=RandomNumberGenerator.new()
    rng.seed=101060
    for i in 3900:
        var near:=i%5<2
        var z:=rng.randf_range(-112.,-96.6) if near else rng.randf_range(-147.2,-112.)
        var low:=at_z(LEFT,z)
        var high:=at_z(RIGHT,z)
        var p:=Vector2(rng.randf_range(low,high),z)
        var pick:=rng.randf()
        var f:=rng.randf()
        var r:=rng.randf()
        if field.path_dist(p)<1.15+.5*f:continue
        var trunk:=minf(p.distance_to(TRUNKS[0]),p.distance_to(TRUNKS[1]))
        if trunk<.95:continue
        var way:=INF
        for goal:Vector2 in GOALS:way=minf(way,p.distance_to(Geometry2D.get_closest_point_to_segment(p,TRAIL,goal)))
        var untrodden:=smoothstep(.7,2.3,way)
        var band:=colony(p)
        var cluster:=smoothstep(-1.1,1.2,band)
        if pick>.30+.64*cluster*lerpf(.55,1.,untrodden):continue
        var rise:=smoothstep(0.,3.2,p.x-low)
        var size:=(.60+.42*f)*lerpf(.62,1.16,rise)*lerpf(.62,1.,smoothstep(0.,1.4,high-p.x))
        size*=lerpf(.42,1.,untrodden)*(.80+.34*cluster)
        var kind:="grass"
        var yaw:=1.6+.43*band+.55*r
        if r<(.34 if trunk<2.8 else .12) and untrodden>.6:
            kind="fern"
            yaw=TAU*f
        elif r>.965 and cluster>.45 and rise>.3:
            kind="flower"
            size*=.84
        herb(p,kind,i%3,minf(size,1.18),yaw)

# Grass, fern and a few flowers that gather against the rock in uneven colonies.
func belt():
    var rng:=RandomNumberGenerator.new()
    rng.seed=149050
    for i in 1500:
        var u:=rng.randf_range(-1.,92.2)
        var out:=.08+3.1*pow(rng.randf(),1.35)
        var pick:=rng.randf()
        var f:=rng.randf()
        var r:=rng.randf()
        var gap:=climb_gap(u)
        if u>10.4 and u<21.6:continue
        if gap<1.3 and out<1.6:continue
        var stand:=.62*sin(.53*u+.8)+.44*sin(1.21*u-1.9)+.22*sin(2.9*u+.4)
        if pick>.50+.42*stand-.10*out:continue
        var p:=face(u,out)
        var size:=(.66+.36*f)*lerpf(1.14,.66,out/3.2)*(.98+.18*stand)
        size*=lerpf(.45,1.,smoothstep(1.6,3.8,gap))
        var kind:="grass"
        var yaw:=1.6+.43*colony(p)+.55*r
        if r<.24 and out<2.2:
            kind="fern"
            yaw=TAU*f
        elif r>.94 and gap>3.8:
            kind="flower"
            size*=.86
        herb(p,kind,i%3,size,yaw)

# The bank of the pool, and small tufts on the shoulder between the trail and the stream.
func banks():
    var rng:=RandomNumberGenerator.new()
    rng.seed=132026
    for i in 640:
        var z:=rng.randf_range(-141.4,-111.6)
        var p:=Vector2(at_z(BANK,z)+rng.randf_range(-1.6,4.6),z)
        var pick:=rng.randf()
        var f:=rng.randf()
        var r:=rng.randf()
        if p.distance_to(Vector2(-23.,-119.))<1.95 or field.path_dist(p)<1.4:continue
        var band:=colony(p)
        var cluster:=smoothstep(-1.,1.3,band)
        if pick>.20+.62*cluster:continue
        # In front of the falling water nothing stands higher than the shin.
        var low:=smoothstep(-129.,-125.,z)
        var size:=(.52+.36*f)*(.78+.34*cluster)*lerpf(.70,1.,low)
        var kind:="grass"
        var yaw:=1.6+.43*band+.55*r
        if r<.15 and low>.5:
            kind="reed"
            size*=.62
        elif r<.32:
            kind="fern"
            yaw=TAU*f
        elif r>.95:
            kind="flower"
            size*=.9
        herb(p,kind,i%3,size,yaw)
    for i in 260:
        var p:=Vector2(rng.randf_range(-10.,-4.4),rng.randf_range(-113.5,-93.))
        var f:=rng.randf()
        var r:=rng.randf()
        var band:=colony(p)
        var path:float=field.path_dist(p)
        if path<1.5+.4*r or f>.28+.58*smoothstep(-1.,1.3,band):continue
        herb(p,"fern" if r<.14 else "grass",i%3,(.48+.40*r)*smoothstep(1.1,2.4,path),1.6+.43*band+.55*f)
