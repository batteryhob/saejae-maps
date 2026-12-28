extends SceneTree
# godot --headless --path /path/to/project --script /path/to/forest_test.gd
# This test uses no renderer, player, persistent state or external data.
const Grid=preload("res://art/shared/stream_grid.gd")
var forest=Grid.new()
var host=Node3D.new()
var point_cell=Vector2i(99999,99999)
var rows={}
var errors=0
var checks=0
var rebuilds=0

func expect(ok:bool,what:String):
    checks+=1
    if ok:return
    if errors<5:push_error(what)
    errors+=1

func submit(batch:Node3D,tables:Dictionary):
    rebuilds+=1
    batch.set_meta("rendered",tables)

func add(p:Vector2,species:String):
    var cell=Vector2i((p/10.).floor())
    if not rows.has(cell):rows[cell]={}
    if not rows[cell].has(species):rows[cell][species]=[]
    rows[cell][species].append(Transform3D(Basis.IDENTITY,Vector3(p.x,2.,p.y)))

func verify(p:Vector2):
    point_cell=Grid.center(p,point_cell)
    forest.stream_trees(p,point_cell,rows,host,submit)
    for cell in rows:
        var block=(Vector2(cell)/5.).floor()
        var within=(block*5.+Vector2.ONE*2.5-Vector2(point_cell)).length()<=10.41
        expect(forest.cells.has(cell)==within,"lost or doubled active tree cell")
        if not within:continue
        var live={}
        var tables=forest.cells[cell].get_meta("rendered")
        for model in tables:
            var lod=int(model.get_slice("_",1))
            for t in tables[model]:
                expect(not live.has(t.origin),"duplicate root")
                live[t.origin]=model.get_slice("_",0)+"_"+model.get_slice("_",2)
                var d=Vector2(t.origin.x,t.origin.z).distance_to(p)
                expect(lod==0 or d>27.49,"near promotion too late")
                expect(lod!=0 or d<36.51,"near promotion budget exceeded")
                expect(lod!=2 or d>43.49,"middle promotion too late")
                expect(lod==2 or d<52.51,"middle promotion budget exceeded")
        for model in rows[cell]:
            for t in rows[cell][model]:
                expect(live.get(t.origin)==model.get_slice("_",0)+"_"+model.get_slice("_",2),"missing root or changed variant")
    expect(host.get_child_count()==forest.cells.size(),"stale batch")

func _initialize():
    for x in range(-24,25):
        var cell=Vector2i(x,x/4)
        var d=cell.length_squared()
        expect(Grid.surface_lod(cell,Vector2i.ZERO)==(0 if d<=2 else (1 if d<=9 else 2)),"surface radius changed")
        add(Vector2(x*10.+.07,-.24),"pine_2_1")
        add(Vector2(x*10.+4.4,-5.),"pine_2_1")
        add(Vector2(x*10.+9.95,-.80),"willow_2_2")
    for x in range(-55,55):
        verify(Vector2(x*.7,-4.))
    var last=rebuilds
    for i in 12:verify(Vector2(54*.7,-4.))
    expect(last==rebuilds,"standing still rebuilt trees")
    for p in [Vector2(211.,3.),Vector2(-223.,-1.),Vector2(0.,-.1)]:
        verify(p)
    var foot=Vector2(-2.51,138.)
    for threshold in [0,1]:
        var start=0.
        for step in range(120,0,-1):
            var p=foot+Vector2.RIGHT*step*.5
            if Grid.tree_lod(foot,p,2)==threshold:
                start=step*.5
                break
        expect(start>0,"tier never reached")
        for i in 30:
            var p=foot+Vector2.RIGHT*(start+2.5 if i%2 else start-.1)
            expect(Grid.tree_lod(foot,p,threshold)==threshold,"detail oscillating on retreat")
        expect(Grid.tree_lod(foot,foot+Vector2.RIGHT*(start+5.),threshold)==threshold+1,"detail never released")
    print("Forest checks ",checks," failures ",errors," rebuilt ",rebuilds)
    host.free()
    quit(1 if errors else 0)
