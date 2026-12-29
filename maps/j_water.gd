extends RefCounted
## J 억새너울의 물길. 샘바위 밑에서 솟은 물 하나가 골바닥을 감아 어귀 바위틈으로 빠진다. 샘 위의 마른 골에는 물이 없다.
## 유량(m³/s)은 가뭄 든 가을 개울의 게임플레이 가설이다. 수위, 수심과 흐름은 실제 삼각형에서 구한다.

const PLAN := {
	"rivers": [
		{"id": "j_river1", "name": "샘내", "reaches": ["j_s1", "j_s2"], "into": ""}],
	"flows": {"j_s1": [0.05, 0.09], "j_s2": [0.09, 0.09]},
	"falls": [
		{"id": "j_fall1", "name": "어귀 바위틈", "from": "j_s1", "to": "j_s2", "wall": "", "pool": ""}],
	"pools": [
		{"id": "j_pool1", "name": "샘 웅덩이", "on": "j_s1"}],
	"fords": [
		{"id": "j_ford1", "name": "어귀 여울", "path": "j_f1", "on": ["j_s1"]},
		{"id": "j_ford2", "name": "벼랑 밑 여울", "path": "j_f1b", "on": ["j_s1"]}],
	"moved": {},
}
