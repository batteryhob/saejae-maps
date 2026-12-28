extends SceneTree
# Run in a private Godot project containing the stone material and its paper texture.
const DIR="res://art/d/stone/"
var fail=0

func check(ok:bool,what:String):
    if not ok:
        push_error(what)
        fail+=1

func _initialize():
    var vertices=0
    var triangles=0
    var material=load(DIR+"stone.tres") as ShaderMaterial
    if material==null or material.shader==null or material.get_shader_parameter("paper")==null:
        push_error("Missing stone.tres, shader or paper")
        quit(1)
        return
    var uniforms=[]
    for u in material.shader.get_shader_uniform_list():uniforms.append(u.name)
    for param in ["winter","autumn","paper","actor_base"]:check(param in uniforms,"Missing "+param)
    var rows=JSON.parse_string(FileAccess.get_file_as_string("res://source.json"))
    var report=FileAccess.open("res://inventory.csv",FileAccess.WRITE)
    report.store_csv_line(["id","width_m","depth_m","buried_m","top_m","vertices","triangles","surfaces","material"])
    for row in rows:
        var mesh=ArrayMesh.new()
        var x=PackedVector3Array()
        var n=PackedVector3Array()
        var uv=PackedVector2Array()
        var tags=PackedVector2Array()
        for i in row.points.size():
            var p=row.points[i]
            var nn=row.normals[i]
            x.push_back(Vector3(p[0],p[1],p[2]))
            n.push_back(Vector3(nn[0],nn[1],nn[2]).normalized())
            uv.push_back(Vector2(row.kind,row.variant))
            tags.push_back(Vector2(p[1]/row.top,row.top))
        var arr=[]
        arr.resize(Mesh.ARRAY_MAX)
        arr[Mesh.ARRAY_VERTEX]=x
        arr[Mesh.ARRAY_NORMAL]=n
        arr[Mesh.ARRAY_TEX_UV]=uv
        arr[Mesh.ARRAY_TEX_UV2]=tags
        arr[Mesh.ARRAY_INDEX]=PackedInt32Array(row.indices)
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
        mesh.surface_set_material(0,material)
        mesh.surface_set_name(0,row.name)
        var path=DIR+str(row.name)+".res"
        if ResourceSaver.save(mesh,path,ResourceSaver.FLAG_COMPRESS)!=OK:
            check(false,"Save "+path)
            continue
        var test=load(path)
        if test==null or test.get_surface_count()!=1 or test.surface_get_material(0)!=material:
            check(false,"Material "+path)
            continue
        var a=test.surface_get_arrays(0)
        var pos=a[Mesh.ARRAY_VERTEX]
        var norm=a[Mesh.ARRAY_NORMAL]
        var idx=a[Mesh.ARRAY_INDEX]
        var bb=test.get_aabb()
        check(is_equal_approx(bb.size.x,1.) and bb.size.z<=1. and is_equal_approx(bb.position.y,-.1),"Bounds "+path)
        check(is_equal_approx(bb.end.y,row.top),"Top "+path)
        var mask=a[Mesh.ARRAY_TEX_UV2]
        var pairs={}
        for i in pos.size():
            check(pos[i].is_finite() and norm[i].is_normalized(),"Bad vertex "+path)
            check(mask[i].y>0. and is_equal_approx(mask[i].y,row.top),"UV2 zone "+path)
        for j in range(0,idx.size(),3):
            var i=idx[j]
            var b=idx[j+1]
            var c=idx[j+2]
            var face=(pos[c]-pos[i]).cross(pos[b]-pos[i])
            check(face.length()>1e-8 and face.dot(norm[i]+norm[b]+norm[c])>0,"Winding "+path)
            for edge in [Vector2i(i,b),Vector2i(b,c),Vector2i(c,i)]:
                check(not pairs.has(edge),"Repeated edge "+path)
                pairs[edge]=true
        for edge in pairs:
            check(pairs.has(Vector2i(edge.y,edge.x)),"Open edge "+path)
        check(pos.size()-pairs.size()/2+idx.size()/3==2,"Non-spherical component "+path)
        vertices+=pos.size()
        triangles+=idx.size()/3
        report.store_csv_line([row.name,"%.3f"%bb.size.x,"%.3f"%bb.size.z,"0.100","%.3f"%bb.end.y,str(pos.size()),str(idx.size()/3),"1","stone.tres"])
        print(row.name," OK ",pos.size()," vertices / ",idx.size()/3," triangles")
    report.close()
    check(rows.size()==9,"Expected nine models")
    print("TOTAL models ",rows.size()," vertices ",vertices," triangles ",triangles," errors ",fail)
    quit(1 if fail else 0)
