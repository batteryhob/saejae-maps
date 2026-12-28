extends SceneTree
func _initialize():
    var data=load("res://maps/d_data.gd").DATA
    var w=load("res://src/geo/wall.gd").new()
    w.setup(data.walls[0])
    for y in [121.98,121.5,121,120,117,112,108,104,101,96,92,90,88,84,82,80,78,74,68,64,59,54,50]:
        var out=[]
        for u in range(10,25):
            var p=w.point(u,y)
            var xy=Vector2(p.x+44,p.z+140)
            out.append(snappedf(xy.dot(Vector2(10,28).normalized()),.01))
        print(y," ",out)
    var g=load("res://src/geo/ground.gd").new()
    g.setup(data)
    for z in range(-170,-127,2):
        var out=[]
        for x in range(-35,-16,2):
            out.append(snappedf(g.height(x,z),.01))
        print(z," ",out)
    quit()
