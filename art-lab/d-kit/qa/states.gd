extends SceneTree
# In an isolated test profile, exercise the stock prop methods directly.
# This tests the signals, shown/hidden art, and timer resets, not input reach.
var count=0
var broken=[]
var mode=OS.get_environment("CHECK_ART")=="1"
var root_map
func _initialize():run.call_deferred()
func expect(ok,key):
    if not ok:
        broken.append(key)
        push_error(str("failed ",key))
    count+=1
func check(piece,status):
    var skin=piece.get_node_or_null("Skin")
    expect(skin!=null,piece.name)
    expect(piece.state()==status,str(piece.name)+" "+status)
    print("STATE ",piece.name," ",piece.state()," ",piece.visible," ",piece.collision_layer)
    if mode and skin:
        expect(skin.find_children("*","CollisionObject3D",true,false).size()==0,piece.name)
        expect(skin.find_children("*","Camera3D",true,false).size()==0,piece.name)
        match piece.row["kind"]:
            "loot":expect(skin.is_visible_in_tree()==(status=="there"),"item")
            "stone":expect(skin.is_visible_in_tree()==(status!="stacked"),"stone")
            "plinth":
                for i in 4:expect(skin.tiers[i].visible==(i<int(status)),"stack")
            "fox":
                expect(skin.animal.visible==(status=="found"),"animal")
                expect(skin.decoy.visible==(status=="hidden"),"tail")
            "dummy":
                expect(skin.loop.visible==(status=="stunned"),"stun")
                expect(abs(skin.post.rotation_degrees.x-(14. if status=="stunned" else 0.))<.01,"tilt")
            "kickrock":
                expect(skin.shell.get_node("BoundStone").visible==(status=="set"),"rock")
func run():
    change_scene_to_file("res://maps/d.tscn")
    await scene_changed
    var m=current_scene
    if not m.snapshot().playable:await m.playable
    for i in 180:await process_frame
    var fox=m.piece("d_fox1")
    check(fox,"hidden")
    fox.interact()
    check(fox,"found")
    for item in m.props_of("loot"):
        check(item,"there")
        item.interact()
        check(item,"taken")
    var stone=m.piece("d_stone1")
    var pile=m.piece("d_plinth")
    check(pile,"0")
    check(stone,"rest")
    stone.interact()
    check(stone,"carried")
    pile.interact()
    check(pile,"1")
    check(stone,"stacked")
    for rock in m.props_of("kickrock"):
        check(rock,"set")
        rock.kick(m.player.global_position)
        check(rock,"out")
    for target in m.props_of("dummy"):
        target.stun()
        check(target,"stunned")
    for i in 190:await physics_frame
    for target in m.props_of("dummy"):check(target,"idle")
    for i in 312:await physics_frame
    for rock in m.props_of("kickrock"):check(rock,"set")
    print("ASSERTIONS ",count," FAILED ",broken)
    quit(0 if broken.is_empty() else 2)
