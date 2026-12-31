extends SceneTree
func _initialize():
	for kind in ["oak","pine","birch","cherry","zelkova","hornbeam","willow","maple","gold"]:
		for v in 3:
			var sizes:=[]
			for lod in 3:
				var base="res://art/d/birch/" if kind=="birch" else "res://art/shared/plants/"
				var path=base+"%s_%d_%d.res"%[kind,lod,v]
				if not ResourceLoader.exists(path):continue
				var m=load(path)
				var extent=0.
				for i in m.get_surface_count():
					for p in m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
						extent=maxf(extent,Vector2(p.x,p.z).length())
				sizes.append(Vector2(extent,m.get_aabb().size.y))
			if sizes:print(kind,v," ",sizes)
	quit()
