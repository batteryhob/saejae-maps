extends SceneTree
const Fit=preload("res://art/shared/clearance.gd")
func _initialize():
    var rows=[]
    for id in ["a","b","c","d","e","f"]:
        var f=Fit.new(id)
        for k:Vector2 in f.replant:
            var delta:Vector3=f.replant[k]
            rows.append([id,k.x,k.y,k.x+delta.x,k.y+delta.z,delta.y])
            print(id," ",k," ",delta)
    var file=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
    file.store_string(JSON.stringify(rows,"\t",false,true))
    file.close()
    quit()
