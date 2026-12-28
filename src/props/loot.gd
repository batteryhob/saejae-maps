extends "res://src/props/prop.gd"
## 줍는 물건. 가방과 쓰임은 본편 몫이고 여기서는 주웠다는 기록만 남긴다. pos에 돌출부 id를 쓸 수 있다.
## 치마(skirt)는 2스테이지에 하나뿐인 부탁받은 물건이다. 같은 기록을 쓰고 부르는 말과 대역만 다르다.

const WORDS := {  # item → [할 수 있는 일, 챙긴 뒤의 말]
	"gotgam": ["줍기", "곶감을 챙겼다."],
	"herb": ["줍기", "약초를 챙겼다."],
	"sansam": ["줍기", "산삼을 챙겼다."],
	"skirt": ["성황신의 치마 챙기기", "성황신의 잃어버린 치마를 챙겼다. 성황신전 입구로 가져가자."],
	"trace_g": ["물가의 흔적 살피기", "자갈밭에 물고기가 지나간 자국이 있다."],
	"trace_h": ["젖은 바위 살피기", "바위틈에 커다란 비늘이 끼어 있다."],
	"trace_i": ["급류의 흔적 살피기", "거센 물살을 거슬러 오른 흔적이 2관 쪽으로 이어진다."],
}
const TRACES := ["trace_g", "trace_h", "trace_i"]
const ONLY := {"skirt": ["d_skirt", "e_skirt", "f_skirt"],
	"trace_g": ["g_trace"], "trace_h": ["h_trace"], "trace_i": ["i_trace"]}  # 스테이지에 하나뿐인 item → 쓸 수 있는 id. 어느 맵에 둘지는 맵 데이터가 정한다


## 하나뿐인 물건을 챙겼는가. Journey의 taken이 유일한 기록이고, 관문도 따로 적지 않고 여기에 묻는다.
static func holds(keeper: Node, item: String) -> bool:
	for one: String in ONLY.get(item, []):
		if keeper.marked("taken", one):
			return true
	return false


## 하나뿐인 물건은 어느 id로 챙겼든 다시 놓이지 않는다. 데이터에서 다른 맵으로 옮긴 뒤 예전 저장을 이어도 두 번 줍지 못한다.
func state() -> String:
	return "taken" if journey.marked("taken", id) or holds(journey, row["item"]) else "there"


func prompt() -> String:
	return WORDS[row["item"]][0] if state() == "there" else ""


func interact() -> void:
	if state() == "there" and journey.mark("taken", id):
		var item: String = row["item"]
		var message: String = WORDS[item][1]
		if item in TRACES:
			var count := 0
			for trace: String in TRACES:
				if holds(journey, trace):
					count += 1
			message += "  왕꾸구리 흔적 %d/3" % count
			if count == TRACES.size():
				message += "  2관으로 가자."
		journey.tell(message)


func _apply(now: String) -> void:
	_exist(now == "there")
