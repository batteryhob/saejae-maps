extends SceneTree
# Diagnostic only. Distinguish interpolated raw bank geometry from wet API coverage.
const Ground = preload("res://src/geo/ground.gd")
const Wall = preload("res://src/geo/wall.gd")
const Water = preload("res://src/geo/water.gd")
const NEAR = Water.BESIDE
const FAR = Water.FINE + NEAR
const OUTER = [0.30,0.75,1.50,3.00,6.00]
var ground
var water
var handle

func flat(pt):
    return Vector2(pt.x,pt.z)

func _initialize():
    var args = OS.get_cmdline_user_args()
    for field in args[1]:
        inspect(field,args[0])
    quit()

func inspect(field,out):
    var path = "res://maps/%s_data.gd" % field
    var plan_path = "res://maps/%s_water.gd" % field
    var data=load(path).DATA
    var plan=load(plan_path).PLAN
    ground=Ground.new()
    ground.setup(data)
    var walls={}
    for row in data.walls:
        var wall=Wall.new()
        wall.setup(row)
        walls[row.id]=wall
    water=Water.new()
    water.setup(data,ground,walls,plan)
    var result={"field":field,"sha":{},"walls":{},"falls":{},"reaches":{}}
    for file in [path,plan_path,"res://src/geo/ground.gd","res://src/geo/wall.gd","res://src/geo/water.gd"]:
        result.sha[file]=FileAccess.get_sha256(file)
    for row in data.walls:
        result.walls[row.id]=row.line
    for fall in water.falls():
        result.falls[fall.id]={"from":fall.from,"to":fall.to,"wall":fall.wall,"width":fall.width,
            "top":[fall.top.x,fall.top.y,fall.top.z],"foot":[fall.foot.x,fall.foot.y,fall.foot.z]}
    handle=FileAccess.open(out.path_join(field+"-edge.jsonl"),FileAccess.WRITE)
    for river in water.rivers():
        for id in river.reaches:
            var rows=water.sections(id)
            var stats={"count":rows.size(),"last_run":rows[-1].run,"centre_end":str(rows[-1].center),"sides":{}}
            for side in ["right","left"]:
                stats.sides[side]=bank(rows,id,side)
            result.reaches[id]=stats
            print(id," ",stats.sides)
    handle.close()
    FileAccess.open(out.path_join(field+".json"),FileAccess.WRITE).store_string(JSON.stringify(result,"  ",true,true))
    print("done ",field)

func bank(rows,id,side):
    var stats={"samples":0,"length":0.0,"overlap":0.0,"candidates":0.0,"dry_out_m":0.0}
    var index=0
    for n in rows.size()-1:
        var a=rows[n]
        var b=rows[n+1]
        var p0=flat(a[side])
        var p1=flat(b[side])
        var length=p0.distance_to(p1)
        if length<1.e-4:
            continue
        var outward=(p1-p0).orthogonal().normalized()
        if outward.dot(flat(a.center)+flat(b.center)-p0-p1)>0.0:
            outward=-outward
        var parts=maxi(4,ceili(length/NEAR))
        var share=length/parts
        stats.length+=length
        stats.samples+=parts
        for k in parts:
            index+=1
            var t=(k+0.5)/parts
            var p=p0.lerp(p1,t)
            var up=lerpf(a.surface,b.surface,t)
            var q=p+outward*NEAR
            var y=ground.height(q.x,q.y)
            if up-y<=Water.HANG:
                continue
            var cover=water._cover(q)
            if not cover.is_empty() and y<cover[0]:
                stats.overlap+=share
                continue
            stats.candidates+=share
            var run=lerpf(a.run,b.run,t)
            var wet_in=water.at(p.x-outward.x*NEAR,p.y-outward.y*NEAR)
            var near=water.at(q.x,q.y)
            var info={"reach":id,"bank":side,"run":run,"i":index,"n":n,"m":share,"x":p.x,"z":p.y,
                "nx":outward.x,"nz":outward.y,"up":up,"edge_gap":up-ground.height(p.x,p.y),"gap5":up-y,
                "in":brief(wet_in),"near":brief(near),"outer":[]}
            # Sample for a local lip or raised shelf between the bank and each outside point.
            var min_gap=info.edge_gap
            var prev=0
            for dist in OUTER:
                var count=roundi(dist/NEAR)
                for j in range(prev+1,count+1):
                    var probe=p+outward*(j*NEAR)
                    min_gap=minf(min_gap,up-ground.height(probe.x,probe.y))
                prev=count
                var r=p+outward*dist
                var actual=water.at(r.x,r.y)
                var gap=up-ground.height(r.x,r.y)
                var dry=not actual.get("wet",false)
                if dist==FAR and dry:
                    stats.dry_out_m+=share
                var f=""
                if dry and gap>0:
                    f=ground.floor_at(r.x,r.y)
                info.outer.append({"m":dist,"gap":gap,"min":min_gap,"floor":f,"water":brief(actual)})
                if min_gap<0.0 or not dry:
                    break
            handle.store_line(JSON.stringify(info))
    return stats

func brief(a):
    if a.is_empty():
        return {}
    return {"wet":a.wet,"reach":a.reach,"kind":a.kind,"y":a.surface,"depth":a.depth,"shore":a.shore}
