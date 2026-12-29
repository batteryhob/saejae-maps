extends RefCounted
## A 감돌벼루의 물길. 너럭 북쪽 바위 밑에서 솟은 물 하나가 윗골 가장자리를 돌아 감돌폭포로 떨어지고, 벼루 밑을 지나 사태 발치의 바위틈으로 스민다.
## 유량(m³/s)은 게임플레이 가설이다. 수위, 수심과 흐름은 실제 삼각형에서 구한다.

const PLAN := {
	"rivers": [
		{"id": "a_river1", "name": "감돌내", "reaches": ["a_f29", "a_f28"], "into": ""}],
	# 맵 밖으로 나가지 않고 땅속으로 스미는 끝 구간. 적지 않으면 맵 경계까지 산을 뚫고 늘어난다
	"sinks": ["a_f28"],
	"flows": {"a_f29": [0.05, 0.07], "a_f28": [0.07, 0.09]},
	"falls": [
		{"id": "a_fall1", "name": "감돌폭포", "from": "a_f29", "to": "a_f28", "wall": "a_w1", "pool": "a_plunge1"}],
	"pools": [],
	"fords": [
		{"id": "a_ford1", "name": "폭포소 여울", "path": "a_f3", "on": ["a_f28"]},
		{"id": "a_ford2", "name": "벼루 밑 여울", "path": "a_f5", "on": ["a_f28"]},
		{"id": "a_ford3", "name": "벼랑길 여울", "path": "a_f8", "on": ["a_f29"]}],
	"moved": {},
}
