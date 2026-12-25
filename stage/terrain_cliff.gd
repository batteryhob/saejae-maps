extends RefCounted
## One cliff from the stage data: where its wall runs, how tall it is, and which way it faces.

const BATTER := 0.08  # wall lean, metres back per metre up
const LIP := 0.25  # how far the lip stands proud of the lean
const STEP_UP := 2.4  # a wall this low can be climbed anywhere without ledges
## Rows of the ground strip, in metres behind the leaning wall top. It must span two grid
## diagonals (4.27 m at a 1.5 m cell). The last row is buried.
const CAP := [-LIP, 0.1, 1.1, 2.2, 3.3, 4.4, 5.7]

var id := ""
var foot := PackedVector3Array()
var top := PackedFloat32Array()
var ledges := PackedVector4Array()
var at := PackedFloat32Array()  # metres along foot, per vertex
var out := PackedVector3Array()  # outward, per vertex
var box := Rect2()
var tall := 0.0
var climb := Vector2.ZERO  # stretch of foot meant for climbing; the rest is a barrier

# Filled by the height solver.
var nodes := PackedInt32Array()  # grid nodes near the wall
var spots := PackedVector4Array()  # locate() for each of them
var columns := PackedFloat32Array()  # metres along foot, per mesh column
var cap := PackedVector3Array()  # ground strip over the lip, CAP.size() per column


func _init(item: Dictionary) -> void:
	id = item["id"]
	foot = item["foot"]
	top = item["top"]
	ledges = item.get("ledges", PackedVector4Array())
	box = Rect2(foot[0].x, foot[0].z, 0.0, 0.0)
	var last := foot.size() - 1
	var along := 0.0
	for i in last + 1:
		var ahead := _level(foot[mini(i + 1, last)] - foot[i])
		var behind := _level(foot[i] - foot[maxi(i - 1, 0)])
		along += behind.length()
		at.append(along)
		out.append((ahead.normalized() + behind.normalized()).cross(Vector3.UP).normalized())
		box = box.expand(Vector2(foot[i].x, foot[i].z))
		tall = maxf(tall, top[i] - foot[i].y)
	climb = item.get("climb", Vector2(0.0, along if ledges.size() > 0 or tall <= STEP_UP else 0.0))


func length() -> float:
	return at[at.size() - 1]


func base(u: float) -> Vector3:
	var s := _spot(u)
	return foot[int(s.x)].lerp(foot[int(s.x) + 1], s.y)


func lip(u: float) -> float:
	var s := _spot(u)
	return lerpf(top[int(s.x)], top[int(s.x) + 1], s.y)


func outward(u: float) -> Vector3:
	var s := _spot(u)
	return out[int(s.x)].lerp(out[int(s.x) + 1], s.y).normalized()


## Signed metres from the foot line (positive behind the wall), metres along it, foot Y, lip Y.
func locate(x: float, z: float) -> Vector4:
	var best := INF
	var seg := 0
	var t := 0.0
	for i in foot.size() - 1:
		var a := foot[i]
		var ex := foot[i + 1].x - a.x
		var ez := foot[i + 1].z - a.z
		var k := clampf(((x - a.x) * ex + (z - a.z) * ez) / maxf(ex * ex + ez * ez, 0.0001), 0.0, 1.0)
		var dx := x - a.x - ex * k
		var dz := z - a.z - ez * k
		var d := dx * dx + dz * dz
		if d < best:
			best = d
			seg = i
			t = k
	var p := foot[seg].lerp(foot[seg + 1], t)
	var n := out[seg].lerp(out[seg + 1], t)
	var gap := sqrt(best)
	if (x - p.x) * n.x + (z - p.z) * n.z > 0.0:
		gap = -gap
	return Vector4(gap, lerpf(at[seg], at[seg + 1], t), p.y, lerpf(top[seg], top[seg + 1], t))


func _spot(u: float) -> Vector2:
	var i := 0
	while i < at.size() - 2 and u > at[i + 1]:
		i += 1
	return Vector2(i, clampf((u - at[i]) / maxf(at[i + 1] - at[i], 0.001), 0.0, 1.0))


static func _level(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
