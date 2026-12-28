extends RefCounted
# d_w1's first span, u along the granite and v measured down-valley.
# Only visual nodes. All dimensions in metres. The pivot stays in map space.
const PAPER=preload("res://art/hanji.png")
const SOURCE=preload("res://art/d/fall/source.gdshader")
const RIME=preload("res://art/d/fall/frost.gdshader")
const VEIL=preload("res://art/d/fall/fall.gdshader")
const SPRAY=preload("res://art/d/fall/spray.gdshader")
const POOL=preload("res://art/d/fall/pool.gdshader")
const LIP=121.928
const EDGE=-1.48
const SURFACE=49.85
const UP=Vector3.UP
const TAN=Vector3(0.94174191,0.,-0.336336397)
const OUT=Vector3(0.336336397,0.,0.94174191)
var rng:=RandomNumberGenerator.new()
var st:SurfaceTool
var count:int
var owner_node:Node3D
var ice:bool
var lookout:Sight

# Reuse a draw node for the active third-person camera. Shader parameters
# belong to this waterfall instance only. The game camera is never moved.
class Sight extends MeshInstance3D:
    var materials:Array[ShaderMaterial]=[]
    var last:=Vector3(0.,-100.,0.)

    func _process(_delta):
        if not is_visible_in_tree():return
        var camera=get_viewport().get_camera_3d()
        var focus:=Vector3(0.,-100.,0.)
        if camera:
            var body=camera.get_parent() as CharacterBody3D
            if body:
                var p=body.global_position
                if p.x> -56. and p.x< -1. and p.z> -182. and p.z< -108. and p.y>=31. and p.y<133.:
                    focus=p+Vector3.UP*.96
        if last.distance_squared_to(focus)<.000001:return
        last=focus
        for mat in materials:mat.set_shader_parameter("yeoul_focus",focus)


func build(parent:Node3D,winter:bool):
    owner_node=parent
    ice=winter
    lookout=Sight.new()
    rng.seed=51206
    _begin()
    # Along-wall centre, span, final side shift, final outward distance,
    # phase, layer offset. Break into an asymmetric fan of seven chutes.
    var streams=[
        [15.66,3.54,-1.02,8.35,.13,.0],
        [18.78,1.98,1.57,7.23,.54,-.055],
        [13.71,1.32,-1.86,7.80,.83,-.09],
        [16.97,1.43,.57,9.52,.34,.08],
        [17.71,.66,1.12,9.94,.69,.14],
        [13.29,.34,-1.68,6.17,.54,-.02],
        [19.55,.473,1.39,8.53,.91,-.028],
    ]
    for s in streams:
        _sheet(s[0],s[1],s[2],s[3],s[4],s[5],maxi(5,int(s[1]*8.5)))
    _emit("YeoulFalls",VEIL,0)
    _begin()
    for i in 31:
        var s=streams[rng.randi_range(0,4)]
        var a=s[0]+rng.randf_range(-.47,.47)*s[1]
        var b=rng.randf_range(.046,.27)
        _sheet(a,b,s[2]+rng.randf_range(-1.22,1.22),s[3]+rng.randf_range(.36,2.26),rng.randf(),rng.randf_range(.035,.21),2)
    _emit("YeoulSpindrift",VEIL,1)
    _begin()
    for i in 3:
        var s=streams[i]
        _rosette(_wall(s[0]+s[2],SURFACE+.068+i*.015,s[3]),[6.15,3.94,3.52][i],s[4])
    _emit("YeoulEddies",POOL,0)
    _begin()
    for i in 47:
        var u=rng.randf_range(11.45,21.2)
        var v=rng.randf_range(6.7,10.8)
        var radius=rng.randf_range(.66,2.04)
        _billow(_wall(u,SURFACE+rng.randf_range(.12,.77),v),radius,rng.randf())
    # Cluster plumes toward the two banks so their windblown contours
    # read against dark rock as well as against the white falling water.
    for i in 14:
        _billow(_wall(rng.randf_range(10.3,21.6),SURFACE+rng.randf_range(.12,1.34),rng.randf_range(7.5,10.9)),rng.randf_range(2.35,3.54),rng.randf())
    for i in 8:
        _billow(_wall(rng.randf_range(18.5,22.4),SURFACE+rng.randf_range(.64,2.6),rng.randf_range(7.3,9.3)),rng.randf_range(2.2,3.9),rng.randf())
    for i in 6:
        _billow(_wall(rng.randf_range(8.7,12.4),SURFACE+rng.randf_range(.64,1.6),rng.randf_range(6.2,9.6)),rng.randf_range(2.2,3.6),rng.randf())
    _emit("YeoulBreath",SPRAY,0)
    _begin()
    for i in 392:
        var u=rng.randf_range(10.65,21.65)
        var v=rng.randf_range(6.6,9.74)
        _billow(_wall(u,SURFACE+.04,v),rng.randf_range(.021,.121),rng.randf())
    _emit("YeoulPearls",SPRAY,1)
    _begin()
    # Fine spray torn from the tongues of falling water. UV2.y maps to
    # flake radius and UV2.x selects a bundle of paint.
    for i in 108:
        var s=streams[rng.randi_range(0,4)]
        var u=s[0]+rng.randf_range(-.45,.45)*s[1]
        _billow(_wall(u,LIP,EDGE),rng.randf_range(.052,.37),rng.randf())
    _emit("YeoulFlakes",SPRAY,2)
    _begin()
    _source()
    _emit("YeoulRunnel",SOURCE,0)
    if ice:
        rng.seed=720173
        _begin()
        _frozen_edge(10.44,13.39,.554,.16,17)
        _frozen_edge(19.52,22.44,.264,.57,14)
        _emit("YeoulRime",RIME,0)
    print("D CASCADE ",8 if ice else 7," draw meshes, winter=",ice)

func _wall(u:float,y:float,v:float)->Vector3:
    return Vector3(-44.,y,-140.)+u*TAN+v*OUT

func _begin():
    st=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    count=0

func _v(p:Vector3,a:float,b:float,salt:float,span:float):
    st.set_uv(Vector2(a,b))
    st.set_uv2(Vector2(salt,span))
    st.add_vertex(p)
    count+=1

func _quad(a:int,b:int,c:int,d:int):
    st.add_index(a)
    st.add_index(b)
    st.add_index(c)
    st.add_index(c)
    st.add_index(d)
    st.add_index(a)

func _grid(start:int,n:int,m:int):
    for j in m:
        for i in n:
            var a=start+j*(n+1)+i
            _quad(a,a+1,a+n+2,a+n+1)

func _emit(title:String,shader:Shader,kind:int):
    var material=ShaderMaterial.new()
    material.shader=shader
    material.set_shader_parameter("paper",PAPER)
    material.set_shader_parameter("winter",ice)
    material.set_shader_parameter("kind",kind)
    var piece=lookout if title=="YeoulFalls" else MeshInstance3D.new()
    lookout.materials.append(material)
    piece.name=title
    piece.mesh=st.commit()
    if kind==2:
        piece.custom_aabb=AABB(Vector3(-37.,48.,-151.),Vector3(23.,76.,27.))
    piece.material_override=material
    piece.extra_cull_margin=11. if shader==SPRAY else 1.
    piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    owner_node.add_child(piece)

func _source():
    # The d_w1 cap rises from ~121.65 at the edge to 122.03 above.
    # A shallow basin on its back reaches Y120.47 at u=18, v=-12.5.
    # Begin INSIDE the back slope; the terrain occludes the head.
    var n=32
    var m=46
    for j in range(m+1):
        var t=float(j)/m
        var center=16.42+1.98*(1.-smoothstep(.17,.61,t))-.51*sin(t*12.7-5.)*sin(t*PI)
        var span=5.1-1.6*smoothstep(.15,.43,t)+3.23*smoothstep(.57,.98,t)+.44*sin(t*16.8)*sin(t*PI)
        for i in range(n+1):
            var a=float(i)/n
            var side=smoothstep(.28,.5,abs(a-.5))
            var u=center+(a-.5)*span+(.12*sin(t*26.+a*7.)+.083*sin(t*34.+a*11.))*side*sin(PI*t)
            var v=lerpf(-16.53,EDGE,t)
            var brim=smoothstep(.90,1.,t)
            var y=122.108+.062*(1.-t)
            y-=.18*brim+.006*(1.-brim)+.007*sin(u*3.1+t*10.6)*sin(t*PI)
            y-=.149*side*(1.-brim)
            _v(_wall(u,y,v),a,t-1.,.04,span)
    _grid(0,n,m)

func _sheet(center:float,span:float,slide:float,reach:float,salt:float,offset:float,n:int):
    var top=count
    var m=49 if n>2 else 32
    for j in range(m+1):
        var t=float(j)/m
        var y=LIP-(LIP-SURFACE+.36)*t*t-.74*t*(1.-t)
        var fan=.994-.17*sin(PI*t)+.64*smoothstep(.33,1.,t)+.083*sin(t*15.3+salt*13.)*t
        var bend=sin(t*5.2+salt*21.)*.27*t
        var spread=slide*t+bend
        for i in range(n+1):
            var a=float(i)/n
            var ca=a-.5
            var r=sin(a*span*4.8+t*4.2+salt*8.)+.44*sin(a*span*11.2-t*3.8)
            var u=center+spread+ca*span*fan+.084*r*smoothstep(.0,.22,t)
            var depth=lerpf(EDGE,reach,t)+offset*smoothstep(0.,.20,t)
            var roll=smoothstep(.0,.22,t)
            depth+=roll*(.23*r+.41*(1.-ca*ca*4.)+.18*sin(salt*12.+t*12.))*clampf(.36+span*.43,.24,1.2)
            # Guard the contact edge against collision with the projecting left shoulder.
            var shoulder=1.-smoothstep(12.95,14.55,u)
            depth+=(.263+.81*shoulder)*smoothstep(0.,.109,t)*(1.-smoothstep(.20,.52,t))
            var lift=offset*(1.-smoothstep(.0,.19,t))*.04*smoothstep(.0,.074,t)
            _v(_wall(u,y+lift,depth),a,t,salt,span)
    _grid(top,n,m)

func _rosette(p:Vector3,radius:float,salt:float):
    var top=count
    var n=63
    var m=15
    for j in range(m+1):
        var r=.012+.988*j/m
        for i in range(n+1):
            var a=TAU*i/n
            var x=cos(a)*r
            var z=sin(a)*r
            var wr=radius*(1.+.117*sin(a*5.+salt)+.075*cos(a*8.+salt))
            var pt=p+wr*(x*TAN+.81*z*OUT)
            pt.y-=maxf(0.,pt.z+137.)*.092
            pt.y+=(1.-smoothstep(.0,.74,r))*.23+.065*sin(a*10.+r*7.)*(1.-r)
            _v(pt,x,z,salt,radius)
    _grid(top,n,m)

func _billow(p:Vector3,radius:float,salt:float):
    var i=count
    _v(p,-1.,-1.,salt,radius)
    _v(p,-1.,1.,salt,radius)
    _v(p,1.,1.,salt,radius)
    _v(p,1.,-1.,salt,radius)
    _quad(i,i+1,i+2,i+3)

# Wind scallops on the two banks of the winter lip. The back edge of each
# shelf runs inside the existing granite so the blue points have a support.
func _frozen_edge(a:float,b:float,outer:float,salt:float,fins:int):
    var top=count
    var segments=23
    for j in 6:
        for i in range(segments+1):
            var x=float(i)/segments
            var d=sin(x*PI)
            var u=lerpf(a,b,x)
            var forward=outer+.097*sin(u*6.79+salt)+.047*cos(u*3.47+salt)
            var v=forward+[-1.81,-.94,-.19,.173,.082,-1.12][j]
            v-=.35*pow(1.-d,3.)
            var y=[121.36,121.47,121.34,121.19,120.93,120.78][j]
            y+=.043*sin(6.71*u)+.054*sin(3.12*u+salt)
            if j>=4:y+=.086*sin(8.64*u+salt)
            _v(_wall(u,y,v),x,float(j)/5.,salt,-1.)
    _grid(top,segments,5)
    var stride=segments+1
    for end in [top,top+segments]:
        _quad(end,end+stride,end+4*stride,end+5*stride)
        _quad(end+stride,end+2*stride,end+3*stride,end+4*stride)
    for i in fins:
        var x=(float(i)+rng.randf_range(.43,.58))/fins
        var u=lerpf(a,b,x)
        var v=outer-.021+.097*sin(u*6.79+salt)+.047*cos(u*3.47+salt)
        var radius=rng.randf_range(.072,.214)
        var length=rng.randf_range(.95,3.01)+.76*sin(u*5.)+.72*sin(PI*x)
        if i%5==1:
            radius=.276+.037*sin(u*3.1)
            length=5.14+sin(u*7.)*.87
        _icicle(u,v,radius,maxf(.74,length),rng.randf())
        if i%3==2:
            _icicle(u-.039,v-.101,.081,maxf(.56,length*.72),rng.randf())

func _icicle(u:float,v:float,radius:float,drop:float,salt:float):
    var top=count
    var sides=6
    var knots=[0.,.04,.094,.291,.462,.814,1.]
    var widths=[1.11,1.,.948,.78,.586,.196,.009]
    for j in knots.size():
        var t:float=knots[j]
        var r=radius*widths[j]
        var c=u+.08*sin(salt*7.)*t+.03*sin(t*8.+salt)*sin(PI*t)
        var z=v+.094*t+.03*sin(t*7.+salt*6.)*sin(t*PI)
        for i in range(sides+1):
            var x=float(i)/sides
            var phi=TAU*x+.412*salt+t*.517
            var taper=r*(1.+.094*sin(phi*4.+t*7.))
            _v(_wall(c+taper*cos(phi),121.133-t*drop,z+taper*sin(phi)),x,t,salt,radius)
    _grid(top,sides,knots.size()-1)
