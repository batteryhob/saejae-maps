extends SceneTree
func _initialize():
    var mats=[]
    for nm in ['birch_bark','birch']:
        var mat=load('res://art/d/birch/'+nm+'.tres')
        if not mat:return fail('Missing material '+nm)
        var uniforms=[]
        for prop in mat.shader.get_shader_uniform_list():
            uniforms.append(prop.name)
        print(nm,uniforms)
        for k in ['winter','spring','autumn','paper']:
            if not k in uniforms:return fail('Missing '+k)
        if not mat.get_shader_parameter("paper"):return fail('No paper')
        mats.append(mat)
    for lod in 3:
        for index in 3:
            var id="birch_%d_%d"%[lod,index]
            var mesh=load("res://art/d/birch/"+id+".res")
            if not mesh:return fail("missing "+id)
            if mesh.get_surface_count()!=2:return fail("bad surfaces")
            for s in 2:
                if mesh.surface_get_material(s)!=mats[s]:return fail('wrong material '+str(s))
                var arrays=mesh.surface_get_arrays(s)
                if arrays[Mesh.ARRAY_INDEX].size()%3!=0:return fail('bad index count')
                for i in arrays[Mesh.ARRAY_INDEX]:
                    if i<0 or i>=arrays[Mesh.ARRAY_VERTEX].size():return fail('bad index '+str(i))
            print(id,"   ",mesh.get_aabb())
    print('Verified 9 meshes and shared materials')
    quit(0)
func fail(reason):
    push_error(reason)
    quit(1)
