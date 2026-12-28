extends "coast.gd"
var space
func _initialize():
    call_deferred("survey")

func survey():
    var folder=OS.get_cmdline_user_args()[0]
    for field in "ghi":
        var holder = Node3D.new()
        root.add_child(holder)
        var data=load("res://maps/%s_data.gd"%field).DATA
        ground=Ground.new()
        ground.setup(data)
        var walls={}
        for row in data.walls:
            var wall = Wall.new()
            wall.setup(row)
            walls[row.id]=wall
            var piece=Node3D.new()
            holder.add_child(piece)
            wall.build(piece)
        water=Water.new()
        water.setup(data,ground,walls,load("res://maps/%s_water.gd"%field).PLAN)
        await physics_frame
        await physics_frame
        space=holder.get_world_3d().direct_space_state
        var rows=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(field+"-cells.json")))
        for row in rows:
            var p=Vector2(row.x,row.z)
            var outer=Vector2(row.nx,row.nz)
            var inside=water.at(p.x-outer.x*0.05,p.y-outer.y*0.05)
            row.flow_dot_normal=flat(inside.dir).normalized().dot(outer)
            row.profile=[]
            var high=Vector3(p.x,row.up-Water.SEEP,p.y)
            var end=high+Vector3(outer.x,0,outer.y)*3.0
            row.wall=[]
            for pair in [[high,end],[end,high]]:
                var ray=PhysicsRayQueryParameters3D.create(pair[0],pair[1],3)
                var hit=space.intersect_ray(ray)
                if not hit.is_empty():
                    row.wall.append({"id":hit.collider.get_meta("id"),"dist":high.distance_to(hit.position)})
            for j in range(-1,61):
                var point=p+outer*j*0.05
                var q=water.at(point.x,point.y)
                var info=brief(q)
                info["xyz"]=[point.x,ground.height(point.x,point.y),point.y]
                info["at"]=j*0.05
                info["floor"]=ground.floor_at(point.x,point.y)
                info["gap"]=row.up-info.xyz[1]
                row.profile.append(info)
        FileAccess.open(folder.path_join(field+"-profiles.json"),FileAccess.WRITE).store_string(JSON.stringify(rows))
        print("checked ",field," ",rows.size())
        holder.queue_free()
        await process_frame
    quit()
