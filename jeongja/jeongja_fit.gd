extends RefCounted
## Model at 1 unit per metre. Fits a fresh +Z-facing instance once.
## Pass a terrain height callable, absolute x,z to absolute y. Only feet are fitted.
## Pass a NEW instance of the map's ink.gd for contours or null for a clean silhouette.
const CENTERS := [Vector2(-2.05,-1.75),Vector2(-2.05,0),Vector2(2.05,-1.75),Vector2(-2.05,1.75),Vector2(2.05,0),Vector2(2.05,1.75)]
const OUTLINED := [&"Piers",&"Steps",&"Frame",&"Posts",&"Rails",&"Maru",&"Ridges",&"Fascia",&"Pantiles",&"Gables",&"Eaves"]
static func apply(house: Node3D, ground_height: Callable, ink = null) -> void:
    assert(house.is_inside_tree() and not house.has_meta("fitted"))
    house.set_meta("fitted", true)
    var base := house.global_transform
    assert(base.basis.y.normalized().dot(Vector3.UP) > .99999)
    var inv := base.affine_inverse()
    var levels := PackedFloat32Array()
    for f in CENTERS:
        var w := base * Vector3(f.x,0,f.y)
        w.y=ground_height.call(w.x,w.z)
        levels.append((inv*w).y)
    var landing := base * Vector3(0,0,2.59)
    landing.y=ground_height.call(landing.x,landing.z)
    var approach := clampf((inv*landing).y,-.25,.10)
    for draw in house.find_children("*","MeshInstance3D",true,false):
        var part := draw as MeshInstance3D
        var fitting := part.name in [&"Piers",&"Steps",&"Posts"]
        var relative := inv*part.global_transform
        var m := part.mesh
        if fitting:
            var updated := ArrayMesh.new()
            for surface in m.get_surface_count():
                var arr := m.surface_get_arrays(surface)
                var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
                for j in v.size():
                    var q: Vector3 = relative*v[j]
                    if part.name == &"Steps":
                        var w := base*q
                        w.y=ground_height.call(w.x,w.z)
                        var low := minf(approach,(inv*w).y-.082)
                        var level := lerpf(approach,.76,q.y/.76)
                        q.y=lerpf(low,level,smoothstep(.04,.18,q.y))
                    else:
                        var foot: int = (0 if q.x<0. else 2) if q.z<-.72 else ((3 if q.x<0. else 5) if q.z>.72 else (1 if q.x<0. else 4))
                        var h := levels[foot]
                        var bottom := minf(h-.16,.075)
                        var crown := minf(h+.30,.435)
                        if part.name==&"Posts":
                            q.y=lerpf(crown-.026,.763,clampf((q.y-.275)/.488,0,1)) if q.y < .763 else q.y
                        else:
                            q.y=lerpf(bottom,crown,clampf(q.y/.30,0.,1.))
                    v[j]=relative.affine_inverse()*q
                arr[Mesh.ARRAY_VERTEX]=v
                updated.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
                updated.surface_set_material(surface,m.surface_get_material(surface))
            part.mesh=updated
        if ink!=null and part.name in OUTLINED and part.mesh is ArrayMesh:
            ink.trace(part,"boulder",false,house)
            part.get_node("Meok").material_override.set_shader_parameter("more",Vector2(-.52,-.65))


# 채색을 끈 검수 장면에서만 무광 원형을 만든다. 게임의 안료는 원본 GLB에서 바로 읽는다.
static func matte_preview(house: Node3D) -> void:
    for part: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
        if part.name == &"Meok":
            continue
        for idx in part.mesh.get_surface_count():
            var mat=part.get_active_material(idx)
            if mat is BaseMaterial3D:
                var matte=mat.duplicate()
                matte.roughness=1.
                matte.metallic=0.
                matte.metallic_specular=0.
                if part.name in [&"Piers",&"Steps"]:
                    matte.albedo_color=Color(.81,.825,.835)
                part.set_surface_override_material(idx,matte)
