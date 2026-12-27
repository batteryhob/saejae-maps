extends SceneTree
# Original stylized Phragmites japonica-inspired clumps. Metres, Y-up.
# Regenerate in an imported game copy with the shared reed material installed.
const ROOT = "res://art/d/reed/"
const Y = Vector3.UP
var points:PackedVector3Array
var normals:PackedVector3Array
var shades:PackedColorArray
var uvs:PackedVector2Array
var faces:PackedInt32Array
var lod:int
var rng=RandomNumberGenerator.new()

func vertex(pt:Vector3,n:Vector3,u:float,v:float,pigment:Color):
    points.append(pt)
    normals.append(n.normalized())
    shades.append(pigment)
    uvs.append(Vector2(u,v))

func join(k:int):
    faces.append_array([k,k+2,k+1,k+1,k+2,k+3])

func radial(a:float):
    return Vector3(cos(a),0,sin(a))

# Straight culms, pale joint stripes in the shader. Two crossed flats near,
# one oblique flat at distance. V follows node intervals.
func culm(root,axis,angle,radius,tone):
    for k in (2 if lod==0 else 1):
        var across=radial(angle+k*PI*.5)
        var normal=across.cross(axis)
        var first=points.size()
        for t in [0.,1.]:
            var w=radius*(1.-.6*t)*(1. if lod==0 else 1.65)
            for s in [-1.,1.]:
                vertex(root+t*axis+across*w*s,normal,(s+1.)*.5,t*7.,Color(tone,t,.0))
        join(first)

# A narrow arched lance with an off-centre bend. Shared leaf paths at both LODs.
func blade(base,a,length,width,lift,sag,tone):
    var direction=radial(a)
    var across=radial(a+PI*.5)
    var first=points.size()
    for t in ([0.,.26,.60] if lod==0 else [0.,.42]):
        var pos=base+length*(t*direction+Y*(lift*t-sag*t*t)+across*t*t*.082)
        var halfwidth=width*(.32+.73*sin(t*PI))*(1. if lod==0 else 1.44)
        var left=across.lerp(Y,t*.54).normalized()
        var n=left.cross(direction+Y*(lift-2.*t*sag)).normalized()
        if n.y<0.:n=-n
        var k=points.size()
        for s in [-1.,1.]:
            vertex(pos+s*left*halfwidth,n+s*left*.21,(s+1.)*.5,t,Color(tone,t,.5))
        if k>first:join(k-2)
    var tip=base+length*(direction+Y*(lift-sag)+.082*across)
    var j=points.size()
    vertex(tip,(Y+direction*.4).normalized(),.5,1.,Color(tone,1.,.5))
    faces.append_array([j-2,j,j-1])

# A branched narrow panicle. V selects a few light tips in autumn.
func head(base,axis,a,tone):
    var count=9 if lod==0 else 5
    for i in count:
        var t=i/float(count)
        var d=radial(a+2.39996*i)
        var s=radial(a+2.39996*i+PI/2.)
        var p=base+t*.81*axis
        var h=axis*(.53-.29*t)+d*(.059-.048*t)
        var q=p+h*.57+d*.007
        var delta=s*(.008 if lod==0 else .015)
        var k=points.size()
        var n=Y*.35+d
        var col=Color(tone,t,1.)
        vertex(p,n,.5,.04,col)
        vertex(q-delta,n,.0,.58,col)
        vertex(q+delta,n,1.,.58,col)
        vertex(p+h,n,.5,1.,col)
        faces.append_array([k,k+1,k+2,k+1,k+2,k+3])

func build(variant):
    points.clear()
    normals.clear()
    shades.clear()
    uvs.clear()
    faces.clear()
    rng.seed=[5547,7323,6743][variant]
    var count=[7,8,6][variant]
    var height=[1.04,1.18,.92][variant]
    var lean=radial([2.11,-.26,.44][variant])
    for i in count:
        var a=i*2.39996+variant*.87+rng.randf_range(-.23,.23)
        var f=sqrt(float(i)/count)
        var radial_axis=radial(a)
        var root=radial_axis*.153*f-Y*.04
        var h=height*(1.04-.30*f*f)*rng.randf_range(.93,1.015)
        var axis=Y*h+radial_axis*f*rng.randf_range(.11,.33)+lean*.119
        var facing=a+rng.randf_range(-.2,.2)
        var tone=rng.randf_range(.21,.89)
        var draw=lod==0 or i<count-2
        if draw:
            culm(root,axis,a,.009,tone)
        for j in range(1,7):
            var length=rng.randf_range(.30,.445)*(1.14-.068*j)
            var halfwidth=rng.randf_range(.018,.031)
            var lift=rng.randf_range(.97,1.22)+.04*j
            var sag=rng.randf_range(.91,1.3)-.055*j
            var az=facing+PI*j+rng.randf_range(-.3,.3)+.26*j
            if draw and (lod==0 or j!=2):
                blade(root+axis*(j/7.),az,length,halfwidth,lift,sag,tone)
        if draw and i%3!=2:
            head(root+axis,Y*.263+lean*.044,a,tone)
    var arrays=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=points
    arrays[Mesh.ARRAY_NORMAL]=normals
    arrays[Mesh.ARRAY_TEX_UV]=uvs
    arrays[Mesh.ARRAY_COLOR]=shades
    arrays[Mesh.ARRAY_INDEX]=faces
    var mesh=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    mesh.surface_set_name(0,"reed")
    mesh.surface_set_material(0,load(ROOT+"reed.tres"))
    var path=ROOT+"reed_%d_%d.res"%[lod,variant]
    print(path, "  ", points.size(), " vertices, ", int(faces.size()/3), " triangles, size ", mesh.get_aabb().size)
    var err=ResourceSaver.save(mesh,path,ResourceSaver.FLAG_COMPRESS)
    if err!=OK:
        push_error("Could not save "+path)
        return false
    return true

func _initialize():
    for step in 2:
        lod=step
        for variant in 3:
            if not build(variant):
                quit(1)
                return
    quit(0)
