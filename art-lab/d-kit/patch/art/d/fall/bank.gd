extends RefCounted
# Small, decorative stones and plant groups only, measured against the cap.
# Ground.height alone may return the floor 72 m below this surface.
const TAN=Vector3(.94174191,0.,-.336336397)
const OUT=Vector3(.336336397,0.,.94174191)
const ORIGIN=Vector3(-44.,0.,-140.)
const STONES=[
    # u, v, stone, variant, width, yaw, vertical squash
    [19.877,-1.56,"slab",1,1.34,.9,.88],
    [20.29,-1.99,"stream",1,.53,.2,.71],
    [19.50,-2.62,"slab",0,1.22,1.79,1.14],
    [19.44,-3.28,"stream",1,.64,1.32,.82],
    [18.96,-4.18,"slab",1,.62,.48,.96],
    [18.81,-4.32,"stream",0,.44,2.52,1.0],
    [18.79,-7.22,"slab",0,1.76,.17,.89],
    [19.42,-7.64,"stream",1,.59,-.41,.84],
    [18.43,-8.25,"stream",0,.41,.38,.82],
    [19.89,-9.6,"slab",2,1.08,-.13,1.05],
    [20.75,-10.59,"stream",1,.51,1.07,1.04],
    [20.48,-11.07,"slab",2,1.49,-1.23,1.03],
    [21.37,-12.1,"slab",0,1.53,.81,.97],
    [12.73,-1.74,"slab",0,1.76,-.28,1.17],
    [12.13,-2.45,"slab",2,1.96,.29,.88],
    [13.47,-2.55,"stream",0,.72,.92,.94],
    [13.48,-3.08,"stream",1,.44,.28,.96],
    [13.60,-3.93,"slab",1,1.47,.69,1.18],
    [13.11,-4.39,"stream",0,.84,-1.47,.98],
    [14.04,-4.93,"stream",0,.47,.12,.98],
    [14.35,-7.17,"stream",1,.77,-.32,.69],
    [14.79,-7.53,"slab",0,.93,.87,1.1],
    [15.32,-8.67,"stream",1,.64,-.42,.97],
    [15.12,-9.36,"slab",1,1.4,.15,1.08],
    [15.68,-10.71,"stream",1,.93,2.67,.8],
    [15.5,-11.76,"slab",0,1.62,-.91,1.01],
    [15.88,-12.47,"stream",0,.68,-.51,1.1],
    [18.23,-4.1,"stream",1,.66,1.28,.97],
    [16.54,-8.98,"stream",1,.86,.54,.91],
    [16.8,-9.24,"stream",1,.48,1.51,.94],
]

static func contact(state:PhysicsDirectSpaceState3D,u:float,v:float):
    var q=ORIGIN+u*TAN+v*OUT
    return state.intersect_ray(PhysicsRayQueryParameters3D.create(q+Vector3.UP*123.92,q+Vector3.UP*120.0,1))

static func fill(field,tables:Dictionary,state:PhysicsDirectSpaceState3D):
    var rocks=[]
    var rng=RandomNumberGenerator.new()
    rng.seed=160407
    for row in STONES:
        var hit=contact(state,row[0],row[1])
        if hit.is_empty() or hit.normal.y<.72 or hit.collider.name==&"slick":continue
        var normal=Vector3.UP.slerp(hit.normal,.86)
        var key:String=row[2]+"_"+str(row[3])
        var width:float=row[4]
        var b=Basis(Quaternion(Vector3.UP,normal))*Basis(Vector3.UP,row[5])
        var xf=Transform3D(b.scaled_local(Vector3(1.,row[6],1.)*width),hit.position-Vector3.UP*.054*width)
        if not tables.has(key):tables[key]=[]
        tables[key].append(xf)
        rocks.append(Vector3(row[0],width,row[1]))
    var herbs=0
    for i in range(604):
        var v=rng.randf_range(-10.81,-1.05)
        var t=(v+16.53)/15.05
        var center=16.42+1.98*(1.-smoothstep(.17,.61,t))-.51*sin(t*12.7-5.)*sin(t*PI)
        var span=5.1-1.6*smoothstep(.15,.43,t)+3.23*smoothstep(.57,.98,t)+.44*sin(t*16.8)*sin(t*PI)
        var extra=rng.randf_range(.067,4.36)
        var hand=1. if i%2==0 else -1.
        var u=center+hand*(.5*span+extra)
        # Keep the crest exit and a strip for seeing the fall from the dry lip.
        if u<10.28 or u>22.98:continue
        if v> -2.31 and (u>20.07 or u<12.15):continue
        var ring=sin(1.71*u-.64*v)+.71*sin(1.1*v+.474*u)+.36*cos(v*3.1)
        if ring< -1.03 or (extra>2.65 and ring<.17):continue
        var clear=true
        for rock in rocks:
            if Vector2(u-rock.x,v-rock.z).length_squared()<pow(rock.y*.36,2):
                clear=false
                break
        if not clear:continue
        var hit=contact(state,u,v)
        if hit.is_empty() or hit.normal.y<.76 or hit.collider.name==&"slick":continue
        if hit.position.y<121.56:continue
        var k="grass"
        var choice=rng.randf()
        var size=rng.randf_range(.58,1.15)*(.86+.13*ring)*smoothstep(.01,.61,extra+.25)
        var rot=rng.randf()*TAU
        if field.winter:
            if choice<.49:continue
            k="silver" if extra>1.91 and choice>.95 else "grass"
            size*=.54
        elif extra<.62 and choice<.47:
            k="reed"
            size*=.64
        elif field.autumn and choice<.16 and ring>.4 and extra>1.3:
            k="silver"
            size*=.63
        elif choice<.28 and ring>-.21:
            k="fern"
            size*=.77
        elif field.season=="spring" and choice>.848 and extra>1.58:
            k="azalea"
            size*=.58
        elif choice>.87 and ring>.18:
            k="flower"
            size*=.71
        if size<.22:continue
        size*=1.-.49*smoothstep(22.28,22.91,u)
        var pos=hit.position
        var variant=i%3
        field.put(tables,k,0 if k=="silver" or k=="reed" else 1,variant,Vector2(pos.x,pos.z),pos.y-.039,size,rot)
        herbs+=1
    print("D HEADWATERS stones=",rocks.size()," herbs=",herbs)
