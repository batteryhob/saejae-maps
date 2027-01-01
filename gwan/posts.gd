extends Node3D
## 송곳니재 일주문. 문턱 판정은 원래 자리에 남겨 두고 길목의 두 주초와 기둥만 막는다.
const MapData = preload("res://src/map_data.gd")
const Solids = preload("res://src/geo/solids.gd")
const HALF := 4.60
const SHAFT := 0.435
const HEIGHT := 5.85
const FOOT := 0.68
const SIDES := 16
var seat: Transform3D


func _init() -> void:
	for row: Dictionary in MapData.of("c").solids:
		if row.id != "c_posts":
			continue
		var left := Solids.pose(row.at[0])
		var right := Solids.pose(row.at[1])
		seat = Transform3D(left.basis, (left.origin + right.origin) * 0.5)
		var faces := PackedVector3Array()
		for x: float in [-HALF, HALF]:
			var rings := PackedVector3Array()
			for ring: Vector2 in [Vector2(-0.65, FOOT), Vector2(0.45, FOOT), Vector2(0.45, SHAFT), Vector2(HEIGHT, SHAFT)]:
				for i in SIDES:
					var v := Vector2.from_angle(i * TAU / SIDES)
					var r := FOOT / maxf(absf(v.x), absf(v.y)) if ring.y == FOOT else SHAFT
					rings.append(Vector3(x + v.x * r, ring.x, v.y * r))
			faces.append_array(seat * Solids._loft(rings, SIDES))
		Solids._attach(self, "solid", 1, row.id, row.kind, faces)
		return
