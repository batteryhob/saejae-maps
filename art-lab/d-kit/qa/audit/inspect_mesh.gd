extends SceneTree
# Reads imported Godot resources. No scene changes or GPU render.
const MapData := preload("res://maps/d_data.gd")
const Wall := preload("res://src/geo/wall.gd")
const Solids := preload("res://src/geo/solids.gd")
const SOURCES := ["res://plants","res://art/d/looks","res://art/d/stone","res://art/d/reed","res://art/d/birch"]
var faults := []
var retained: Array[Resource] = []

func coords(v:Vector3)->Array:
    return [snappedf(v.x,0.00001),snappedf(v.y,0.00001),snappedf(v.z,0.00001)]

func inspect(location:String)->Dictionary:
    var mesh=load(location)
    if not mesh is ArrayMesh or mesh.get_surface_count()==0:
        faults.append("Not an ArrayMesh with surfaces: "+location)
        return {}
    retained.append(mesh)
    var size_m:=coords(mesh.get_aabb().size)
    var digest:=HashingContext.new()
    digest.start(HashingContext.HASH_SHA256)
    var surfaces=[]
    var triangles:=0
    var vertices:=0
    for i in mesh.get_surface_count():
        var section=mesh.surface_get_arrays(i)
        var points:PackedVector3Array=section[Mesh.ARRAY_VERTEX]
        var n_points=points.size()
        var indexed=section[Mesh.ARRAY_INDEX]!=null
        var n_indices=section[Mesh.ARRAY_INDEX].size() if indexed else 0
        var elements=n_indices if n_indices>0 else n_points
        if mesh.surface_get_primitive_type(i)!=Mesh.PRIMITIVE_TRIANGLES or elements<=0 or elements%3!=0:
            faults.append("Non-triangle or empty surface: %s %d"%[location,i])
            continue
        if indexed:
            for index in section[Mesh.ARRAY_INDEX]:
                if index<0 or index>=n_points:
                    faults.append("Invalid index: %s %d"%[location,i])
                    break
        for position in points:
            if not position.is_finite():
                faults.append("Non-finite vertex: %s %d"%[location,i])
                break
        digest.update(PackedInt32Array([n_points,n_indices]).to_byte_array())
        digest.update(points.to_byte_array())
        if indexed:digest.update(section[Mesh.ARRAY_INDEX].to_byte_array())
        var point_hash=HashingContext.new()
        point_hash.start(HashingContext.HASH_SHA256)
        point_hash.update(points.to_byte_array())
        var mat=mesh.surface_get_material(i)
        if not mat:
            faults.append("Missing material: %s %d"%[location,i])
        elif mat is ShaderMaterial and mat.shader==null:
            faults.append("Missing shader: %s %d"%[location,i])
        elif mat is ShaderMaterial:
            mat.shader.get_shader_uniform_list()
        var mat_path=mat.resource_path if mat else ""
        if mat and mat_path.is_empty(): mat_path="embedded"
        vertices+=n_points
        triangles+=int(elements/3)
        surfaces.append({"name":mesh.surface_get_name(i),"vertices":n_points,"triangles":int(elements/3),"material":mat_path,"vertex_hash":point_hash.finish().hex_encode()})
    return {"path":location,"size_m":size_m,"vertices":vertices,"triangles":triangles,"surfaces":surfaces,"geometry_hash":digest.finish().hex_encode()}

func map_summary():
    var walls=[]
    var props=[]
    var carry=[]
    var solids=[]
    for wall in MapData.DATA.walls:
        var bucket={}
        for relief in wall.get("relief",[]):
            bucket[relief.kind]=bucket.get(relief.kind,0)+1
        var geometry=Wall.new()
        geometry.setup(wall)
        var holder=Node3D.new()
        geometry.build(holder)
        var counts={}
        for body in holder.get_children():
            counts[str(body.name)]=int(body.get_child(0).shape.get_faces().size()/3)
        holder.free()
        walls.append({"id":wall.id,"collision_triangles":counts,"relief":bucket,"slick_count":wall.get("slick",[]).size()})
    for prop in MapData.DATA.props:
        if prop.kind in ["kickrock","stone"]:
            var which=props if prop.kind=="kickrock" else carry
            which.append({"id":prop.id,"position_m":coords(prop.pos) if prop.pos is Vector3 else prop.pos})
    for solid in MapData.DATA.solids:
        var entry={"id":solid.id,"kind":solid.kind,"size_m":coords(solid.size),"count":solid.at.size(),"xyz_yaw":solid.at}
        if solid.kind=="boulder":
            var holder=Node3D.new()
            Solids.build(solid,holder)
            entry["collision_triangles"]=int(holder.get_node("solid").get_child(0).shape.get_faces().size()/3)
            holder.free()
        solids.append(entry)
    return {"map":MapData.DATA.map,"walls":walls,"kickrock":props,"carried_stone":carry,"solids":solids}

func _initialize():
    var args=OS.get_cmdline_user_args()
    if args.size()!=1:
        quit(2)
        return
    var found=[]
    for directory in SOURCES:
        if not DirAccess.dir_exists_absolute(directory):continue
        for filename in DirAccess.get_files_at(directory):
            if filename.ends_with(".res"):found.append(inspect(directory.path_join(filename)))
    for fault in faults:push_error(fault)
    if not faults.is_empty() or found.is_empty():
        quit(1)
        return
    var report={"version":Engine.get_version_info().string,"meshes":found,"map":map_summary()}
    var output=FileAccess.open(args[0], FileAccess.WRITE)
    if output==null:
        quit(3)
        return
    output.store_string(JSON.stringify(report,"",true,true))
    output.close()
    quit(0)
