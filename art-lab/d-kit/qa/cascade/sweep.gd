extends SceneTree
# Yeoul sheet motion versus installed wall, for the sampled amplitude extremes.
# Does not guarantee triangle interiors, intermediate positions or visibility.
func _initialize():
    var scene=Node3D.new()
    root.add_child(scene)
    var w=load("res://src/geo/wall.gd").new()
    w.setup(load("res://maps/d_data.gd").DATA.walls[0])
    var fx=load("res://art/d/fall/cascade.gd").new()
    fx.build(scene,false)
    var base=Vector3(-44.,0.,-140.)
    for child in scene.get_children().slice(0,2):
        var a=child.mesh.surface_get_arrays(0)
        var v=a[Mesh.ARRAY_VERTEX]
        var uv=a[Mesh.ARRAY_TEX_UV]
        var clearance=INF
        var span=Vector2(INF,-INF)
        var passed=0
        var total=0
        var closest
        for i in v.size():
            var p=v[i]
            if p.y>=121.0 or p.y<fx.SURFACE:continue
            var t=uv[i].y
            var offset=Vector3(.135*smoothstep(.0,.49,t),0.,.073*smoothstep(.0,.12,t))
            for wave in [-.83,-.415,0.,.415,.83]:
                var pt=p+wave*offset
                var u=(pt-base).dot(fx.TAN)
                var hit=w.point(u,p.y)
                var distance=(pt-hit).dot(fx.OUT)
                span.x=minf(span.x,u)
                span.y=maxf(span.y,u)
                if distance<clearance:
                    clearance=distance
                    closest=pt
                total+=1
                if distance>0 and u>9.3 and u<23.3:passed+=1
        print(child.name," outside wall, inside corridor ",passed,"/",total," u ",span," closest ",closest," distance ",clearance)
    scene.free()
    quit()
