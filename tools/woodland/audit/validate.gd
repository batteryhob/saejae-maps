extends SceneTree
const Grid=preload("res://art/shared/stream_grid.gd")
var ui: Node
var scratch: String
var marks: Array
var seen := 0

func _initialize():
    run.call_deferred()

func fail(reason):
    push_error(reason)
    quit(7)

func tap(key: Key):
    for down in [true,false]:
        var event := InputEventKey.new()
        event.pressed = down
        event.physical_keycode = key
        event.keycode = key
        Input.parse_input_event(event)
        Input.flush_buffered_events()
        await process_frame

func run():
    scratch = OS.get_cmdline_user_args()[0]
    ui = root.get_node_or_null("Review")
    if not ui or not "points" in ui:
        return fail("review not loaded")
    marks = ui.points
    print("SAVES ",OS.get_user_data_dir())
    if not OS.get_user_data_dir().ends_with("Saejae-Woodland-Walk-f5d374a"):
        return fail("wrong user dir")
    if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
        return fail("no main")
    for i in marks.size():
        var row:Array=marks[i]
        var key:String=row[0]
        var id=key.left(1)
        var old:String=marks[i-1][0].left(1)
        if i>0:
            await tap(KEY_BRACKETRIGHT if old==id or id=="f" else KEY_1+"abcdef".find(id))
        for _k in 120:
            await process_frame
            if current_scene and current_scene.is_in_group("map") and current_scene.snapshot().playable and ui.point==i and ui._now==id and ui._selected<0:
                break
        if ui._selected>=0 or ui.point!=i or not current_scene or ui._now!=id:
            return fail("failed jump "+key)
        for _k in (74 if old!=id else 12):
            await process_frame
        var p: Vector3=current_scene.player.global_position
        var first:=Vector2(row[1],row[2])
        var axis:=first.direction_to(Vector2(row[3],row[4]))
        var expected:=atan2(-axis.x,-axis.y)+deg_to_rad(row[5])
        var cam=current_scene.player.camera
        if first.distance_to(Vector2(p.x,p.z))>.18 or absf(angle_difference(cam.yaw,expected))>.025 or absf(deg_to_rad(row[7])-cam.pitch)>.025:
            return fail("wrong location "+key+" "+str(p)+" "+str(cam.yaw)+" "+str(expected)+" "+str(cam.pitch))
        if not current_scene.player.is_on_floor() or root.get_camera_3d()!=cam or not current_scene.get_node("Hud").visible or root.msaa_3d!=Viewport.MSAA_4X:
            return fail("broken ground/camera/HUD/MSAA "+key)
        if ui._gusts.is_empty() != (id in ["a","b","c"]):
            return fail("wrong petals "+key)
        if not ui._gusts.is_empty():
            for petal in ui._gusts:
                var mm=petal.get_child(0).multimesh
                if mm.instance_count<100 or not petal.visible:
                    return fail("sparse or invisible petals")
        var sun:Node3D
        for n in current_scene.get_node("Sky").get_children():
            if n is DirectionalLight3D and n.shadow_enabled:
                sun=n
        if not sun or absf(sun.light_energy-ui.times[id].energy)>.0005:
            return fail("bad lights "+key)
        var grove = current_scene.piece("ground").get_node("Skin/" + ("Dressing" if id == "d" else "SeasonStudy"))
        var full_detail=Vector3i()
        var baseline=Vector3i()
        var mix_count=0
        var check_stands=0
        var moved:Dictionary={}
        for dest:Vector3 in grove.layout.moves.values(): moved[dest]=0
        if moved.is_empty():return fail("empty tree plan "+key)
        var tiles=0
        for cell in grove.tree_rows:
            var poses=grove.tree_rows[cell]
            for stems in poses.values():
                for stem:Transform3D in stems:
                    if Vector2i((Vector2(stem.origin.x,stem.origin.z)/10.).floor())!=cell:return fail("wrong tree tile "+key)
                    if moved.has(stem.origin):moved[stem.origin]+=1
            var active=grove.forest.cells.has(cell)
            var cluster=Grid.tree_block(cell)
            var farbatch=grove.distant[cluster] if id=="d" else grove.tree_blocks[cluster]
            if active!=Grid.stream_cell(cell,grove.last) or farbatch.visible!=Grid.show_block(cluster,grove.last):
                return fail("window mismatch "+key)
            if not active:continue
            tiles+=1
            var root_level=grove.forest.cells[cell].get_meta("lod")
            var rendered={}
            for draw in grove.forest.cells[cell].get_children():
                var catalogue=draw.get_meta("catalog")
                rendered[catalogue]=draw.multimesh.instance_count
            var levels={}
            var expected_counts={}
            var at=0
            for model in poses:
                for t:Transform3D in poses[model]:
                    var foot=Vector2(t.origin.x,t.origin.z)
                    var d=foot.distance_to(Vector2(p.x,p.z))
                    var old_level=Grid.surface_lod(cell,grove.last)
                    var new_level=root_level[at]
                    if (d<27.4 and new_level!=0) or (d>36.6 and new_level==0) or (d<43.4 and new_level==2) or (d>52.6 and new_level!=2):
                        return fail("bad radius "+key+" "+str(d)+" "+str(new_level))
                    levels[new_level]=true
                    full_detail[new_level]+=1
                    baseline[old_level]+=1
                    var model_key="%s_%d_%s" % [model.get_slice("_",0),new_level,model.get_slice("_",2)]
                    expected_counts[model_key]=expected_counts.get(model_key,0)+1
                    at+=1
            if rendered!=expected_counts:return fail("missing or double rendered "+key+" "+str(cell))
            if levels.size()>1:mix_count+=1
            check_stands+=at
        var gate = current_scene.get_node_or_null(^"Props/BOSS/Skin")
        for root_position: Vector3 in moved:
            var reserved: bool = gate != null and gate.has_method(&"reserves_tree_root") and gate.reserves_tree_root(root_position)
            if moved[root_position] != (0 if reserved else 1):
                return fail("missing, repeated or obstructed tree "+key+" "+str(root_position))
        print("LOD ",key," trees=",check_stands," tiles=",tiles," mixed=",mix_count," before=",baseline," after=",full_detail)
        Input.action_press("move_forward",.81)
        for _k in 18:
            await process_frame
        Input.action_release("move_forward")
        var step:float=p.distance_to(current_scene.player.global_position)
        if step<.14:
            return fail("couldn't move "+key)
        print("CHECK ",key," moved=",step," gusts=",ui._gusts.size()," sun=",sun.light_energy)
        seen+=1
        if key=="e2":
            await tap(KEY_P)
            if ui._gusts[0].visible:
                return fail("toggle off failed")
            await tap(KEY_P)
            if not ui._gusts[0].visible:
                return fail("toggle on failed")
        if key=="b11":
            await tap(KEY_R)
            for _k in 8:await process_frame
            if current_scene.player.global_position.distance_to(p)>.15:
                return fail("reset failed")
            await tap(KEY_BRACKETLEFT)
            for _k in 8:await process_frame
            if ui.point!=i-1:
                return fail("back failed")
    print("PASSED ",seen)
    quit()
