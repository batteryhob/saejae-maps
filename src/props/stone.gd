extends "res://src/props/prop.gd"
## 소원성취돌. 어디에 있는지는 Journey의 기록이 정하고, 이 파일은 기록대로 자리와 판정을 맞춘다.

var _home: Variant = null  # 이 맵이 데이터로 가진 돌이면 원래 자리(Vector3), 다른 맵에서 온 돌이면 null


## 자리를 옮기는 일은 _apply()가 기록을 보고 한다. 여기서는 돌아갈 곳만 정한다.
func _place() -> void:
	if row.has("pos"):
		_home = map.on_floor(id, map.where(row))
	var record: Dictionary = journey.stone(id)
	if record.get("at", "") == "ground" and not map.has_floor(record["pos"]):
		journey.send_home(id)  # 저장한 뒤 지형이 바뀌어 그 자리에 바닥이 없다


func state() -> String:
	match journey.stone(id).get("at", ""):
		"carried":
			return "carried"
		"plinth":
			return "stacked"
	return "rest"


func prompt() -> String:
	return "돌 들기" if state() == "rest" and journey.carried() == "" else ""


func interact() -> void:
	journey.lift(id)


func _apply(now: String) -> void:
	set_process(now == "carried")
	_exist(now != "stacked")  # 쌓은 돌은 기단의 개수로 보인다
	if now == "carried":
		collision_layer = 0  # 손에 든 돌이 플레이어의 초점을 가로채지 않게 한다. 보이기는 한다
	elif now == "rest":
		var spot: Variant = journey.stone(id).get("pos", _home)
		if spot == null:  # 원래 자리가 다른 맵이다. 그 맵이 뜰 때 다시 만들어진다
			_exist(false)
			queue_free()
		else:
			global_transform = Transform3D(Basis.IDENTITY, spot)


func _process(_delta: float) -> void:
	global_transform = map.player.carry_point()


func _size() -> Vector2:
	return Vector2(0.3, 0.25)
