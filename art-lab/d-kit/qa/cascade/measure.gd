extends SceneTree
func _initialize():
    var data=load("res://maps/d_data.gd").DATA
    var g=load("res://src/geo/ground.gd").new()
    g.setup(data)
    var w=load("res://src/geo/wall.gd").new()
    w.setup(data.walls[0])
    var fx=load("res://art/d/fall/cascade.gd").new()
    var rootpt=Vector3(-44.,0.,-140.)
    var tris=[]
    for i in range(0,w._grip.size(),3):
        var v=Vector3(w._grip[i])
        if v.x>-16 or v.x< -39 or v.z> -138 or v.y<118:continue
        var piece=[]
        for k in range(i,i+3):
            var p=w._grip[k]-rootpt
            for value in [p.dot(fx.TAN),p.dot(fx.OUT),p.y]:
                piece.append(snappedf(value,.0001))
        tris.append(piece)
    print("TRI ",JSON.stringify(tris))
    for j in range(-48,3):
        var row=[]
        var v=j*.5
        for i in range(14,53):
            var u=i*.5
            var point=rootpt+u*fx.TAN+v*fx.OUT
            row.append(snappedf(g.height(point.x,point.z),.001))
        print("MAP ",v," ",JSON.stringify(row))
    quit()
