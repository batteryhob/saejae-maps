extends RefCounted
## 지은 것의 발자리. 숲과 풀을 심는 grove.gd와 D의 field.gd가 맵을 열 때 한 번 모으고, 심을 때마다 묻는다.
##
## 조각의 그림(Skin)이나 그 바로 밑의 노드가 아래 함수를 내놓으면 심는 쪽을 고치지 않아도 식생이 비켜선다.
## 하나만 내놓아도 되고, 없으면 지나친다.
##
##   reserves_tree_root(world: Vector3) -> bool
##       참이면 그 자리에 나무와 바위의 밑동을 두지 않는다. world는 활착 보정까지 마친 실제 자리다.
##
##   clear_floor_plants(tables: Dictionary, starts: Dictionary, removed: Dictionary, tile := Rect2()) -> void
##       바닥을 뚫고 나올 포기를 배열에서 지운다. tables는 "종_정밀도_변형" → [Transform3D]다.
##       starts는 근경에만 서는 뒷부분의 첫 번호이므로, 그 앞에서 지운 만큼 줄인다. removed에는 종마다 뺀 수를 더한다.
##       tile은 이번에 심는 칸(XZ, m)이다. 넓이가 0이면 맵 전체다.
##       조각은 비울 자리의 모양과 종만 정한다. 칸이 가까운지는 near로 묻고, 배열은 thin으로 고친다.
##
## 관목은 장부(art/shared/shrubs/plant/<맵>.json)의 자리에 그대로 선다. 여기서 빼지 않고 겹치는 줄을 옮긴다.

# 낮은 풀과 떨기. 나무와 돌은 건드리지 않을 조각이 thin에 이 목록을 준다.
const FLOOR_PLANTS := ["grass", "silver", "reed", "fern", "clubmat", "rockfern", "azalea", "rhodo", "hosta", "daylily", "flower", "yellow", "berry"]

var _roots: Array[Node] = []
var _floors: Array[Node] = []


## 조각이 모두 선 뒤(playable)에 부른다.
func _init(stage: Node) -> void:
	for piece: Node in stage.get_tree().get_nodes_in_group(&"piece"):
		var skin := piece.get_node_or_null(^"Skin") if stage.is_ancestor_of(piece) else null
		if skin == null:
			continue
		for node: Node in [skin] + skin.get_children():
			if node.has_method(&"reserves_tree_root"):
				_roots.append(node)
			if node.has_method(&"clear_floor_plants"):
				_floors.append(node)


func takes(world: Vector3) -> bool:
	for node in _roots:
		if node.reserves_tree_root(world):
			return true
	return false


func clear(tables: Dictionary, starts: Dictionary, removed: Dictionary, tile := Rect2()) -> void:
	for node in _floors:
		node.clear_floor_plants(tables, starts, removed, tile)


## tile을 사방으로 reach(m) 넓히면 at이 드는지. 맵 전체를 심을 때는 늘 참이다.
static func near(tile: Rect2, at: Vector3, reach: float) -> bool:
	return not tile.has_area() or tile.grow(reach).has_point(Vector2(at.x, at.z))


## covers(뿌리)가 참인 포기를 지우고 starts와 removed를 맞춘다. kinds가 비어 있으면 모든 종을 본다.
static func thin(tables: Dictionary, starts: Dictionary, removed: Dictionary, covers: Callable, kinds := []) -> void:
	for key: String in tables.keys():
		var kind := key.get_slice("_", 0)
		if kinds and kind not in kinds:
			continue
		var poses: Array = tables[key]
		for i in range(poses.size() - 1, -1, -1):
			if not covers.call(poses[i].origin):
				continue
			poses.remove_at(i)
			if i < starts.get(key, 0):
				starts[key] -= 1
			removed[kind] = removed.get(kind, 0) + 1
		if poses.is_empty():
			tables.erase(key)
			starts.erase(key)
