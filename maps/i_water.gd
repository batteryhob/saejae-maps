extends RefCounted
## 용추물목. 하상 단면은 i_data.gd, 수면과 유효 수심은 src/geo/water.gd가 맡는다.
## docs/summer/i.md I-1~3. 유량은 게임용 가설(m³/s). 합류 지류의 유량은 Water._flow가 더한다.
const PLAN := {
	"rivers": [
		{"id": "i_river1", "name": "큰물목", "reaches": ["i_s1", "i_s2", "i_s3"], "into": ""},
		{"id": "i_river2", "name": "동편 물골", "reaches": ["i_s4", "i_s5"], "into": "i_s2", "join": "i_join1"},
		{"id": "i_river3", "name": "서편 물골", "reaches": ["i_s6", "i_s7"], "into": "i_s2", "join": "i_join2"}],
	"flows": {
		"i_s1": [0.11, 0.65], "i_s2": [0.65, 0.79], "i_s3": [1.32, 1.32],
		"i_s4": [0.04, 0.22], "i_s5": [0.22, 0.26],
		"i_s6": [0.06, 0.18], "i_s7": [0.18, 0.27]},
	"falls": [
		{"id": "i_fall1", "name": "용추 큰낙수", "from": "i_s1", "to": "i_s2", "wall": "i_w1", "pool": "i_plunge1"},
		{"id": "i_fall2", "name": "동편 비탈폭포", "from": "i_s4", "to": "i_s5", "wall": "i_w2", "pool": "i_plunge2"},
		{"id": "i_fall3", "name": "서편 어깨폭포", "from": "i_s6", "to": "i_s7", "wall": "i_w3", "pool": "i_plunge3"},
		{"id": "i_fall4", "name": "아래 물목", "from": "i_s2", "to": "i_s3", "wall": "", "pool": ""}],
	"pools": [],
	"fords": [
		{"id": "i_ford1", "name": "첫 여울", "path": "i_f2", "on": ["i_s2"]},
		{"id": "i_ford2", "name": "동편 합류 위", "path": "i_f3", "on": ["i_s5"]},
		{"id": "i_ford3", "name": "큰 소 아래", "path": "i_f3", "on": ["i_s2"]},
		{"id": "i_ford4", "name": "두 번째 관 아래", "path": "i_f6", "on": ["i_s1"]},
		{"id": "i_ford5", "name": "큰 소 위", "path": "i_f8", "on": ["i_s1"]},
		{"id": "i_ford6", "name": "동편 높은 여울", "path": "i_f10", "on": ["i_s4"]},
		{"id": "i_ford7", "name": "동편 아래 여울", "path": "i_f11", "on": ["i_s5"]},
		{"id": "i_ford8", "name": "서편 돌밭", "path": "i_f18", "on": ["i_s7"]},
		{"id": "i_ford9", "name": "서편 두 길 사이", "path": "i_f22", "on": ["i_s7"]}],
	"moved": {},
}
