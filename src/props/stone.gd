extends "res://src/props/prop.gd"
## 소원성취돌. 어디에 있는지는 Journey의 기록이 정하고, 이 파일은 기록대로 자리와 판정을 맞춘다.
## 든 돌은 기단에 쌓거나 내려놓을 때까지 플레이어를 따라간다. 손과 허리 중 어디인지는 carry_point()가 정한다.

const HELD_SIZE := 0.35  # 바닥에 놓인 크기에 대한 비율. 손에 쥐면 지름 0.2 m 남짓이다 [가설]

var _was_dropped := false
var _home: Variant = null  # 이 맵이 데이터로 가진 돌이면 원래 자리(Vector3), 다른 맵에서 온 돌이면 null


## 원래 자리를 바닥에 맞추고, 내려놓은 돌은 기록을 지금 바닥에 맞춘다. 돌은 _apply()가 그 기록대로 놓는다.
func _place() -> void:
	if row.has("pos"):
		_home = map.on_floor(id, map.where(row))
	var record: Dictionary = journey.stone(id)
	if not record.has("pos"):
		return
	var hit: Dictionary = map.stone_floor(record["pos"])
	if hit.is_empty():
		journey.send_home(id)  # 닿지 못하는 돌로 남기지 않는다
	else:
		journey.settle_stone(id, hit["position"])  # 마루나 지형이 바뀌었으면 높이가 달라진다


# 바닥과 원래 자리는 모두 rest다. 내려놓은 돌을 돌려보낼 때는
# 상태 이름이 그대로여도 위치와 외형을 함께 갱신한다.
func refresh() -> void:
	if _was_dropped and journey.stone(id).is_empty():
		_told = ""
	super()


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
	_was_dropped = journey.stone(id).has("pos")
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
	var spot: Transform3D = map.player.carry_point()
	global_transform = spot.scaled_local(Vector3.ONE * HELD_SIZE)


func _size() -> Vector2:
	return Vector2(0.3, 0.25)
