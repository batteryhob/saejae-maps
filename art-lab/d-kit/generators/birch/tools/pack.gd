extends SceneTree
# Bake portable ArrayMesh files once so the playable scene has no Python dependency.
func _initialize():
	var mats: Dictionary={}
	var keys=["bark","oak"]
	for k in keys:
		mats[k]=load("res://art/d/birch/"+("birch_bark" if k=="bark" else "birch")+".tres")
	var total:=0
	for file in DirAccess.get_files_at("res://mesh"):
		if not file.ends_with(".bin"): continue
		var f:=FileAccess.open("res://mesh/"+file,FileAccess.READ)
		var mesh:=ArrayMesh.new()
		for s in f.get_32():
			var length:=f.get_32()
			var count:=f.get_32()
			var indices:=f.get_32()
			var key:=f.get_buffer(length).get_string_from_ascii()
			var a:=f.get_buffer(count*11*4).to_float32_array()
			var b:=f.get_buffer(indices*4).to_int32_array()
			var p:=PackedVector3Array()
			var uv:=PackedVector2Array()
			var n:=PackedVector3Array()
			var color:=PackedColorArray()
			for i in count:
				var j:=i*11
				p.append(Vector3(a[j],a[j+1],a[j+2]))
				n.append(Vector3(a[j+3],a[j+4],a[j+5]))
				uv.append(Vector2(a[j+6],a[j+7]))
				color.append(Color(a[j+8],a[j+9],a[j+10]))
			var arrays=[]
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX]=p
			arrays[Mesh.ARRAY_NORMAL]=n
			arrays[Mesh.ARRAY_TEX_UV]=uv
			arrays[Mesh.ARRAY_COLOR]=color
			arrays[Mesh.ARRAY_INDEX]=b
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			mesh.surface_set_name(s,"birch_bark" if key=="bark" else "birch")
			mesh.surface_set_material(s,mats[key])
		if ResourceSaver.save(mesh,"res://art/d/birch/"+file.get_basename()+".res",ResourceSaver.FLAG_COMPRESS)!=OK:
			quit(1)
			return
		total+=1
	print("Baked ",total)
	quit(0 if total==9 else 1)
