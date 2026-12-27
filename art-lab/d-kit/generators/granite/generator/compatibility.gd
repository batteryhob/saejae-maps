extends SceneTree
# Confirm that the pigment selector has no overlap with the original nine swatches.
const FAMILIES={"slab":0,"stream":0,"shard":0,"talus":1,"gravel":2,"tor":3,"bedrock":4}
const ROOT="res://art/d/stone/"

func _initialize():
    var material=load(ROOT+"stone.tres") as ShaderMaterial
    var failures=0
    var models=0
    var vertices=0
    var triangles=0
    var file=FileAccess.open("res://compatibility.csv",FileAccess.WRITE)
    file.store_csv_line(["id","uv2_y_min","uv2_y_max","zone","vertices","triangles","same_material"])
    for family in FAMILIES:
        for i in 3:
            var id=family+"_"+str(i)
            var mesh=load(ROOT+id+".res") as ArrayMesh
            if mesh==null or mesh.get_surface_count()!=1:
                failures+=1
                continue
            var shared=mesh.surface_get_material(0)==material
            var arr=mesh.surface_get_arrays(0)
            var uv=arr[Mesh.ARRAY_TEX_UV2]
            var v=arr[Mesh.ARRAY_VERTEX].size()
            var t=arr[Mesh.ARRAY_INDEX].size()/3
            if not shared or v!=uv.size() or v<=0 or t<=0:
                failures+=1
                continue
            var low=INF
            var high=-INF
            for value in uv:
                low=minf(low,value.y)
                high=maxf(high,value.y)
                if FAMILIES[family]==0:
                    if value.y<0.:failures+=1
                elif int(floor(-value.y))!=FAMILIES[family]:
                    failures+=1
            file.store_csv_line([id,"%.4f"%low,"%.4f"%high,str(FAMILIES[family]),str(v),str(t),str(shared)])
            vertices+=v
            triangles+=t
            models+=1
    file.close()
    print("Combined models ",models," vertices ",vertices," triangles ",triangles," errors ",failures)
    quit(1 if failures>0 or models!=21 else 0)
