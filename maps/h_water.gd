extends RefCounted
## H 층층폭포의 물길. 위에서부터 두 물벼랑을 타고, 골짜기를 돌아 맵 끝에서 한 번 더 떨어진다.
## 유량(m³/s)은 여름 계곡의 게임플레이 가설이다. 수위, 수심과 흐름은 실제 삼각형에서 구한다.

const PLAN := {
	"rivers": [
		{"id": "h_river1", "name": "층층내", "reaches": ["h_s1", "h_s2", "h_s3", "h_s4"], "into": ""}],
	"flows": {"h_s1": [0.06, 0.16], "h_s2": [0.16, 0.28], "h_s3": [0.28, 0.37], "h_s4": [0.37, 0.37]},
	"falls": [
		{"id": "h_fall1", "name": "윗물벼랑", "from": "h_s1", "to": "h_s2", "wall": "h_w2", "pool": "h_plunge1"},
		{"id": "h_fall2", "name": "아랫물벼랑", "from": "h_s2", "to": "h_s3", "wall": "h_w1", "pool": "h_plunge2"},
		{"id": "h_fall3", "name": "들머리 급류", "from": "h_s3", "to": "h_s4", "wall": "", "pool": ""}],
	"pools": [
		{"id": "h_pool1", "name": "샘 아래 소", "on": "h_s1"},
		{"id": "h_pool2", "name": "허리 소", "on": "h_s2"},
		{"id": "h_pool3", "name": "돌틈 소", "on": "h_s3"}],
	"fords": [
		{"id": "h_ford1", "name": "정상 여울", "path": "h_f22", "on": ["h_s1"]},
		{"id": "h_ford2", "name": "윗소 아래 여울", "path": "h_f15", "on": ["h_s2"]},
		{"id": "h_ford3", "name": "돌등 여울", "path": "h_f14", "on": ["h_s2"]},
		{"id": "h_ford4", "name": "아랫소 아래 여울", "path": "h_f7", "on": ["h_s3"]},
		{"id": "h_ford5", "name": "들머리 여울", "path": "h_f3", "on": ["h_s3"]}],
	"moved": {},
}
