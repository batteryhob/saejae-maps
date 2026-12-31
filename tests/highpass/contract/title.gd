extends "probe.gd"
## 제목 화면에서 4·5스테이지를 고르고 새로 시작한다. 실제 main.tscn과 입력을 쓴다.
## --case=absent4 또는 absent5에서 빠진 맵을 선택하면 그 프로세스는 종료값 2로 끝나야 한다.

const PLACES := {4: ["3관", "강철이전", "강철이등"], 5: ["산신들의 놀이터", "학주전", "새들도 못 넘는 하늘"]}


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
	if option("case") in ["absent4", "absent5"]:
		if option("case") == "absent5":
			await _turn("ui_right")
			await _seen(5)
		await tap("ui_accept")
		await ticks(60)
		expect(false, "필수 맵이 빠졌는데도 계속 실행된다")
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
