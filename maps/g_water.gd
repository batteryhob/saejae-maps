extends RefCounted
## G 물안개골. 두 지류의 유량은 합류한 다음 구간에 더한다.
## 계획 유량(m³/s)은 가설이다. 물길의 실제 폭과 수심은 Water가 삼각형에서 얻는다.

const PLAN := {
	"rivers": [
		{"id": "g_river1", "name": "물안개천", "reaches": ["g_s1", "g_s2", "g_s3", "g_s4", "g_s5"], "into": ""},
		{"id": "g_river2", "name": "서쪽 돌골", "reaches": ["g_s6", "g_s7"], "into": "g_s2", "join": "g_join1"},
		{"id": "g_river3", "name": "동쪽 샛골", "reaches": ["g_s8", "g_s9"], "into": "g_s3", "join": "g_join2"}],
	"flows": {
		"g_s1": [0.06, 0.18], "g_s2": [0.18, 0.24], "g_s3": [0.34, 0.36], "g_s4": [0.48, 0.50], "g_s5": [0.50, 0.50],
		"g_s6": [0.035, 0.08], "g_s7": [0.08, 0.10], "g_s8": [0.045, 0.09], "g_s9": [0.09, 0.12]},
	"falls": [
		{"id": "g_fall1", "name": "안개폭포", "from": "g_s1", "to": "g_s2", "wall": "g_w1", "pool": "g_plunge1"},
		{"id": "g_fall2", "name": "돌골폭포", "from": "g_s6", "to": "g_s7", "wall": "g_w2", "pool": "g_plunge2"},
		{"id": "g_fall3", "name": "샛골폭포", "from": "g_s8", "to": "g_s9", "wall": "g_w3", "pool": "g_plunge3"},
		{"id": "g_fall4", "name": "아래 바위틈", "from": "g_s4", "to": "g_s5", "wall": "", "pool": ""}],
	"pools": [
		{"id": "g_pool1", "name": "윗굽이 소", "on": "g_s2"},
		{"id": "g_pool2", "name": "두 지류 사이 소", "on": "g_s3"}],
	"fords": [
		{"id": "g_ford1", "name": "들머리 여울", "path": "g_f1", "on": ["g_s4"]},
		{"id": "g_ford2", "name": "샛골 여울", "path": "g_f2", "on": ["g_s9"]},
		{"id": "g_ford3", "name": "자갈밭 여울", "path": "g_f3", "on": ["g_s4"]},
		{"id": "g_ford4", "name": "돌골 여울", "path": "g_west", "on": ["g_s7"]},
		{"id": "g_ford5", "name": "가운뎃여울", "path": "g_weir", "on": ["g_s2"]},
		{"id": "g_ford6", "name": "등성이 여울", "path": "g_f7", "on": ["g_s1"]},
		{"id": "g_ford7", "name": "돌골 윗여울", "path": "g_stone", "on": ["g_s6"]}],
	"moved": {},
}
