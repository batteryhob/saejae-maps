extends Node3D
## 가랑잎골 동쪽. 양안은 기존 지도와 이어지고 걸음과 조회 지점은 같은 곡선을 탄다.
const Solids = preload("res://src/geo/solids.gd")
const SAG := 5.6
const CUTS := 160

@export var map_source: GDScript:
	set(value):
		map_source = value
		if value == null or has_node(^"solid"):
			return
		var data: Dictionary = value.get_script_constant_map()["DATA"]
		for row: Dictionary in data.links:
			if row.id == "k_l2":
				Solids._attach(self, "solid", 1, row.id, "link", faces(row))


# 양끝 5%는 들머리에 얹고, 다음 2.5%에서 서서히 경사를 붙인다.
# 중앙의 포물선과 값과 기울기를 맞춘다. tools/hongye/gureum.py의 마루와 대조한다.
static func drop(u: float) -> float:
	var t := maxf(0.0, minf(u, 1.0 - u) - 0.05)
	var s := (t * t / 0.05 if t < 0.025 else t - 0.0125) / 0.4375
	return SAG * s * (2.0 - s)


func deck_drop(u: float) -> float:
	return drop(u)


static func faces(row: Dictionary) -> PackedVector3Array:
	var start: Vector3 = row.from
	var finish: Vector3 = row.to
	var axis := finish - start
	var half: float = row.w * 0.5
	var side := axis.cross(Vector3.UP).normalized()
	var points := PackedVector3Array()
	for i in CUTS + 1:
		var u := float(i) / CUTS
		var top := start.lerp(finish, u) + Vector3.DOWN * drop(u)
		var base := top + Vector3.DOWN * Solids.DECK
		points.append(top + side * half)
		points.append(top - side * half)
		points.append(base - side * (0.7 * half))
		points.append(base + side * (0.7 * half))
	var deck := Solids._loft(points, 4)
	deck.append_array(landings(row))
	return deck


static func landings(row: Dictionary) -> PackedVector3Array:
	var axis: Vector3 = row.to - row.from
	var length := axis.slide(Vector3.UP).length()
	var ahead := axis.slide(Vector3.UP) / length
	var side := ahead.cross(Vector3.UP)
	var grade := axis.y / length
	var half: float = row.w * 0.5
	var west := Transform3D(Basis(-ahead, Vector3.UP, -side), row.from)
	var east := Transform3D(Basis(ahead, Vector3.UP, side), row.to)
	var ends := west * Solids._toe(half, grade, length)
	ends.append_array(east * Solids._toe(half, -grade, length))
	return ends
