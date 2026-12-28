extends SceneTree
# Samples installed solid D wall with each original fall vertex, before shader animation.
func _initialize():
    var scene=Node3D.new()
    root.add_child(scene)
    var w=load("res://src/geo/wall.gd").new()
    w.setup(load("res://maps/d_data.gd").DATA.walls[0])
    var fx=load("res://art/d/fall/cascade.gd").new()
    fx.build(scene,false)
    var base=Vector3(-44.,0.,-140.)
    for child in scene.get_children().slice(0,2):
        var mesh=child.mesh
        var arr=mesh.surface_get_arrays(0)
        var verts=arr[Mesh.ARRAY_VERTEX]
        var minval=9999.
        var maxval=-9999.
        var u0=999.
        var u1=-999.
        var passed=0
        var count=0
        for pt in verts:
            if pt.y>=121.0 or pt.y<SURFACE:continue
            var u=(pt-base).dot(fx.TAN)
            var hit=w.point(u,pt.y)
            var val=(pt-hit).dot(fx.OUT)
            u0=min(u,u0)
            u1=max(u,u1)
            minval=min(val,minval)
            maxval=max(val,maxval)
            count+=1
            if val>0:passed+=1
            else:print(pt," u ",u," val ",val)
        print(child.name," outer vertices ",passed,"/",count," u [",u0,",",u1,"] offset ",minval," / ",maxval)
    scene.free()
    quit()
const SURFACE=49.85
