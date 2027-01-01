extends SceneTree
const KINDS:=["oak","pine","birch","cherry","zelkova","hornbeam","willow","maple","gold"]
func _initialize():
	quit(1) # 모두 재야 0으로 바뀐다
	var lost:=missing()
	if lost:
		push_error("빠진 그물이 있어 재지 않았다 "+" ".join(lost))
		return
	for kind in KINDS:
		var base=home(kind)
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


static func home(kind:String)->String:
	return "res://art/d/birch/" if kind=="birch" else "res://art/shared/plants/"

## 빠진 그물의 경로. 수종마다 0번부터 가장 큰 번호까지 세 거리가 모두 있어야 한다. 하나라도 빠지면 수형을 세다가 거기서 멎어
## 뒤의 번호를 말없이 건너뛴다. 맨 끝 번호가 세 거리째 없는 것은 알 수 없다.
static func missing()->PackedStringArray:
	var lost:=PackedStringArray()
	for kind:String in KINDS:
		var files:=DirAccess.get_files_at(home(kind))
		var last:=0
		for file in files:
			if file.match(kind+"_?_*.res"):
				last=maxi(last,int(file.get_basename().get_slice("_",2)))
		for form in last+1:
			for lod in 3:
				var file:="%s_%d_%d.res"%[kind,lod,form]
				if file not in files:
					lost.append(home(kind)+file)
	return lost
