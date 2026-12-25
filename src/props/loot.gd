extends "res://src/props/prop.gd"
## 줍는 물건. 가방과 쓰임은 본편 몫이고 여기서는 주웠다는 기록만 남긴다. pos에 돌출부 id를 쓸 수 있다.

const NAMES := {"gotgam": "곶감을", "herb": "약초를", "sansam": "산삼을"}


func state() -> String:
	return "taken" if journey.marked("taken", id) else "there"


func prompt() -> String:
	return "줍기" if state() == "there" else ""


func interact() -> void:
	if journey.mark("taken", id):
		journey.tell("%s 챙겼다." % NAMES[row["item"]])


func _apply(now: String) -> void:
	_exist(now == "there")
