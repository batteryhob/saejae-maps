extends SceneTree
const FarRoots:=preload("../far_roots.gd") # 빠진 그물을 찾는 검사를 함께 쓴다
func _initialize():
	quit(1) # 모두 재야 0으로 바뀐다
	var lost:=FarRoots.missing()
	if lost:
		push_error("빠진 그물이 있어 재지 않았다 "+" ".join(lost))
		return
	for kind in ["oak","pine","birch","cherry","zelkova","hornbeam","willow","maple","gold"]:
		var base="res://art/d/birch/" if kind=="birch" else "res://art/shared/plants/"
		var v:=-1
		while ResourceLoader.exists(base+"%s_0_%d.res"%[kind,v+1]): # 수형의 수는 있는 그물을 세어 안다
			v+=1
			var sizes:=[]
			for lod in 3:
				var m=load(base+"%s_%d_%d.res"%[kind,lod,v])
				var extent=0.
				for i in m.get_surface_count():
					for p in m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
						extent=maxf(extent,Vector2(p.x,p.z).length())
				sizes.append(Vector2(extent,m.get_aabb().size.y))
			print(kind,v," ",sizes)
	quit()
