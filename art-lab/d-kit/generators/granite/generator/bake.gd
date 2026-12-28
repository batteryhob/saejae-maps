extends SceneTree
# Explicit checks instead of assertions let CI fail on the first invalid mesh.
const DIR="res://art/d/stone/"
var fail:=0

func check(ok:bool,what:String):
    if not ok:
        push_error(what)
        fail+=1

func _initialize():
    var material=load(DIR+"stone.tres") as ShaderMaterial
    check(material!=null and material.shader!=null and material.get_shader_parameter("paper")!=null,"Missing stone material or paper")
    var uniforms=[]
    for u in material.shader.get_shader_uniform_list():uniforms.append(u.name)
    for param in ["winter","autumn","paper","actor_base"]:check(param in uniforms,param+" expected")
    var rows=JSON.parse_string(FileAccess.get_file_as_string("res://source.json"))
    var report=FileAccess.open("res://inventory.csv",FileAccess.WRITE)
    report.store_csv_line(["id","width","depth","buried","top","suggested_inset","exposed_top","pieces","vertices","triangles","surfaces","material"])
    var totals=[0,0,0,0]
    for row in rows:
        var mesh=ArrayMesh.new()
        var x=PackedVector3Array()
        var n=PackedVector3Array()
        var uv=PackedVector2Array()
        var data=PackedVector2Array()
        for i in row.points.size():
            var p=row.points[i]
            var nn=row.normals[i]
            x.push_back(Vector3(p[0],p[1],p[2]))
            n.push_back(Vector3(nn[0],nn[1],nn[2]).normalized())
            uv.push_back(Vector2(row.bucket,row.variant))
            data.push_back(Vector2(row.channel[i][0],row.channel[i][1]))
        var arr=[]
        arr.resize(Mesh.ARRAY_MAX)
        arr[Mesh.ARRAY_VERTEX]=x
        arr[Mesh.ARRAY_NORMAL]=n
        arr[Mesh.ARRAY_TEX_UV]=uv
        arr[Mesh.ARRAY_TEX_UV2]=data
        arr[Mesh.ARRAY_INDEX]=PackedInt32Array(row.faces)
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
        mesh.surface_set_material(0,material)
        mesh.surface_set_name(0,row.id)
        var path=DIR+str(row.id)+".res"
        check(ResourceSaver.save(mesh,path,ResourceSaver.FLAG_COMPRESS)==OK,"Save "+path)
        var test=load(path)
        check(test.get_surface_count()==1 and test.surface_get_material(0)==material,"Material "+path)
        var a=test.surface_get_arrays(0)
        var pos=a[Mesh.ARRAY_VERTEX]
        var norm=a[Mesh.ARRAY_NORMAL]
        var idx=a[Mesh.ARRAY_INDEX]
        var mask=a[Mesh.ARRAY_TEX_UV2]
        var bb=test.get_aabb()
        check(is_equal_approx(bb.size.x,1.) and bb.size.z<=1.,path+" width")
        check(bb.position.y<0. and bb.end.y>row.inset, path+" height")
        var vs=0
        var fs=0
        for part in row.counts:
            var ve=vs+int(part[0])
            var fe=fs+int(part[1])*3
            var pairs={}
            var roof=-INF
            var base=INF
            for j in range(vs,ve):
                roof=maxf(roof,pos[j].y)
                base=minf(base,pos[j].y)
                check(pos[j].is_finite() and norm[j].is_normalized(),path+" nonfinite / normal")
                check(int(floor(-mask[j].y))==int(row.tag),path+" tag")
            check(base<0. and roof>row.inset+.005,path+" buried component")
            for j in range(fs,fe,3):
                var i=idx[j]
                var b=idx[j+1]
                var c=idx[j+2]
                for edge in [Vector2i(i,b),Vector2i(b,c),Vector2i(c,i)]:
                    check(edge.x>=vs and edge.x<ve and not pairs.has(edge),path+" repeated or foreign edge")
                    pairs[edge]=true
                var face=(pos[c]-pos[i]).cross(pos[b]-pos[i])
                check(face.length()>1e-8 and face.dot(norm[i]+norm[b]+norm[c])>0,path+" invalid face "+str(j/3))
            for edge in pairs:
                check(pairs.has(Vector2i(edge.y,edge.x)),path+" open edge")
            check((ve-vs)-pairs.size()/2+(fe-fs)/3==2,path+" non-spherical component")
            vs=ve
            fs=fe
        check(vs==pos.size() and fs==idx.size(),path+" incomplete coverage")
        totals[0]+=1
        totals[1]+=row.counts.size()
        totals[2]+=pos.size()
        totals[3]+=idx.size()/3
        report.store_csv_line([row.id,"%.3f"%bb.size.x,"%.3f"%bb.size.z,"%.3f"%(-bb.position.y),"%.3f"%bb.end.y,
            "%.3f"%row.inset,"%.3f"%(bb.end.y-row.inset),str(row.counts.size()),str(pos.size()),str(idx.size()/3),"1","stone.tres"])
        print(row.id," parts ",row.counts.size()," vertices ",pos.size()," triangles ",idx.size()/3)
    report.close()
    print("TOTAL models, parts, vertices, triangles ",totals," errors ",fail)
    quit(1 if fail else 0)
