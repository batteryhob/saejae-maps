extends RefCounted
## D 너럭여울의 물길 계획. 데이터에서 셈해 낼 수 없는 것만 적는다. 어느 stream 바닥이 어느 강의 몇 번째 구간인지, 얼마나 흐르는지, 어디서 떨어지고 어디로 건너는지다.
## 자리와 폭은 d_data.gd에 있고, 하상과 수면과 수심은 src/geo/water.gd가 실제 지면에서 셈한다. 게임 규칙은 이 파일을 읽지 않는다.
## 근거는 docs/hydro/evidence.md에 있다. 유량은 모두 [가설]이다. 이미 넘긴 id는 바꾸지 않는다.

const PLAN := {
	# reaches는 상류에서 하류로. into는 물을 받는 구간이고 맵 밖으로 나가면 비운다
	"rivers": [
		{"id": "d_river1", "name": "본류", "reaches": ["d_s4", "d_s5", "d_s6", "d_s7", "d_s8"], "into": ""},
		{"id": "d_river2", "name": "서쪽 지류", "reaches": ["d_s3"], "into": "d_s7", "join": "d_join1"}],

	# 구간의 [들머리, 끝] 유량(m³/s). 사이는 길이에 비례한다. 지류의 몫은 합류한 뒤부터 더하므로 d_s7의 끝은 0.26 + 0.06이다
	"flows": {"d_s4": [0.05, 0.09], "d_s5": [0.09, 0.16], "d_s6": [0.16, 0.20], "d_s7": [0.20, 0.26], "d_s8": [0.32, 0.32], "d_s3": [0.02, 0.06]},

	# from의 끝에서 to의 처음으로 떨어진다. wall이 있으면 그 벽의 젖은 면(slick)을 탄다. pool은 발치에 고인 자리의 id다
	"falls": [
		{"id": "d_fall1", "name": "물벼랑", "from": "d_s4", "to": "d_s5", "wall": "d_w1", "pool": "d_plunge1"},
		{"id": "d_fall2", "name": "남쪽 턱", "from": "d_s7", "to": "d_s8", "wall": "", "pool": ""}],

	# 깊은 소. id는 물길에 겹친 바닥의 id다
	"pools": [
		{"id": "d_pool1", "name": "벼랑 위 소", "on": "d_s4"},
		{"id": "d_pool2", "name": "앞마당 아래 소", "on": "d_s5"},
		{"id": "d_pool3", "name": "둘째 여울 아래 소", "on": "d_s5"},
		{"id": "d_pool4", "name": "두 물이 만난 소", "on": "d_s7"},
		{"id": "d_pool5", "name": "여우등 밑 소", "on": "d_s7"},
		{"id": "d_pool6", "name": "큰 굽이 소", "on": "d_s7"},
		{"id": "d_pool7", "name": "물굽이 목 소", "on": "d_s7"},
		{"id": "d_pool8", "name": "지류 소", "on": "d_s3"}],

	# 일부러 물을 건너게 한 자리. 여기 말고는 길이 젖지 않는다. 첫 여울은 두 구간이 이어지는 자리다
	"fords": [
		{"id": "d_ford1", "name": "허리길 여울", "path": "d_f13", "on": ["d_s5"]},
		{"id": "d_ford2", "name": "둘째 여울", "path": "d_f2", "on": ["d_s5"]},
		{"id": "d_ford3", "name": "물가 길 여울", "path": "d_s1", "on": ["d_s5"]},
		{"id": "d_ford4", "name": "시렁 여울", "path": "d_f6", "on": ["d_s5"]},
		{"id": "d_ford5", "name": "너럭 아래 여울", "path": "d_s2", "on": ["d_s5"]},
		{"id": "d_ford6", "name": "첫 여울", "path": "d_f1", "on": ["d_s6", "d_s7"]},
		{"id": "d_ford7", "name": "여우골 여울", "path": "d_f8", "on": ["d_s7"]},
		{"id": "d_ford8", "name": "약초 여울", "path": "d_s2", "on": ["d_s7"]},
		{"id": "d_ford9", "name": "여우골 위 여울", "path": "d_f8", "on": ["d_s3"]}],

	# c999ca3에서 물로 다루던 id. 앞의 셋은 그때 stream이었고 지금은 같은 자리의 마른 길이다.
	# d_f1은 그때도 길이었다. 아트가 물색을 손으로 이어 칠한 자리일 뿐 물길이었던 적이 없다
	"moved": {
		"d_f5": {"was": "stream", "now": ["d_s3"]},
		"d_s1": {"was": "stream", "now": ["d_s5"]},
		"d_s2": {"was": "stream", "now": ["d_s5", "d_s6", "d_s7"]},
		"d_f1": {"was": "trail", "now": ["d_s3"]}},
}
