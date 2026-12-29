extends "probe.gd"
## 제목 화면에서 4·5스테이지를 고르고 새로 시작한다. 실제 main.tscn과 입력을 쓴다.
## --case=absent는 J~O가 아직 없는 사본이다. 고를 수는 있고, 시작하면 알리고 제목에 남아야 한다.

const PLACES := {4: ["3관", "강철이전", "강철이등"], 5: ["산신들의 놀이터", "학주전", "새들도 못 넘는 하늘"]}
const FIRST := {4: "j", 5: "m"}


func _test() -> void:
	await open_title()
	await _seen(1)
	for stage: int in [2, 3, 4, 5]:
		await _turn("ui_right" if stage % 2 == 0 else "move_right")
		await _seen(stage)
	await _turn("ui_right")
	await _seen(5)  # 끝에서 멈춘다
	await _turn("move_left")
	await _seen(4)
	if option("case") == "absent":
		await _absent(4)
		await _turn("ui_right")
		await _absent(5)
		await _turn("move_left")
		await _seen(4)
		return
	await tap("ui_accept")
	expect(await arrived(0) and arrivals.back() == ["j", "start"], "4스테이지를 새로 시작하면 J의 출발점이다: %s" % [arrivals])
	expect(world != null and world.data["map"] == "j" and journey.stage == 4, "4스테이지의 진행으로 연다")
	expect(not journey.choose_stage(5) and journey.stage == 4, "맵이 열린 뒤에는 스테이지를 바꾸지 않는다")
	expect(not journey.has_save(), "시작만으로는 저장하지 않는다")


## 위아래와 좌우 입력이 이웃한 틱에 들어오면 한 번으로 친다. 넉넉히 사이를 둔다.
func _turn(action: String) -> void:
	await tap(action)
	await ticks(8)


## 화면에 보이는 것이 고른 스테이지와 맞는가. 저장이 없으므로 이어하기는 꺼져 있고 새로 시작이 골라져 있다.
func _seen(stage: int) -> void:
	await ticks(2)
	var title := current_scene
	expect(journey.stage == stage and title._stage_name.text == "%d스테이지 탐험맵" % stage, "제목에 %d스테이지: %s" % [stage, title._stage_name.text])
	for place: String in PLACES.get(stage, []):
		expect(place in title._places.text, "%d스테이지의 지명 %s: %s" % [stage, place, title._places.text])
	expect(title._places.text != "", "%d스테이지의 지명이 있다" % stage)
	expect(title._arrows[0].disabled == (stage == 1) and title._arrows[1].disabled == (stage == 5), "%d스테이지의 화살표" % stage)
	expect(title._buttons[0].disabled and title._picked == 1, "%d스테이지 새로 시작이 골라져 있다" % stage)


func _absent(stage: int) -> void:
	await _seen(stage)
	notes.clear()
	await tap("ui_accept")
	await ticks(60)
	expect(notes == (["이 길은 아직 이어지지 않았다."] as Array[String]), "%d스테이지: 아직 없다고 알린다: %s" % [stage, notes])
	expect(arrivals.is_empty() and travels.is_empty() and not journey.traveling and journey.stage == stage, "%d스테이지: 제목에 남는다" % stage)
	expect(current_scene._message.text == "이 길은 아직 이어지지 않았다.", "%d스테이지: 제목에 적는다" % stage)
