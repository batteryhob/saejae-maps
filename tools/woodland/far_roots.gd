extends SceneTree
## 먼 나무(거리 2)의 줄기에 중간 나무(거리 1)의 뿌리를 단다. 뿌리마다 줄기 속, 줄기에서 막 나온 데, 땅에 닿는 데, 끝의 고리만
## 옮긴다. 막 나온 데를 빼면 벼랑 끝에서 뿌리가 모서리 속을 질러가 줄기와 떨어진 조각으로 보인다.
## 점, 법선, 색은 옮긴 그대로이고 줄기, 가지, 잎은 건드리지 않는다. 다시 돌리면 달았던 뿌리를 걷고 새로 단다.
## 모두 만들어 맞춰 본 뒤에 저장한다. 하나라도 어긋나면 까닭을 적고 아무것도 쓰지 않은 채 1로 끝난다.
## 수형의 수는 수종마다 있는 그물을 세어 안다. 세기 전에 missing()으로 빠진 그물이 없는지 본다.
## 뒤에 이름을 적으면 그 수형만 고친다. 적지 않으면 모든 수형이다.
## godot --headless --path <프로젝트의 사본> --script <이 파일> [-- pine_3 pine_4 …]
const KINDS := ["oak", "zelkova", "cherry", "gold", "maple", "pine", "hornbeam", "willow", "birch"]
const RINGS := [0, 1, 2, -1]
const COUNT := [3, 5] # 밑동 하나에서 나오는 뿌리의 수. 가장 적은 것과 많은 것
const SOIL := 0.1 # 평지에 선 그물에서 땅의 높이(m). rooting.gdshaderinc의 ROOT_SOIL과 같다
const EACH := {Mesh.ARRAY_VERTEX: 1, Mesh.ARRAY_NORMAL: 1, Mesh.ARRAY_TANGENT: 4, Mesh.ARRAY_COLOR: 1, Mesh.ARRAY_TEX_UV: 1} # 점마다 드는 칸


func _initialize() -> void:
	quit(1) # 모두 저장해야 0으로 바뀐다. 스크립트가 오류로 멎어도 1로 끝난다
	var lost := missing()
	if lost:
		push_error("빠진 그물이 있어 아무것도 저장하지 않았다 " + " ".join(lost))
		return
	var asked := OS.get_cmdline_user_args()
	var made := {}
	var wanted := 0
	for kind: String in KINDS:
		var home := "res://art/%s/%s_" % ["d/birch" if kind == "birch" else "shared/plants", kind]
		var form := 0
		while ResourceLoader.exists(home + "0_%d.res" % form):
			var path := home + "%%d_%d.res" % form
			var named := "%s_%d" % [kind, form]
			form += 1
			if asked and named not in asked:
				continue
			wanted += 1
			var fault := _graft(load(path % 0), load(path % 1), load(path % 2), made)
			if fault:
				push_error("%s %s" % [path % 2, fault])
	if wanted == 0 or wanted < asked.size() or made.size() < wanted:
		push_error("모형이 어긋나거나 없는 이름이 있어 아무것도 저장하지 않았다")
		return
	for path: String in made:
		if ResourceSaver.save(made[path], path, ResourceSaver.FLAG_COMPRESS) != OK:
			push_error("저장하지 못했다 " + path)
			return
	quit()


## 빠진 그물의 경로. 수종마다 0번부터 가장 큰 번호까지 세 거리가 모두 있어야 한다. 하나라도 빠지면 수형을 세다가 거기서 멎어
## 뒤의 번호를 말없이 건너뛴다. placement/dimensions.gd도 세기 전에 이것을 부른다. 맨 끝 번호가 세 거리째 없는 것은 알 수 없다.
static func missing() -> PackedStringArray:
	var lost := PackedStringArray()
	for kind: String in KINDS:
		var home := "res://art/%s/" % ("d/birch" if kind == "birch" else "shared/plants")
		var files := DirAccess.get_files_at(home)
		var last := 0
		for file in files:
			if file.match(kind + "_?_*.res"):
				last = maxi(last, int(file.get_basename().get_slice("_", 2)))
		for form in last + 1:
			for lod in 3:
				var file := "%s_%d_%d.res" % [kind, lod, form]
				if file not in files:
					lost.append(home + file)
	return lost


## 뿌리를 단 그물을 made에 넣는다. 모형이 어긋나면 넣지 않고 까닭을 돌려준다.
func _graft(near: ArrayMesh, mid: ArrayMesh, far: ArrayMesh, made: Dictionary) -> String:
	if not (near and mid and far):
		return "그물을 읽지 못했다"
	var from := mid.surface_get_arrays(0)
	var wood := far.surface_get_arrays(0)
	for what in Mesh.ARRAY_INDEX:
		if (from[what] != null) != EACH.has(what) or (wood[what] != null) != EACH.has(what):
			return "줄기에 든 배열이 EACH와 다르다. 배열 %d번" % what
	var roots := _roots(from)
	var whole := _roots(near.surface_get_arrays(0)).size()
	if roots.size() != whole or whole < COUNT[0] or whole > COUNT[1]:
		return "중경의 뿌리는 %d개, 근경의 뿌리는 %d개다. 같은 수로 %d~%d개여야 한다" % ([roots.size(), whole] + COUNT)
	var order := Array(wood[Mesh.ARRAY_INDEX])
	var old := _roots(wood)
	if not old.is_empty():
		var bare := old[0][0]
		if old.reduce(func(sum: int, root: PackedInt32Array) -> int: return sum + root.size(), bare) != wood[Mesh.ARRAY_VERTEX].size():
			return "걷어 낼 뿌리 뒤에 다른 조각이 있다"
		for what: int in EACH:
			wood[what] = wood[what].slice(0, bare * EACH[what])
		order = order.filter(func(i: int) -> bool: return i < bare)
	for k in roots.size():
		var rings := _rings(from, roots[k])
		if rings.is_empty():
			return "중경의 %d번 뿌리는 고리가 _rings()의 조건에 맞지 않는다" % k
		var base: int = wood[Mesh.ARRAY_VERTEX].size()
		var wide: int = rings[0].size()
		for ring: Array in rings:
			for i: int in ring:
				for what: int in EACH:
					wood[what].append_array(from[what].slice(i * EACH[what], (i + 1) * EACH[what]))
		for i in (RINGS.size() - 1) * wide:
			if i % wide != wide - 1: # 고리의 마지막 점은 첫 점과 겹친다
				order.append_array([base + i, base + i + wide, base + i + wide + 1, base + i, base + i + wide + 1, base + i + 1])
	wood[Mesh.ARRAY_INDEX] = PackedInt32Array(order)
	if _roots(wood).size() != roots.size():
		return "단 뿌리를 다시 찾지 못한다"
	var tree := ArrayMesh.new()
	for s in far.get_surface_count():
		tree.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, wood if s == 0 else far.surface_get_arrays(s))
		if tree.get_surface_count() <= s or tree.surface_get_format(s) != far.surface_get_format(s):
			return "%d번 면을 그대로 옮기지 못했다" % s
		tree.surface_set_name(s, far.surface_get_name(s))
		tree.surface_set_material(s, far.surface_get_material(s))
	print("%s 뿌리 %d 줄기의 삼각형 %d 상자 %s" % [far.resource_path.get_file(), roots.size(), order.size() / 3, "그대로" if tree.get_aabb() == far.get_aabb() else "달라짐"])
	made[far.resource_path] = tree
	return ""


## 색인으로 이어진 조각 가운데 땅속에서 끝나고 허리 아래에서 줄기에 드는 것. 그물의 첫 점이 든 조각은 줄기다.
static func _roots(wood: Array) -> Array[PackedInt32Array]:
	var at: PackedVector3Array = wood[Mesh.ARRAY_VERTEX]
	var order: PackedInt32Array = wood[Mesh.ARRAY_INDEX]
	var first := PackedInt32Array(range(at.size()))
	for i in order.size():
		var a := order[i]
		var b := order[i - i % 3]
		while first[a] != a:
			a = first[a]
		while first[b] != b:
			b = first[b]
		first[maxi(a, b)] = mini(a, b)
	var parts := {}
	for i in at.size():
		first[i] = first[first[i]]
		parts.get_or_add(first[i], []).append(i)
	parts.erase(0)
	var out: Array[PackedInt32Array] = []
	for part: Array in parts.values():
		var high := part.map(func(i: int) -> float: return at[i].y)
		if high.min() < -0.1 and high.max() < 0.9:
			out.append(PackedInt32Array(part))
	return out


## 뿌리에서 옮길 고리 넷. 한 고리는 UV의 세로가 같다. 고리마다 점의 수가 같고 끝 점이 첫 점에 겹치며, 옮길 고리가
## 차례로 낮아지고 셋째가 땅에 닿아야 한다. 어긋나면 빈 배열이다.
static func _rings(wood: Array, root: PackedInt32Array) -> Array:
	var at: PackedVector3Array = wood[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = wood[Mesh.ARRAY_TEX_UV]
	var rings := []
	for i in root:
		if rings.is_empty() or not is_equal_approx(uv[i].y, uv[rings[-1][0]].y):
			rings.append([])
		rings[-1].append(i)
	var closed := func(ring: Array) -> bool:
		return ring.size() > 3 and ring.size() == rings[0].size() and at[ring[0]].is_equal_approx(at[ring[-1]])
	if rings.size() < 4 or not rings.all(closed):
		return []
	rings = RINGS.map(func(k: int) -> Array: return rings[k])
	var low := rings.map(func(ring: Array) -> float: return ring.map(func(i: int) -> float: return at[i].y).min())
	return rings if low[0] > low[1] and low[1] > low[2] and low[2] > low[3] and low[2] < SOIL else []
