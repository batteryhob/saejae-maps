extends RefCounted
## J–O의 성목 군락과 억새·마른풀의 구성표. dense.gd가 읽는다. 이름 붙은 숲, 비울 곳, 조망, 틈은 scenes.gd의 것을 그대로 쓴다.
## 성목은 모두 온전한 크기다. 작은 나무로 하층을 채우지 않는다. 관목은 art/shared/shrubs가 따로 맡는다.
## 좌표는 m, 동쪽 +x, 남쪽 +z다.

# 무리의 짜임. mix는 수종의 비율, count는 한 무리의 그루 수, gap은 밑동 사이, size는 모델에 대한 배율이다.
const WOODS := {
	# 가을. 원화 12의 산허리처럼 붉고 노란 활엽 사이에 푸른 솔이 한둘 섞인다.
	"maple": {"mix": {"maple": 6, "gold": 2, "hornbeam": 1, "pine": 1}, "count": [4, 8], "gap": 4.3, "size": [.88, 1.06]},
	"ember": {"mix": {"oak": 4, "maple": 4, "gold": 1, "pine": 1}, "count": [4, 7], "gap": 4.6, "size": [.86, 1.06]},
	"oak": {"mix": {"oak": 6, "gold": 1, "pine": 2}, "count": [3, 7], "gap": 4.7, "size": [.86, 1.08]},
	"gilt": {"mix": {"gold": 6, "maple": 2, "hornbeam": 1}, "count": [4, 7], "gap": 4.4, "size": [.88, 1.06]},
	"pine": {"mix": {"pine": 6, "oak": 1, "maple": 1}, "count": [3, 6], "gap": 4.6, "size": [.86, 1.08]},
	"crag": {"mix": {"pine": 6, "oak": 1}, "count": [1, 3], "gap": 5.0, "size": [.88, 1.10]},
	"ravine": {"mix": {"hornbeam": 5, "maple": 3, "gold": 1, "zelkova": 1}, "count": [3, 7], "gap": 4.6, "size": [.86, 1.04]},
	"broad": {"mix": {"zelkova": 4, "hornbeam": 2, "maple": 2}, "count": [2, 4], "gap": 6.4, "size": [.82, .98]},
	"bank": {"mix": {"willow": 5, "maple": 3}, "count": [2, 5], "gap": 5.2, "size": [.86, 1.02]},
	# 겨울. 눈 덮인 솔 무리 사이로 흰 자작과 잎 진 서어나무가 비친다. 참나무는 겨울에도 푸르러 쓰지 않는다.
	"snowpine": {"mix": {"pine": 8, "birch": 1}, "count": [4, 8], "gap": 4.2, "size": [.86, 1.10]},
	"oldpine": {"mix": {"pine": 1}, "count": [1, 3], "gap": 6.0, "size": [.94, 1.12]},
	"birch": {"mix": {"birch": 8, "pine": 2}, "count": [4, 9], "gap": 3.5, "size": [.90, 1.14]},
	"fringe": {"mix": {"pine": 5, "birch": 4, "hornbeam": 1}, "count": [3, 7], "gap": 4.2, "size": [.88, 1.10]},
	"bare": {"mix": {"hornbeam": 6, "zelkova": 2, "birch": 1, "pine": 1}, "count": [2, 6], "gap": 4.8, "size": [.84, 1.00]},
	"dwarf": {"mix": {"pine": 1}, "count": [1, 3], "gap": 6.0, "size": [.90, 1.08]},  # 예전에는 줄인 솔이었다. 드물게 선 온전한 솔로 바꾼다
	"open": {"mix": {"pine": 1}, "count": [0, 0], "gap": 9.0, "size": [.90, 1.08]},
}

# cloth는 이름 없는 땅의 꼴마다 고를 숲과 무게, high보다 높으면 crown을 쓴다. apart는 무리 사이의 거리다.
# thin은 [축, 시작, 끝, 배수]로, 그쪽으로 갈수록 무리를 띄운다. goal은 [시야 좌표, 길]에서 30 m 안에 둘 성목의 수다.
# shut은 scenes.gd의 비울 곳 가운데 시야를 채울 때도 심지 않는 곳이다.
# marks는 짚어 세우는 홀로 선 나무의 [수종, x, z]다.
# low의 reed는 [빈 들, 억새벌]에서 억새나 마른풀이 덮는 몫, bloom은 꽃, shade는 그늘 양치의 몫이다.
const MAPS := {
	# 억새너울. 생기 있는 단풍과 황엽이 산허리와 능선을 두르고, 억새벌은 가장자리만 무리가 감싼다.
	"j": {
		"cloth": {
			"ridge": {"pine": 3, "ember": 2, "maple": 2, "crag": 1},
			"scarp": {"pine": 2, "ember": 2, "maple": 2, "gilt": 1},
			"sun": {"maple": 3, "gilt": 2, "oak": 2, "ember": 2},
			"shade": {"ravine": 3, "maple": 2, "pine": 2},
			"hollow": {"ravine": 3, "maple": 2, "broad": 1},
			"terrace": {"maple": 2, "gilt": 2, "ember": 1, "broad": 1},
		},
		"apart": 15.0, "goal": [10, 6], "shut": ["재 어귀"],
		"low": {"reed": [.58, .82], "bloom": .10, "shade": .30},
	},
	# 가랑잎골. 어귀의 숲이 위로 갈수록 성겨져 L의 불탄 산으로 넘어간다.
	"k": {
		"cloth": {
			"ridge": {"oak": 3, "crag": 3},
			"scarp": {"oak": 3, "pine": 2, "ravine": 1},
			"sun": {"oak": 3, "ember": 2},
			"shade": {"ravine": 4, "pine": 1, "ember": 1},
			"hollow": {"ravine": 3, "broad": 1},
			"terrace": {"ember": 2, "gilt": 1, "broad": 1},
		},
		"high": 172.0,
		"crown": {
			"ridge": {"crag": 1}, "scarp": {"crag": 3, "pine": 1}, "sun": {"oak": 2, "crag": 2},
			"shade": {"pine": 2, "ravine": 1}, "hollow": {"ravine": 1, "ember": 1}, "terrace": {"ember": 1, "crag": 1},
		},
		"apart": 30.0, "thin": ["z", 300.0, -300.0, 2.2], "goal": [5, 2], "shut": ["둘째 다리 앞", "둥지 바닥", "움 바닥"],
		# 벼랑 사이라 무리가 서지 못해 길이 길게 비는 곳. 서쪽 되돌이길, 동쪽 아랫길, 둘째 터 앞, 동쪽 오름길
		"marks": [["pine", -151, 151], ["pine", -131, 111], ["oak", 161, 95], ["pine", 71, -41], ["oak", 152, -66], ["pine", 178, -88]],
		"low": {"reed": [.40, .66], "bloom": .08, "shade": .30},
	},
	# 노을고개. 불이 지나간 산이다. 물기가 남은 못가와 응달골, 바위턱, 어귀에만 산 나무가 드물게 남는다.
	"l": {
		"cloth": {
			"ridge": {"crag": 1}, "scarp": {"crag": 1}, "sun": {"oak": 1, "crag": 1},
			"shade": {"ravine": 1, "crag": 1}, "hollow": {"ravine": 1, "bank": 1}, "terrace": {"oak": 1, "crag": 1},
		},
		# 산 나무가 남은 곳. [이름, x, z, 반지름 x, 반지름 z, 남길 그루]. 그 밖에서는 alone[0] m 넘게 떨어진 홀로 선 나무만 alone[1]그루까지 남긴다.
		"refuge": [
			["마른 못가", -200, 164, 70, 42, 24], ["어귀", 262, 112, 24, 44, 9], ["응달골", -4, -186, 62, 28, 7],
			["첫 터 뒤 솔", 264, -128, 34, 34, 7], ["관문 양옆", -316, -20, 34, 80, 4],
		],
		"alone": [26.0, 58],
		"goal": [1, 0], "shut": ["관문 앞 하늘", "고갯마루 억새", "등마루 억새"],
		"low": {"reed": [.46, .76], "bloom": .05, "shade": .12},
	},
	# 공깃돌골. 눈 덮인 솔 무리와 흰 자작이 굽이마다 갈마든다. 돌과 언 개울, 큰벽은 비워 길잡이로 둔다.
	"m": {
		"cloth": {
			"ridge": {"snowpine": 2, "oldpine": 3},
			"scarp": {"snowpine": 4, "oldpine": 1},
			"sun": {"fringe": 3, "birch": 2},
			"shade": {"snowpine": 4, "bare": 1},
			"hollow": {"bare": 2, "birch": 2, "snowpine": 2},
			"terrace": {"birch": 2, "snowpine": 2, "bare": 1},
		},
		"apart": 19.0, "goal": [7, 4], "shut": ["큰벽 앞"],
		"low": {"reed": [.30, .30], "bloom": 0.0, "shade": 0.0},
	},
	# 윷가락봉. 네 봉우리의 수종은 scenes.gd대로 가르고 그루를 늘린다. 가운데 방과 십자 틈은 비운다.
	"n": {
		"cloth": {
			"ridge": {"oldpine": 3, "snowpine": 2},
			"scarp": {"snowpine": 3, "oldpine": 1, "bare": 1},
			"sun": {"fringe": 2, "birch": 2},
			"shade": {"snowpine": 4, "bare": 1},
			"hollow": {"bare": 2, "birch": 1, "snowpine": 2},
			"terrace": {"birch": 2, "fringe": 2},
		},
		"high": 214.0,
		"crown": {
			"ridge": {"oldpine": 1}, "scarp": {"oldpine": 2, "snowpine": 1}, "sun": {"oldpine": 2, "fringe": 1},
			"shade": {"snowpine": 2, "oldpine": 1}, "hollow": {"snowpine": 2, "bare": 1}, "terrace": {"oldpine": 1},
		},
		"apart": 20.0, "thin": ["y", 150.0, 280.0, 1.5], "goal": [7, 4], "shut": ["가운데 방", "십자 남쪽 틈", "출구 하늘"],
		"low": {"reed": [.28, .28], "bloom": 0.0, "shade": 0.0},
	},
	# 학둥지봉. 물가의 솔숲에서 정상의 외솔까지 오를수록 성겨진다. 구름바다가 열리는 쪽은 비운다.
	"o": {
		"cloth": {
			"ridge": {"oldpine": 2, "snowpine": 3},
			"scarp": {"snowpine": 4, "oldpine": 1},
			"sun": {"birch": 3, "fringe": 2},
			"shade": {"snowpine": 4, "bare": 1},
			"hollow": {"birch": 2, "bare": 2, "snowpine": 2},
			"terrace": {"snowpine": 2, "birch": 2},
		},
		"high": 202.0,
		"crown": {
			"ridge": {"oldpine": 1}, "scarp": {"oldpine": 1}, "sun": {"oldpine": 1},
			"shade": {"oldpine": 2, "snowpine": 1}, "hollow": {"oldpine": 1, "bare": 1}, "terrace": {"oldpine": 1},
		},
		"apart": 19.0, "thin": ["y", 90.0, 290.0, 2.0], "goal": [6, 3], "shut": ["정상 마당", "칼등", "관문 앞 하늘", "바깥 난간의 구름바다", "북쪽 그늘의 하늘"],
		"low": {"reed": [.26, .26], "bloom": 0.0, "shade": 0.0},
	},
}
