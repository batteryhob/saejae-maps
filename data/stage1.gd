extends RefCounted
## 1스테이지 공간 배치 원본. 값만 있고 지형 생성 코드는 없다. 형식은 docs/handoff.md, 근거는 docs/design.md의 ID를 따른다.
##
## 좌표는 m, 북쪽 -Z, 동쪽 +X. 모든 치수는 플레이로 재기 전 가설이다.
## 설계에 ID가 있으면 그대로 쓰고(K1, G, S1, C8), 없으면 m1_ m2_ m3_을 붙인다. 모든 목록을 통틀어 ID는 하나뿐이다.
##
## 계약에 더한 선택 항목. 읽지 않아도 동작한다.
##   map     항목이 속한 맵 id
##   once    같은 값의 tip은 처음 한 번만 보여 준다
##   climb   Vector2(u 시작, u 끝). cliff에서 실제로 오르는 구간. foot 전체에는 옆으로 이어지는 벼랑띠가 포함된다
##
## 설계 v1에서 조정한 것
##   S1, S2, C9는 내림턱 없이 걸어서 왕복한다. 고사목은 넣지 않았다.
##   물길 중심을 길에서 10 m 넘게 떼고 일곱 여울에서만 만난다. 여울의 길 바닥은 수면보다 0.15 m 낮다.
##   빈 턱은 원래 길에서 2.5 m 옆에 두고, 위쪽 턱과는 손이 닿지 않게 벌렸다. K1만 높이도 1.1 m 낮췄다.
##   기도굴 G는 길이 만나는 점에서 북쪽으로 7 m 물렸다. 굴이 길을 막지 않는다.
##   C2에서 S2로 가는 샛길은 솔숲 북쪽 끝에서 갈라진다. 원래 자리에서는 17.5도였다.
##   다랑이밭은 1.2 m 단 대신 석축 바위 네 줄로 표시했다. 계약에 낮은 단을 적을 자리가 없다.
##   벽마다 양옆 벼랑띠를 foot에 이어 붙였다. 벽 바로 옆 비탈로 걸어 오르는 것을 막는다.
##   산군바위 서면과 남면은 land의 48~62도 비탈로만 막는다. 걸어 오를 수 있는지 지형에서 재야 한다.

# 여러 길이 만나는 점. 길은 반드시 이 상수를 함께 써서 이어진다.
const A1: Vector3 = Vector3(90, 10, 290)
const A2: Vector3 = Vector3(15, 8, 245)
const A3: Vector3 = Vector3(-15, 36, 145)
const A4: Vector3 = Vector3(-90, 13, 155)
const A5_LOW: Vector3 = Vector3(115, 18, 170)
const A5_TOP: Vector3 = Vector3(130, 26, 105)
const A6: Vector3 = Vector3(145, 34, 50)
const A7: Vector3 = Vector3(15, 26, 80)
const A8: Vector3 = Vector3(215, 36, 80)
const G: Vector3 = Vector3(-25, 44, 0)
const L1: Vector3 = Vector3(-170, 32, -25)
const B2: Vector3 = Vector3(-215, 52, -195)
const B3: Vector3 = Vector3(-170, 74, -390)
const B4: Vector3 = Vector3(-290, 84, -410)
const B5: Vector3 = Vector3(-145, 74, -215)
const B6_NORTH: Vector3 = Vector3(-265, 73, -350)
const B3_SOUTH: Vector3 = Vector3(-188, 74.1, -346)
const C1: Vector3 = Vector3(218, 60, -36)
const C2_NORTH: Vector3 = Vector3(264, 78.4, -183)
const C4: Vector3 = Vector3(170, 100, -350)
const C5: Vector3 = Vector3(70, 110, -455)
const C7: Vector3 = Vector3(20, 138, -325)
const C8: Vector3 = Vector3(125, 128, -155)
const C9_LOW: Vector3 = Vector3(195, 96, -130)
const K6_TOP: Vector3 = Vector3(90, 124, -292)

const SUMMIT: Vector3 = Vector3(15, 170, -220)


static func get_data() -> Dictionary:
	return {
		"bounds": Rect2(-500, -680, 984, 1184),
		"edge": _edge(),
		"rules": {"slope": 42.0, "reach_up": 3.2, "reach_side": 2.5},
		"maps": _maps(),
		"land": _land(),
		"zones": _zones(),
		"water": _water(),
		"paths": _paths(),
		"cliffs": _cliffs(),
		"props": _props(),
		"points": _points(),
		"views": _views(),
	}


## 플레이 경계. 능선 안쪽을 따라 돌며 (-222, -33), (-50, -516), (311, -50)에서 맵 경계와 만난다.
static func _edge() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(172, 330), Vector2(150, 352), Vector2(78, 384), Vector2(8, 372), Vector2(-38, 318),
		Vector2(-72, 262), Vector2(-112, 214), Vector2(-140, 160), Vector2(-172, 104), Vector2(-196, 48),
		Vector2(-214, 2), Vector2(-222, -33),
		Vector2(-228, -50), Vector2(-256, -104), Vector2(-282, -160), Vector2(-318, -208), Vector2(-346, -262),
		Vector2(-350, -322), Vector2(-338, -380), Vector2(-332, -438), Vector2(-286, -472), Vector2(-216, -486),
		Vector2(-146, -484), Vector2(-96, -500), Vector2(-50, -516),
		Vector2(6, -536), Vector2(46, -566), Vector2(60, -584), Vector2(118, -584), Vector2(134, -552),
		Vector2(152, -508), Vector2(188, -462), Vector2(236, -424), Vector2(262, -376), Vector2(280, -312),
		Vector2(306, -250), Vector2(322, -180), Vector2(318, -110), Vector2(312, -62), Vector2(311, -50),
		Vector2(312, 10), Vector2(296, 62), Vector2(276, 112), Vector2(236, 142), Vector2(196, 176),
		Vector2(180, 226), Vector2(176, 288),
	])


## 세 다각형이 edge 안쪽을 빈틈 없이 나눈다. 안쪽 경계는 벼랑띠 위와 산군바위 능선이다. D1
static func _maps() -> Array:
	return [
		{"id": "m1", "name": "초가골", "poly": PackedVector2Array([
			Vector2(311, -50), Vector2(312, 10), Vector2(296, 62), Vector2(276, 112), Vector2(236, 142),
			Vector2(196, 176), Vector2(180, 226), Vector2(176, 288), Vector2(172, 330), Vector2(150, 352),
			Vector2(78, 384), Vector2(8, 372), Vector2(-38, 318), Vector2(-72, 262), Vector2(-112, 214),
			Vector2(-140, 160), Vector2(-172, 104), Vector2(-196, 48), Vector2(-214, 2), Vector2(-222, -33),
			Vector2(-170, -32), Vector2(-110, -36), Vector2(-40, -30), Vector2(60, -29), Vector2(150, -30),
			Vector2(215, -31), Vector2(262, -40),
		])},
		{"id": "m2", "name": "마당바위골", "poly": PackedVector2Array([
			Vector2(-222, -33), Vector2(-228, -50), Vector2(-256, -104), Vector2(-282, -160), Vector2(-318, -208),
			Vector2(-346, -262), Vector2(-350, -322), Vector2(-338, -380), Vector2(-332, -438), Vector2(-286, -472),
			Vector2(-216, -486), Vector2(-146, -484), Vector2(-96, -500), Vector2(-50, -516),
			Vector2(-43.5, -452), Vector2(-46, -400), Vector2(-40, -330), Vector2(-35, -250), Vector2(-30, -150),
			Vector2(-40, -90), Vector2(-40, -30), Vector2(-110, -36), Vector2(-170, -32),
		])},
		{"id": "m3", "name": "억새재", "poly": PackedVector2Array([
			Vector2(-50, -516), Vector2(6, -536), Vector2(46, -566), Vector2(60, -584), Vector2(118, -584),
			Vector2(134, -552), Vector2(152, -508), Vector2(188, -462), Vector2(236, -424), Vector2(262, -376),
			Vector2(280, -312), Vector2(306, -250), Vector2(322, -180), Vector2(318, -110), Vector2(312, -62),
			Vector2(311, -50), Vector2(262, -40), Vector2(215, -31), Vector2(150, -30), Vector2(60, -29),
			Vector2(-40, -30), Vector2(-40, -90), Vector2(-30, -150), Vector2(-35, -250), Vector2(-40, -330),
			Vector2(-46, -400), Vector2(-43.5, -452),
		])},
	]


## 지형 뼈대. 넓은 선부터 좁은 선 순서다. r은 대체로 이웃 선까지의 거리이고, 겹치면 매끈하게 섞인다.
## 벽 앞뒤 선은 벽에서 5 m, 7 m 떨어뜨려 위아래 높이가 섞이지 않게 했다. 벽을 옮기면 함께 옮긴다.
static func _land() -> Array:
	return [
		# --- 경계 밖 등성이 뒤편. 능선이 고원처럼 보이지 않게 낮춘다 ---
		{"r": 110.0, "pts": PackedVector3Array([
			Vector3(-500, 90, 480), Vector3(-500, 110, 200), Vector3(-500, 120, -100), Vector3(-500, 120, -400), Vector3(-480, 110, -660),
		])},
		{"r": 110.0, "pts": PackedVector3Array([
			Vector3(484, 90, 480), Vector3(484, 118, 200), Vector3(484, 128, -100), Vector3(484, 128, -400), Vector3(470, 110, -660),
		])},
		{"r": 90.0, "pts": PackedVector3Array([Vector3(-480, 110, -660), Vector3(-300, 118, -680), Vector3(-110, 110, -680), Vector3(26, 112, -680)])},
		{"r": 90.0, "pts": PackedVector3Array([Vector3(170, 114, -680), Vector3(420, 110, -680)])},
		{"r": 90.0, "pts": PackedVector3Array([Vector3(-480, 56, 504), Vector3(-250, 42, 504), Vector3(-70, 16, 504)])},
		{"r": 90.0, "pts": PackedVector3Array([Vector3(170, 22, 504), Vector3(240, 36, 504), Vector3(470, 66, 504)])},

		# --- 바깥 능선. 서쪽 y 150, 동쪽 y 165. D1 ---
		{"r": 120.0, "pts": PackedVector3Array([
			Vector3(-330, 72, 440), Vector3(-345, 104, 280), Vector3(-372, 132, 110), Vector3(-398, 150, -70),
			Vector3(-405, 153, -250), Vector3(-398, 151, -410), Vector3(-372, 150, -540), Vector3(-290, 150, -620),
		])},
		{"r": 120.0, "pts": PackedVector3Array([
			Vector3(338, 66, 460), Vector3(345, 98, 310), Vector3(362, 132, 150), Vector3(382, 160, -10),
			Vector3(386, 166, -170), Vector3(380, 165, -320), Vector3(362, 160, -450), Vector3(312, 152, -570), Vector3(250, 148, -640),
		])},
		# 북쪽 능선은 구름길 자리에서 끊긴다. C10
		{"r": 90.0, "pts": PackedVector3Array([
			Vector3(-290, 150, -620), Vector3(-180, 146, -602), Vector3(-96, 146, -592), Vector3(-26, 142, -602), Vector3(24, 138, -632),
		])},
		{"r": 80.0, "pts": PackedVector3Array([Vector3(158, 138, -620), Vector3(200, 146, -622), Vector3(250, 148, -640)])},
		# 남쪽은 낮게 열려 먼 산이 보인다.
		{"r": 80.0, "pts": PackedVector3Array([Vector3(-330, 72, 440), Vector3(-225, 58, 425), Vector3(-135, 42, 405), Vector3(-62, 26, 388)])},
		{"r": 80.0, "pts": PackedVector3Array([Vector3(338, 66, 460), Vector3(245, 46, 432), Vector3(172, 27, 405)])},
		{"r": 64.0, "pts": PackedVector3Array([Vector3(60, 3, 385), Vector3(70, 2.4, 440), Vector3(84, 1.5, 504)])},

		# --- 산허리 ---
		{"r": 75.0, "pts": PackedVector3Array([Vector3(-215, 64, 335), Vector3(-242, 78, 225), Vector3(-272, 94, 115), Vector3(-296, 106, 20)])},
		{"r": 70.0, "pts": PackedVector3Array([
			Vector3(252, 58, 350), Vector3(262, 70, 250), Vector3(272, 80, 170), Vector3(292, 92, 92), Vector3(318, 104, 20),
		])},
		{"r": 60.0, "pts": PackedVector3Array([
			Vector3(290, 138, -392), Vector3(262, 136, -442), Vector3(214, 132, -492), Vector3(170, 132, -545), Vector3(152, 134, -590),
		])},
		{"r": 55.0, "pts": PackedVector3Array([
			Vector3(-95, 34, 300), Vector3(-125, 36, 238), Vector3(-158, 42, 180), Vector3(-192, 50, 112), Vector3(-212, 56, 52),
		])},
		{"r": 52.0, "pts": PackedVector3Array([
			Vector3(-262, 66, -84), Vector3(-288, 74, -130), Vector3(-318, 78, -180), Vector3(-344, 80, -232),
			Vector3(-360, 86, -290), Vector3(-354, 92, -350), Vector3(-346, 98, -410), Vector3(-322, 108, -462),
		])},
		{"r": 50.0, "pts": PackedVector3Array([Vector3(-300, 132, -540), Vector3(-200, 126, -530), Vector3(-110, 126, -530)])},
		{"r": 46.0, "pts": PackedVector3Array([Vector3(346, 126, -60), Vector3(352, 134, -150), Vector3(344, 140, -240), Vector3(320, 142, -320)])},
		{"r": 46.0, "pts": PackedVector3Array([
			Vector3(290, 76, -70), Vector3(300, 86, -120), Vector3(306, 96, -180), Vector3(296, 106, -245),
			Vector3(272, 112, -305), Vector3(252, 114, -362),
		])},
		# 물골 어귀의 서쪽 산자락. 동쪽 코와 엇갈려 골 안쪽을 가린다. D5
		{"r": 45.0, "pts": PackedVector3Array([
			Vector3(-398, 150, -70), Vector3(-330, 118, -44), Vector3(-278, 90, -20), Vector3(-238, 62, -4), Vector3(-208, 46, 6),
		])},
		# 초가집 뒤 동쪽 비탈. D3
		{"r": 45.0, "pts": PackedVector3Array([Vector3(166, 23, 345), Vector3(172, 26, 290), Vector3(176, 30, 228), Vector3(190, 36, 178)])},
		{"r": 40.0, "pts": PackedVector3Array([
			Vector3(-290, 104, -470), Vector3(-250, 96, -462), Vector3(-215, 92, -468), Vector3(-170, 92, -452),
			Vector3(-130, 96, -466), Vector3(-92, 102, -478),
		])},
		{"r": 36.0, "pts": PackedVector3Array([
			Vector3(214, 118, -430), Vector3(176, 118, -446), Vector3(140, 118, -470), Vector3(118, 122, -510), Vector3(116, 126, -560),
		])},
		{"r": 36.0, "pts": PackedVector3Array([
			Vector3(-4, 116, -498), Vector3(24, 120, -506), Vector3(50, 121, -500), Vector3(54, 126, -535), Vector3(54, 130, -575),
		])},
		{"r": 34.0, "pts": PackedVector3Array([Vector3(-8, 134, -548), Vector3(28, 134, -568)])},

		# --- m1 골바닥과 솔등 ---
		{"r": 38.0, "pts": PackedVector3Array([
			Vector3(104, 10.2, 318), Vector3(90, 10, 290), Vector3(94, 10.4, 268), Vector3(104, 11.8, 250), Vector3(125, 14, 228),
		])},
		{"r": 30.0, "pts": PackedVector3Array([Vector3(74, 8.6, 335), Vector3(58, 8.4, 300), Vector3(62, 9.2, 275)])},
		{"r": 36.0, "pts": PackedVector3Array([
			Vector3(124, 15.8, 198), Vector3(115, 18, 170), Vector3(108, 19, 150), Vector3(112, 21.4, 132),
			Vector3(120, 24, 116), Vector3(130, 26, 105), Vector3(142, 32.5, 58),
		])},
		# 산군바위 밑 큰 선반. 어귀에서 기도굴을 지나 윗갈림까지 이어진다.
		{"r": 36.0, "pts": PackedVector3Array([
			Vector3(-170, 32, -25), Vector3(-140, 35, -12), Vector3(-105, 38.5, -4), Vector3(-62, 42, 3), Vector3(-25, 44, 0),
			Vector3(10, 43.2, 7), Vector3(45, 41.6, 12), Vector3(80, 40, 20), Vector3(113, 37.4, 33), Vector3(145, 34, 50),
		])},
		{"r": 35.0, "pts": PackedVector3Array([Vector3(-118, 26, 52), Vector3(-78, 28, 62), Vector3(-38, 31, 52)])},
		{"r": 32.0, "pts": PackedVector3Array([Vector3(8, 31, 53), Vector3(40, 32.5, 52), Vector3(66, 33, 57), Vector3(96, 31.5, 66), Vector3(124, 31.5, 72)])},
		{"r": 28.0, "pts": PackedVector3Array([Vector3(-128, 42.5, -42), Vector3(-104, 45, -42), Vector3(-84, 47, -40)])},
		{"r": 32.0, "pts": PackedVector3Array([
			Vector3(-183, 31.2, -24), Vector3(-172, 28.2, 2), Vector3(-156, 25.7, 22), Vector3(-138, 22.4, 44), Vector3(-126, 18.8, 70),
			Vector3(-117, 16, 97), Vector3(-100, 13.6, 124), Vector3(-78, 11.8, 149), Vector3(-74, 10.8, 178), Vector3(-52, 9.9, 204),
			Vector3(-22, 9, 222), Vector3(-2.5, 8, 245), Vector3(10, 6.6, 282), Vector3(28, 5.4, 312), Vector3(46, 4, 350), Vector3(60, 3, 385),
		])},
		{"r": 32.0, "pts": PackedVector3Array([
			Vector3(42, 10.4, 228), Vector3(70, 13.2, 206), Vector3(84, 16.5, 180), Vector3(84, 20.5, 150),
			Vector3(76, 24, 118), Vector3(60, 26.3, 90), Vector3(15, 26, 80),
		])},
		{"r": 30.0, "pts": PackedVector3Array([
			Vector3(-166, 25.2, 33), Vector3(-157, 24.2, 46), Vector3(-145, 22, 65), Vector3(-132, 19, 100), Vector3(-113, 15.8, 130),
			Vector3(-90, 13, 155), Vector3(-88, 12.3, 184), Vector3(-68, 11.2, 211), Vector3(-45, 10, 231), Vector3(-21, 8.6, 244),
			Vector3(-16, 8.6, 285), Vector3(2, 7, 335),
		])},
		# 솔등. 남쪽은 벼랑, 북쪽은 걸어서 오르내리는 비탈이다. 동쪽 어깨는 V4를 가리지 않게 낮다. D2
		{"r": 28.0, "pts": PackedVector3Array([Vector3(-27, 32.7, 157), Vector3(-15, 36, 145), Vector3(4, 33.2, 143)])},
		{"r": 26.0, "pts": PackedVector3Array([Vector3(2, 32, 122), Vector3(14, 28.7, 100), Vector3(15, 26, 80)])},
		{"r": 20.0, "pts": PackedVector3Array([Vector3(-50, 22, 146), Vector3(-44, 24, 128), Vector3(-42, 21, 106)])},
		{"r": 16.0, "pts": PackedVector3Array([Vector3(34, 23.5, 142), Vector3(40, 23, 122)])},
		# 장인 터를 감추는 두 주름과 그 사이 우묵한 자리. D11
		{"r": 36.0, "pts": PackedVector3Array([
			Vector3(286, 86, 140), Vector3(246, 60, 126), Vector3(212, 47, 115), Vector3(184, 39, 103), Vector3(166, 33.5, 93),
		])},
		{"r": 24.0, "pts": PackedVector3Array([
			Vector3(318, 96, 18), Vector3(286, 74, 26), Vector3(250, 54, 32), Vector3(216, 46.5, 40), Vector3(190, 42, 44), Vector3(174, 38, 46),
		])},
		{"r": 18.0, "pts": PackedVector3Array([Vector3(196, 36, 73), Vector3(215, 36, 80), Vector3(232, 38, 82)])},
		{"r": 26.0, "pts": PackedVector3Array([
			Vector3(36, 45, -2), Vector3(78, 43, -1), Vector3(112, 42, 2), Vector3(150, 41, 6), Vector3(196, 41.2, -4),
			Vector3(250, 47, -10), Vector3(285, 56, -12),
		])},

		# --- m2 골짜기, 숲 비탈, 윗골, 허리 선반 ---
		{"r": 36.0, "pts": PackedVector3Array([
			Vector3(-176, 33, -28), Vector3(-186, 38.6, -84), Vector3(-197, 44.5, -134), Vector3(-208, 49.6, -163),
			Vector3(-215, 52, -195), Vector3(-212, 53.2, -222), Vector3(-206, 55.4, -255), Vector3(-205, 56.6, -272),
		])},
		{"r": 34.0, "pts": PackedVector3Array([
			Vector3(-204, 38, -20), Vector3(-216, 43, -70), Vector3(-232, 47, -112), Vector3(-252, 52, -152), Vector3(-268, 56, -196),
			Vector3(-282, 58.5, -234), Vector3(-301, 62.5, -260), Vector3(-312, 66.5, -290), Vector3(-305, 70, -326),
			Vector3(-289, 72.2, -346), Vector3(-266, 73.5, -354),
		])},
		{"r": 32.0, "pts": PackedVector3Array([
			Vector3(-238, 74.2, -356), Vector3(-214, 74.1, -352), Vector3(-188, 74.1, -348), Vector3(-176, 74.1, -367), Vector3(-170, 74, -390),
			Vector3(-152, 75.8, -410), Vector3(-130, 78.6, -427), Vector3(-105, 82, -435), Vector3(-82, 84.8, -440),
		])},
		{"r": 34.0, "pts": PackedVector3Array([
			Vector3(-312, 88, -414), Vector3(-290, 84, -410), Vector3(-262, 81.6, -419), Vector3(-232, 78.6, -421), Vector3(-206, 75.8, -415),
		])},
		{"r": 30.0, "pts": PackedVector3Array([Vector3(-128, 76.5, -378), Vector3(-112, 80, -398)])},
		{"r": 28.0, "pts": PackedVector3Array([
			Vector3(-148, 74.6, -360), Vector3(-130, 74.6, -322), Vector3(-122, 74.2, -285), Vector3(-125, 74.2, -250),
			Vector3(-132, 74.2, -226), Vector3(-136, 74, -213), Vector3(-127, 71.2, -182), Vector3(-108, 66, -145),
			Vector3(-89, 58.8, -105), Vector3(-65, 50.4, -60), Vector3(-52, 47.5, -26),
		])},
		{"r": 26.0, "pts": PackedVector3Array([
			Vector3(-184, 56.4, -276), Vector3(-186, 54.6, -255), Vector3(-184, 53.4, -230), Vector3(-184, 52.6, -200),
			Vector3(-182, 51.2, -172), Vector3(-173, 47.6, -138), Vector3(-164, 45, -108), Vector3(-154, 43.2, -80), Vector3(-144, 43, -60),
		])},
		{"r": 26.0, "pts": PackedVector3Array([Vector3(-258, 55.6, -244), Vector3(-262, 58, -266), Vector3(-264, 60.4, -286)])},
		{"r": 28.0, "pts": PackedVector3Array([Vector3(-208, 74.4, -386), Vector3(-222, 75.6, -394), Vector3(-252, 77.5, -388)])},
		# 물골 어귀의 동쪽 코. D5
		{"r": 16.0, "pts": PackedVector3Array([Vector3(-140, 47, -58), Vector3(-152, 43, -48), Vector3(-158, 39, -40)])},
		{"r": 14.0, "pts": PackedVector3Array([Vector3(-240, 105, -528), Vector3(-224, 93, -478), Vector3(-208, 82, -438), Vector3(-190, 75.4, -407)])},

		# --- m3 골, 안부, 북릉 ---
		{"r": 44.0, "pts": PackedVector3Array([
			Vector3(232, 64, -68), Vector3(244, 66.2, -92), Vector3(258, 72.5, -145), Vector3(264, 78.4, -183), Vector3(257, 83, -212),
			Vector3(230, 90, -260), Vector3(204, 97, -313), Vector3(176, 100, -346),
		])},
		{"r": 34.0, "pts": PackedVector3Array([Vector3(128, 101.2, -330), Vector3(150, 100.6, -342), Vector3(206, 101, -372), Vector3(236, 107, -390)])},
		{"r": 30.0, "pts": PackedVector3Array([Vector3(212, 98, -205), Vector3(196, 101, -236), Vector3(170, 103, -262), Vector3(150, 102.5, -290)])},
		{"r": 30.0, "pts": PackedVector3Array([
			Vector3(152, 100.6, -372), Vector3(130, 102.6, -396), Vector3(110, 105, -420), Vector3(90, 107.6, -441),
			Vector3(70, 110, -455), Vector3(45, 106.2, -462), Vector3(16, 101.8, -466), Vector3(-14, 97.2, -463),
		])},
		{"r": 36.0, "pts": PackedVector3Array([
			Vector3(50, 114, -440), Vector3(32, 118, -427), Vector3(12, 122.3, -413), Vector3(-5, 126, -400),
			Vector3(-7, 129.8, -376), Vector3(3, 134, -350), Vector3(20, 138, -325),
		])},
		{"r": 24.0, "pts": PackedVector3Array([Vector3(88, 124.5, -293), Vector3(70, 128.2, -303), Vector3(46, 133, -316)])},
		{"r": 28.0, "pts": PackedVector3Array([Vector3(98, 103, -350), Vector3(92, 104.5, -385), Vector3(66, 109, -415)])},
		{"r": 26.0, "pts": PackedVector3Array([
			Vector3(78, 112.4, -486), Vector3(84, 115.2, -522), Vector3(90, 118, -560), Vector3(94, 121, -620), Vector3(96, 118, -680),
		])},
		# m2와 m3을 가르는 북쪽 지릉. K5 자리에서 가장 낮다.
		{"r": 24.0, "pts": PackedVector3Array([
			Vector3(-20, 112, -428), Vector3(-30, 96, -456), Vector3(-42, 106, -486), Vector3(-54, 126, -524), Vector3(-48, 141, -572),
		])},
		# 벼랑길과 그 아래 비탈
		{"r": 28.0, "pts": PackedVector3Array([
			Vector3(6, 51.5, -21), Vector3(20, 56, -40), Vector3(50, 63.2, -57), Vector3(80, 70, -72), Vector3(108, 77.3, -82),
			Vector3(135, 84, -95), Vector3(168, 91, -110), Vector3(195, 96, -130),
		])},
		{"r": 24.0, "pts": PackedVector3Array([
			Vector3(48, 58, -42), Vector3(78, 63.5, -49), Vector3(112, 68, -58), Vector3(150, 73.5, -66), Vector3(184, 74, -72), Vector3(206, 70, -64),
		])},
		{"r": 32.0, "pts": PackedVector3Array([Vector3(214, 75, -86), Vector3(216, 80, -116), Vector3(218, 88.5, -150), Vector3(216, 95, -178)])},
		{"r": 26.0, "pts": PackedVector3Array([
			Vector3(143, 122.5, -166), Vector3(162, 117, -181), Vector3(180, 111.5, -196), Vector3(185, 107, -175),
			Vector3(181, 101.8, -151), Vector3(195, 96, -130),
		])},

		# --- 산군바위. 밑동, 어깨, 정수리 고리를 25~40 m 간격으로 세워 사이를 48~62도 암벽으로 만든다. D1 ---
		{"r": 26.0, "pts": PackedVector3Array([
			Vector3(-88, 88, -392), Vector3(-97, 83.5, -362), Vector3(-99, 80, -322), Vector3(-100, 78, -285), Vector3(-103, 78, -250),
			Vector3(-106, 77, -216), Vector3(-100, 74, -182), Vector3(-85, 68.5, -146), Vector3(-63, 62, -110), Vector3(-38, 60, -84),
			Vector3(-8, 62, -70), Vector3(22, 66, -70), Vector3(52, 74, -84), Vector3(84, 83, -98), Vector3(112, 91, -112), Vector3(142, 98, -124),
		])},
		{"r": 26.0, "pts": PackedVector3Array([
			Vector3(-42, 121, -398), Vector3(-58, 126, -362), Vector3(-66, 131, -322), Vector3(-70, 135, -285), Vector3(-72, 136, -250),
			Vector3(-70, 134, -214), Vector3(-61, 129, -180), Vector3(-44, 123, -150), Vector3(-16, 118, -116), Vector3(13, 120, -106),
			Vector3(42, 124, -114), Vector3(70, 127, -132), Vector3(98, 128, -142), Vector3(126, 127.6, -144), Vector3(146, 121.5, -158),
		])},
		{"r": 28.0, "pts": PackedVector3Array([Vector3(-46, 138, -190), Vector3(-24, 137, -158), Vector3(8, 134, -138), Vector3(40, 136, -142)])},
		{"r": 26.0, "pts": PackedVector3Array([Vector3(-34, 138, -345), Vector3(-38, 143, -315), Vector3(-44, 147, -285)])},
		{"r": 28.0, "pts": PackedVector3Array([
			Vector3(84, 125.4, -284), Vector3(94, 125.6, -262), Vector3(104, 126.2, -240), Vector3(106, 126.5, -220),
			Vector3(113, 127.2, -188), Vector3(122, 128, -160),
		])},
		{"r": 18.0, "pts": PackedVector3Array([
			Vector3(96, 129.5, -164), Vector3(88, 130.5, -190), Vector3(84, 131, -220), Vector3(82, 130, -250), Vector3(72, 131, -276),
		])},
		{"r": 40.0, "pts": PackedVector3Array([Vector3(2, 167, -236), Vector3(15, 170, -220), Vector3(30, 166, -206)])},
		{"r": 36.0, "pts": PackedVector3Array([
			Vector3(8, 151, -282), Vector3(-22, 154, -262), Vector3(-28, 156, -232), Vector3(-20, 154, -198),
			Vector3(4, 146, -170), Vector3(32, 145, -166), Vector3(54, 152, -186),
		])},
		{"r": 22.0, "pts": PackedVector3Array([Vector3(54, 152, -186), Vector3(62, 157, -212), Vector3(58, 156, -244), Vector3(38, 153, -270)])},
		# 바위문 뒤를 막는 암벽 마루. C7
		{"r": 18.0, "pts": PackedVector3Array([Vector3(-14, 152, -310), Vector3(18, 155, -303), Vector3(50, 150, -293)])},
		# 기도굴이 박히는 바위 등
		{"r": 22.0, "pts": PackedVector3Array([Vector3(-34, 56, -46), Vector3(-6, 58, -44)])},
		{"r": 13.0, "pts": PackedVector3Array([Vector3(-34, 50, -20), Vector3(-25, 54, -25), Vector3(-16, 51, -20)])},

		# --- 벽 앞뒤. 앞선은 바닥, 뒷선은 위쪽 지면 ---
		# K1
		{"r": 13.0, "pts": PackedVector3Array([
			Vector3(-64.3, 16.2, 160.5), Vector3(-57, 16.4, 173), Vector3(-43, 15.9, 187), Vector3(-25.4, 15.6, 195.8), Vector3(-10, 15.6, 197.5),
			Vector3(5.7, 15.7, 195.2), Vector3(21, 16.3, 186), Vector3(35, 17.2, 172), Vector3(42.4, 18.6, 158.4),
		])},
		{"r": 13.0, "pts": PackedVector3Array([
			Vector3(-54, 20, 154.5), Vector3(-47.5, 24, 165.7), Vector3(-36, 26, 177.3), Vector3(-22, 26.8, 184.3), Vector3(-10, 26.3, 185.5),
			Vector3(1.6, 26.6, 184), Vector3(13.7, 25.6, 176.5), Vector3(25.4, 23.6, 164.8), Vector3(31.8, 21.5, 152.7),
		])},
		# K2와 벼랑띠
		{"r": 13.0, "pts": PackedVector3Array([
			Vector3(33, 46.4, -9), Vector3(50, 45, -15), Vector3(79, 44.2, -16), Vector3(112, 44, -22), Vector3(150, 43.8, -19),
			Vector3(184, 43.6, -25), Vector3(215, 43.7, -23), Vector3(228, 43.8, -23.6), Vector3(247.5, 44.6, -27),
			Vector3(281, 49.6, -37), Vector3(312, 61.5, -41),
		])},
		{"r": 13.0, "pts": PackedVector3Array([
			Vector3(27, 49.5, -20), Vector3(46, 53.5, -26.5), Vector3(77.5, 58.5, -28), Vector3(112.5, 60.3, -34), Vector3(149.5, 60.8, -31),
			Vector3(184, 60.6, -37), Vector3(215, 60.2, -35), Vector3(227, 60.2, -35.6), Vector3(244, 62, -39),
			Vector3(278, 67, -49), Vector3(311, 79, -53),
		])},
		# K3
		{"r": 13.0, "pts": PackedVector3Array([
			Vector3(-281, 64.6, -300), Vector3(-261.5, 61, -294), Vector3(-240.5, 58.2, -295), Vector3(-222.5, 57.7, -298.5),
			Vector3(-209, 57.6, -299.5), Vector3(-196.5, 57.7, -298), Vector3(-182.5, 58.2, -292.5), Vector3(-176, 58.6, -286),
		])},
		{"r": 13.0, "pts": PackedVector3Array([
			Vector3(-285.5, 71.6, -311.5), Vector3(-263.5, 73.6, -306), Vector3(-239.5, 74.2, -307), Vector3(-221, 74.1, -310.5),
			Vector3(-209, 74, -311.5), Vector3(-195.5, 74, -310), Vector3(-176.5, 74, -303), Vector3(-165, 74, -292),
		])},
		# K4
		{"r": 13.0, "pts": PackedVector3Array([
			Vector3(-171.5, 58.4, -277), Vector3(-168.5, 57, -261), Vector3(-163.5, 54.4, -235), Vector3(-161, 53.2, -222),
			Vector3(-161.5, 52.8, -208), Vector3(-163.5, 52.4, -193), Vector3(-164, 51.6, -178), Vector3(-159, 50, -159),
			Vector3(-153, 47.8, -136.5), Vector3(-146, 46.3, -112.5), Vector3(-135.5, 45.3, -87), Vector3(-121.5, 45.2, -68),
		])},
		{"r": 13.0, "pts": PackedVector3Array([
			Vector3(-160, 74.2, -281), Vector3(-156.5, 74.2, -261), Vector3(-151.5, 74.2, -235), Vector3(-149, 74.1, -221),
			Vector3(-149.5, 74, -208), Vector3(-151.5, 74, -193), Vector3(-152, 73.4, -180), Vector3(-147, 71.4, -162),
			Vector3(-141, 68.8, -140), Vector3(-134, 64.4, -116), Vector3(-125, 58.4, -93), Vector3(-113.5, 52.3, -77),
		])},
		# K5
		{"r": 13.0, "pts": PackedVector3Array([
			Vector3(-76.7, 107.5, -510.4), Vector3(-68.6, 98.4, -486), Vector3(-60, 91.6, -477), Vector3(-54, 88.2, -463.5),
			Vector3(-51.5, 87.8, -452), Vector3(-53, 88, -440.5), Vector3(-59.5, 89.2, -424.5), Vector3(-70.5, 90.6, -407.5),
			Vector3(-82.5, 89, -388), Vector3(-91, 86, -369),
		])},
		{"r": 13.0, "pts": PackedVector3Array([
			Vector3(-65.5, 109, -514), Vector3(-57.5, 107.5, -490), Vector3(-48.5, 101, -471), Vector3(-42, 94.8, -460.5),
			Vector3(-39.5, 94.1, -452), Vector3(-41, 94.8, -443.5), Vector3(-49, 102.5, -430), Vector3(-60, 111.5, -414),
			Vector3(-71.5, 116.5, -387), Vector3(-79.5, 114, -367),
		])},
		# K6
		{"r": 13.0, "pts": PackedVector3Array([
			Vector3(153.8, 110, -207.5), Vector3(147.8, 106.3, -233.3), Vector3(138.5, 103.6, -262.2), Vector3(123, 102.1, -286),
			Vector3(106.2, 101.9, -306), Vector3(98.3, 101.9, -315.1), Vector3(87, 102.3, -328), Vector3(71.1, 104.2, -349.9),
			Vector3(54.3, 108, -374.5), Vector3(42.5, 112.6, -398),
		])},
		{"r": 13.0, "pts": PackedVector3Array([
			Vector3(147.4, 115, -189.6), Vector3(142.4, 122.5, -203.8), Vector3(136.3, 125.8, -230.1), Vector3(127.7, 125.2, -257),
			Vector3(113.4, 124.4, -278.9), Vector3(97.1, 124.2, -298.1), Vector3(89.2, 124.6, -307.2), Vector3(77.4, 127, -320.7),
			Vector3(61.3, 130, -342.9), Vector3(44, 129, -368.5), Vector3(31.7, 124.5, -393),
		])},
	]


## combat은 지름 26~54 m의 평평한 자리다. 억새와 소나무는 가장자리에만 두고 가운데는 비운다. D4, D6, D8
static func _zones() -> Array:
	return [
		{"id": "A5", "map": "m1", "kind": "combat", "pos": Vector3(115, 18.2, 162), "r": 13.0},
		{"id": "B2", "map": "m2", "kind": "combat", "pos": B2, "r": 20.0},
		{"id": "C4", "map": "m3", "kind": "combat", "pos": C4, "r": 27.0},

		# 서서 고르는 자리. clear도 땅을 고르므로 벽에서 25 m 안에는 두지 않는다. 벽 앞은 tip과 K*_look이 비운다.
		{"id": "m1_clear_yard", "map": "m1", "kind": "clear", "pos": Vector3(92, 10, 284), "r": 17.0},
		{"id": "m1_clear_ford", "map": "m1", "kind": "clear", "pos": Vector3(8, 8, 245), "r": 12.0},
		{"id": "m1_clear_court", "map": "m1", "kind": "clear", "pos": G, "r": 13.0},
		{"id": "m1_clear_fork", "map": "m1", "kind": "clear", "pos": A6, "r": 9.0},
		{"id": "m2_clear_pool", "map": "m2", "kind": "clear", "pos": Vector3(-173, 74, -388), "r": 10.0},
		{"id": "m3_clear_gate", "map": "m3", "kind": "clear", "pos": Vector3(20, 138, -331), "r": 12.0},
		{"id": "m3_clear_prow", "map": "m3", "kind": "clear", "pos": Vector3(124, 128, -156), "r": 9.0},

		# 솔숲. 솔등 숲은 x 16 서쪽에서 끝나야 V4가 열린다.
		{"id": "m1_grove_knoll", "map": "m1", "kind": "grove", "pos": Vector3(-14, 33, 148), "r": 30.0},
		{"id": "m1_grove_bank", "map": "m1", "kind": "grove", "pos": Vector3(-126, 30, 196), "r": 28.0},
		{"id": "m1_grove_house", "map": "m1", "kind": "grove", "pos": Vector3(138, 17, 290), "r": 24.0},
		{"id": "m1_grove_fold", "map": "m1", "kind": "grove", "pos": Vector3(192, 41, 108), "r": 26.0},
		{"id": "m2_grove_south", "map": "m2", "kind": "grove", "pos": Vector3(-244, 51, -130), "r": 26.0},
		{"id": "m2_grove_forest", "map": "m2", "kind": "grove", "pos": Vector3(-298, 62, -234), "r": 32.0},
		{"id": "m2_grove_bend", "map": "m2", "kind": "grove", "pos": Vector3(-322, 73, -318), "r": 26.0},
		{"id": "m2_grove_loop", "map": "m2", "kind": "grove", "pos": Vector3(-268, 61, -278), "r": 20.0},
		{"id": "m2_grove_inn", "map": "m2", "kind": "grove", "pos": Vector3(-306, 89, -396), "r": 20.0},
		{"id": "m2_grove_shelf", "map": "m2", "kind": "grove", "pos": Vector3(-110, 77, -300), "r": 18.0},
		{"id": "m3_grove_band", "map": "m3", "kind": "grove", "pos": Vector3(122, 65, -52), "r": 22.0},
		{"id": "C2", "map": "m3", "kind": "grove", "pos": Vector3(272, 77, -158), "r": 38.0},
		{"id": "m3_grove_north", "map": "m3", "kind": "grove", "pos": Vector3(152, 113, -454), "r": 26.0},
		{"id": "m3_grove_dome_west", "map": "m3", "kind": "grove", "pos": Vector3(-68, 135, -258), "r": 14.0},
		{"id": "m3_grove_dome_south", "map": "m3", "kind": "grove", "pos": Vector3(70, 127.5, -134), "r": 10.0},

		# 억새. 꼬리만 보이는 여우 자리를 함께 덮는다.
		{"id": "m1_reeds_fox", "map": "m1", "kind": "reeds", "pos": Vector3(-56, 20, 110), "r": 9.0},
		{"id": "m1_reeds_bank", "map": "m1", "kind": "reeds", "pos": Vector3(-64, 11.6, 228), "r": 10.0},
		{"id": "m1_reeds_south", "map": "m1", "kind": "reeds", "pos": Vector3(36, 6.6, 298), "r": 14.0},
		{"id": "m2_reeds_fox", "map": "m2", "kind": "reeds", "pos": Vector3(-286, 62, -266), "r": 9.0},
		{"id": "m2_reeds_pool", "map": "m2", "kind": "reeds", "pos": Vector3(-206, 74.4, -396), "r": 9.0},
		{"id": "m3_reeds_east", "map": "m3", "kind": "reeds", "pos": Vector3(206, 100.6, -358), "r": 13.0},
		{"id": "m3_reeds_north", "map": "m3", "kind": "reeds", "pos": Vector3(192, 101, -382), "r": 14.0},
		{"id": "m3_reeds_west", "map": "m3", "kind": "reeds", "pos": Vector3(128, 101.6, -366), "r": 12.0},
		{"id": "m3_reeds_south", "map": "m3", "kind": "reeds", "pos": Vector3(166, 100, -312), "r": 11.0},
	]


## 점은 하류 방향으로 적는다. 물 폭은 좁게 두고, 걷는 물길 25~40 m는 주변 지형이 만든다. D5
static func _water() -> Array:
	return [
		{"id": "m2_brook", "map": "m2", "width": 3.5, "pts": PackedVector3Array([
			Vector3(-240, 104, -528), Vector3(-224, 92, -478), Vector3(-208, 81, -438), Vector3(-190, 74.5, -407),
			Vector3(-188, 73.6, -396),
		])},
		{"id": "m2_pool", "map": "m2", "width": 22.0, "pts": PackedVector3Array([
			Vector3(-190, 73.5, -394), Vector3(-182, 73.5, -378),
		])},
		{"id": "m2_upper", "map": "m2", "width": 8.0, "pts": PackedVector3Array([
			Vector3(-186, 73.5, -386), Vector3(-196, 73.45, -362), Vector3(-203, 73.35, -340),
			Vector3(-207.6, 73.2, -318), Vector3(-209, 73, -305.4),
		])},
		# 위 물길과 이 물길은 K3 벽선 바로 앞뒤에서 끊긴다. 폭포는 그 사이에서 water.gd가 만든다.
		{"id": "m2_stream", "map": "m2", "width": 10.0, "pts": PackedVector3Array([
			Vector3(-209, 57.7, -303.6), Vector3(-209, 57.5, -298), Vector3(-216, 56.4, -278),
			Vector3(-231, 54.2, -250), Vector3(-242, 51.6, -222), Vector3(-241, 49.2, -194),
			Vector3(-229, 46, -166), Vector3(-212, 42.6, -138), Vector3(-206, 39.8, -112),
			Vector3(-199, 36.2, -80), Vector3(-188, 32.8, -50), Vector3(-183, 30.2, -24),
			Vector3(-172, 27.4, 2), Vector3(-156, 24.9, 22), Vector3(-138, 21.6, 44),
			Vector3(-126, 18, 70), Vector3(-117, 15.2, 97), Vector3(-100, 12.8, 124),
			Vector3(-78, 11, 149), Vector3(-74, 10, 178), Vector3(-52, 9.1, 204),
			Vector3(-22, 8.2, 222), Vector3(-3, 7.4, 236), Vector3(-2, 6.9, 254),
			Vector3(10, 5.8, 282), Vector3(28, 4.6, 312), Vector3(46, 3.2, 350),
			Vector3(60, 2, 385), Vector3(68, 1.4, 430), Vector3(84, 0.5, 504),
		])},
	]


## main은 산군전까지 잇는 길, side는 곁길, return은 돌을 들고 돌아오는 길이다.
## 점 사이로 계산한 최대 경사는 main 10.4도, side 11.4도, return 13.8도다. 지형에서 잰 값은 아니다.
static func _paths() -> Array:
	return [
		# --- m1 초가골 ---
		{"id": "m1_A1_A2", "map": "m1", "kind": "main", "width": 5.0, "pts": PackedVector3Array([
			A1, Vector3(62, 9.2, 275), Vector3(38, 8.6, 257), A2,
		])},
		# 물가 길. 첫 여울을 건너 서쪽 둔치를 걷고 어귀 앞에서 다시 건너온다. D2, D5, T1~T3
		{"id": "m1_A2_L1", "map": "m1", "kind": "main", "width": 5.0, "pts": PackedVector3Array([
			A2, Vector3(-2.5, 7, 245), Vector3(-21, 8.6, 244), Vector3(-45, 10, 231),
			Vector3(-68, 11.2, 211), Vector3(-88, 12.3, 184), A4, Vector3(-113, 15.8, 130),
			Vector3(-132, 19, 100), Vector3(-145, 22, 65), Vector3(-157, 24.2, 46), Vector3(-166, 25.2, 33),
			Vector3(-156, 24.75, 22), Vector3(-147, 26.2, 12), Vector3(-150, 29, -8), L1,
		])},
		{"id": "m1_L1_G", "map": "m1", "kind": "main", "width": 5.0, "pts": PackedVector3Array([
			L1, Vector3(-140, 35, -12), Vector3(-105, 38.5, -4), Vector3(-62, 42, 3), G,
		])},
		{"id": "m1_G_A6", "map": "m1", "kind": "main", "width": 5.0, "pts": PackedVector3Array([
			G, Vector3(10, 43.2, 7), Vector3(45, 41.6, 12), Vector3(80, 40, 20), Vector3(113, 37.4, 33), A6,
		])},
		# 밭 길. 집 서쪽을 지나 다랑이밭 옆으로 오른다. D4
		{"id": "m1_A1_A6", "map": "m1", "kind": "main", "width": 5.0, "pts": PackedVector3Array([
			A1, Vector3(94, 10.4, 268), Vector3(104, 11.8, 250), Vector3(125, 14, 228), Vector3(124, 15.8, 198),
			A5_LOW, Vector3(106, 18.6, 152), Vector3(106, 21.2, 132), Vector3(116, 24, 116), A5_TOP,
			Vector3(140, 30.2, 76), A6,
		])},
		{"id": "m1_A6_K2", "map": "m1", "kind": "main", "width": 5.0, "pts": PackedVector3Array([
			A6, Vector3(168, 36.8, 28), Vector3(192, 40, 6), Vector3(208, 42.8, -12), Vector3(215, 44, -25),
		])},
		{"id": "m1_A2_K1", "map": "m1", "kind": "side", "width": 3.5, "pts": PackedVector3Array([
			A2, Vector3(6, 11.2, 222), Vector3(-5, 14.4, 206), Vector3(-10, 16, 195),
		])},
		{"id": "m1_K1_A3", "map": "m1", "kind": "side", "width": 3.0, "pts": PackedVector3Array([
			Vector3(-10, 26, 187), Vector3(-20, 29.5, 172), Vector3(-27, 32.7, 157), A3,
		])},
		{"id": "m1_A3_A7", "map": "m1", "kind": "return", "width": 3.2, "pts": PackedVector3Array([
			A3, Vector3(2, 32.1, 122), Vector3(14, 28.7, 100), A7,
		])},
		{"id": "m1_A7_G", "map": "m1", "kind": "return", "width": 3.2, "pts": PackedVector3Array([
			A7, Vector3(12, 30.8, 56), Vector3(-2, 36.2, 32), Vector3(-16, 40.9, 13), G,
		])},
		{"id": "m1_A4_A7", "map": "m1", "kind": "side", "width": 3.0, "pts": PackedVector3Array([
			A4, Vector3(-80.2, 11, 146.5), Vector3(-70, 12.6, 138), Vector3(-58, 16.5, 122),
			Vector3(-40, 20.5, 103), Vector3(-14, 24, 91), A7,
		])},
		{"id": "m1_A7_A5", "map": "m1", "kind": "side", "width": 3.0, "pts": PackedVector3Array([
			A7, Vector3(55, 26.5, 88), Vector3(95, 26.2, 98), A5_TOP,
		])},
		{"id": "m1_A2_A5", "map": "m1", "kind": "side", "width": 3.5, "pts": PackedVector3Array([
			A2, Vector3(42, 10.4, 228), Vector3(70, 13.2, 206), Vector3(95, 16, 186), A5_LOW,
		])},
		{"id": "m1_A6_A8", "map": "m1", "kind": "side", "width": 2.2, "pts": PackedVector3Array([
			A6, Vector3(168, 35.4, 60), Vector3(192, 36, 71), A8,
		])},

		# --- m2 마당바위골 ---
		{"id": "m2_L1_B2", "map": "m2", "kind": "main", "width": 5.0, "pts": PackedVector3Array([
			L1, Vector3(-174, 35.4, -52), Vector3(-184, 38.9, -84), Vector3(-195, 42, -115),
			Vector3(-199, 45.2, -138), Vector3(-206, 49.2, -160), Vector3(-211, 51.2, -178), B2,
		])},
		{"id": "m2_B2_K3", "map": "m2", "kind": "main", "width": 4.5, "pts": PackedVector3Array([
			B2, Vector3(-211, 52.8, -216), Vector3(-205, 54.6, -242), Vector3(-203, 56.4, -268),
			Vector3(-203, 57.7, -288), Vector3(-205, 58, -298),
		])},
		# 폭포 왼쪽으로 올라온 사람도 얕은 여울을 건너 윗소로 간다.
		{"id": "m2_K3_B3", "map": "m2", "kind": "main", "width": 4.0, "pts": PackedVector3Array([
			Vector3(-219, 74.2, -315), Vector3(-207.6, 73.05, -318), Vector3(-198, 74, -319),
			Vector3(-191, 74.1, -332), B3_SOUTH, Vector3(-176, 74.1, -367), B3,
		])},
		# 숲길. K3을 걸어서 우회한다. 60~100 m마다 굽는다. D7
		{"id": "m2_B2_B3", "map": "m2", "kind": "main", "width": 4.0, "pts": PackedVector3Array([
			B2, Vector3(-230, 51.6, -203), Vector3(-241.5, 50.25, -208), Vector3(-254, 52.8, -214),
			Vector3(-280, 58, -235), Vector3(-299, 62, -260), Vector3(-310, 66, -290), Vector3(-303, 69.6, -324),
			Vector3(-288, 71.8, -342), B6_NORTH, Vector3(-238, 74.2, -356), Vector3(-214, 73.9, -352),
			Vector3(-200.1, 73.25, -349), B3_SOUTH,
		])},
		{"id": "m2_B6_B4", "map": "m2", "kind": "side", "width": 2.5, "pts": PackedVector3Array([
			B6_NORTH, Vector3(-272, 76.4, -371), Vector3(-284, 80.8, -393), B4,
		])},
		{"id": "m2_B4_B3", "map": "m2", "kind": "return", "width": 3.2, "pts": PackedVector3Array([
			B4, Vector3(-262, 81.6, -419), Vector3(-232, 78.6, -421), Vector3(-206, 75.8, -415),
			Vector3(-190, 74.35, -407), Vector3(-178, 74.4, -399), B3,
		])},
		# 허리길. K4를 걸어서 우회하고 처마바위 턱으로 간다.
		{"id": "m2_B3_B5", "map": "m2", "kind": "return", "width": 3.5, "pts": PackedVector3Array([
			B3, Vector3(-151, 74.5, -360), Vector3(-133, 74.5, -322), Vector3(-125, 74, -285),
			Vector3(-129, 74, -250), Vector3(-139, 74, -227), B5,
		])},
		{"id": "m2_B3_K5", "map": "m2", "kind": "main", "width": 4.0, "pts": PackedVector3Array([
			B3, Vector3(-152, 75.8, -410), Vector3(-130, 78.6, -427), Vector3(-105, 82, -435),
			Vector3(-78, 85.2, -441), Vector3(-50, 88, -452),
		])},
		# 바위틈. 처마바위 턱에서 기도굴까지 전투 없이 돌아온다. D10
		{"id": "S1", "map": "m2", "kind": "return", "width": 3.2, "pts": PackedVector3Array([
			B5, Vector3(-130, 71.5, -182), Vector3(-110, 66, -145), Vector3(-90, 58.6, -105),
			Vector3(-65, 50, -60), Vector3(-52, 47.3, -26), Vector3(-40, 45, -6), G,
		])},

		# --- m3 억새재 ---
		{"id": "m3_K5_C5", "map": "m3", "kind": "main", "width": 4.0, "pts": PackedVector3Array([
			Vector3(-38, 94, -455), Vector3(-14, 97.2, -463), Vector3(16, 101.8, -466), Vector3(45, 106.2, -462), C5,
		])},
		{"id": "m3_C1_C4", "map": "m3", "kind": "main", "width": 5.0, "pts": PackedVector3Array([
			C1, Vector3(229, 62.8, -62), Vector3(244, 66.2, -92), Vector3(255, 70, -124), Vector3(260, 74, -155),
			C2_NORTH, Vector3(257, 83, -212), Vector3(243, 87, -237), Vector3(230, 90, -260),
			Vector3(221, 93.4, -287), Vector3(204, 97, -313), Vector3(188, 99.4, -333), C4,
		])},
		{"id": "m3_C4_C5", "map": "m3", "kind": "main", "width": 4.5, "pts": PackedVector3Array([
			C4, Vector3(152, 100.6, -372), Vector3(130, 102.6, -396), Vector3(110, 105, -420),
			Vector3(90, 107.6, -441), C5,
		])},
		# 북릉과 어깨길. K6을 걸어서 우회한다.
		{"id": "m3_C5_C7", "map": "m3", "kind": "main", "width": 4.5, "pts": PackedVector3Array([
			C5, Vector3(52, 113.9, -441), Vector3(32, 118.1, -427), Vector3(12, 122.3, -413), Vector3(-5, 126, -400),
			Vector3(-7, 129.8, -376), Vector3(3, 134, -350), C7,
		])},
		{"id": "m3_C4_K6", "map": "m3", "kind": "main", "width": 4.0, "pts": PackedVector3Array([
			C4, Vector3(146, 100.6, -338), Vector3(124, 101.4, -322), Vector3(105, 102, -305),
		])},
		{"id": "m3_K6_C7", "map": "m3", "kind": "main", "width": 3.5, "pts": PackedVector3Array([
			K6_TOP, Vector3(70, 128.2, -303), Vector3(46, 133, -316), C7,
		])},
		{"id": "m3_K6_C8", "map": "m3", "kind": "side", "width": 3.2, "pts": PackedVector3Array([
			K6_TOP, Vector3(98, 124.8, -268), Vector3(107, 125.6, -244), Vector3(110, 126, -220),
			Vector3(116, 127, -188), C8,
		])},
		{"id": "C9", "map": "m3", "kind": "return", "width": 3.2, "pts": PackedVector3Array([
			C8, Vector3(143, 123.3, -164), Vector3(162, 117.6, -179), Vector3(180, 112, -195),
			Vector3(184, 107.6, -176), Vector3(180, 102.1, -152), C9_LOW,
		])},
		# 벼랑길. K2 벼랑띠 위를 따라 기도굴로 내려온다. D10
		{"id": "S2", "map": "m3", "kind": "return", "width": 3.2, "pts": PackedVector3Array([
			C9_LOW, Vector3(168, 91, -110), Vector3(135, 84, -95), Vector3(108, 77.3, -82), Vector3(80, 70, -72),
			Vector3(50, 63.2, -57), Vector3(20, 56, -40), Vector3(3, 50.5, -18), Vector3(-8, 46.8, -4), G,
		])},
		{"id": "m3_C2_S2", "map": "m3", "kind": "side", "width": 3.0, "pts": PackedVector3Array([
			C2_NORTH, Vector3(240, 83.7, -172), Vector3(218, 89.6, -152), C9_LOW,
		])},
		# 구름길. 산군전 이후 구간이라 표식과 조망만 둔다.
		{"id": "m3_C5_C10", "map": "m3", "kind": "side", "width": 4.0, "pts": PackedVector3Array([
			C5, Vector3(78, 112.4, -486), Vector3(84, 115.2, -522), Vector3(90, 118, -560),
		])},
	]


## 벽마다 왼길과 오른길이 있고, K5를 뺀 벽에는 더 오를 수 없는 빈 턱이 하나 있다. D9
## 이어지는 턱은 중심 간격 2.5 m 이하, 높이차 2.9 m 이하다. ledges 순서는 왼길, 오른길, 빈 턱이다.
## u는 foot을 위에서 본 수평 길이로 잰다.
static func _cliffs() -> Array:
	return [
		# 솔등 앞바위. 첫 등반. 중심 u 64.2, 바닥 16.
		{
			"id": "K1", "map": "m1", "name": "솔등 앞바위", "climb": Vector2(51.2, 77.2),
			"foot": PackedVector3Array([
				Vector3(-60, 17.5, 158), Vector3(-53, 17.4, 170), Vector3(-40, 16.6, 183), Vector3(-24, 16.2, 191),
				Vector3(-10, 16, 192.5), Vector3(4, 16.2, 190.5), Vector3(18, 16.9, 182), Vector3(31, 17.8, 169),
				Vector3(38, 19.2, 156),
			]),
			"top": PackedFloat32Array([17.5, 23, 25, 26, 26, 26, 24.5, 22.4, 19.2]),
			"ledges": PackedVector4Array([
				Vector4(63.2, 18.4, 2.6, 1.2), Vector4(61.2, 21, 2.4, 1.1), Vector4(62.7, 23.5, 2.6, 1.2),
				Vector4(66.2, 18.6, 2.4, 1.2), Vector4(68.7, 21.1, 2.6, 1.1), Vector4(66.3, 23.6, 2.4, 1.2),
				Vector4(71.2, 22.4, 2.2, 1.1),
			]),
		},
		# 첫벼랑. A와 C를 가르는 벼랑띠의 한가운데. 첫 턱과 끝 턱을 두 길이 함께 쓴다. 중심 u 187.2, 바닥 44.
		{
			"id": "K2", "map": "m1", "name": "첫벼랑", "climb": Vector2(165.2, 209.2),
			"foot": PackedVector3Array([
				Vector3(30, 47, -14), Vector3(48, 45.5, -20), Vector3(78, 44.6, -21), Vector3(112, 44.4, -27),
				Vector3(150, 44.2, -24), Vector3(184, 44, -30), Vector3(203, 44, -28.5), Vector3(215, 44, -28),
				Vector3(227, 44, -28.6), Vector3(246, 44.8, -32), Vector3(280, 50, -42), Vector3(312, 62, -46),
				Vector3(345, 88, -44), Vector3(362, 104, -40),
			]),
			"top": PackedFloat32Array([47, 52, 57.5, 59.5, 60, 60, 60, 60, 60, 61.5, 66, 78, 102, 104]),
			"ledges": PackedVector4Array([
				Vector4(187.2, 46.7, 3.2, 1.2),
				Vector4(184.7, 49.4, 2.4, 1.1), Vector4(182.2, 51.9, 2.6, 1.2), Vector4(184.7, 54.7, 2.4, 1.1),
				Vector4(189.7, 49.2, 2.4, 1.1), Vector4(192.2, 52.1, 2.6, 1.2), Vector4(189.7, 54.7, 2.3, 1.1),
				Vector4(187.2, 57.4, 3.2, 1.2),
				Vector4(194.7, 54.8, 2.3, 1.2),
			]),
		},
		# 폭포벽. 물줄기가 가운데를 갈라 왼길과 오른길은 바닥에서만 고른다. 중심 u 84.2, 바닥 57.8.
		{
			"id": "K3", "map": "m2", "name": "폭포벽", "climb": Vector2(54.2, 114.2),
			"foot": PackedVector3Array([
				Vector3(-291, 66.8, -309), Vector3(-283, 65.2, -305), Vector3(-262, 61.5, -299), Vector3(-240, 58.6, -300),
				Vector3(-222, 58, -303.5),
				# 물이 넘는 홈. 폭 4.8 m만 1.3 m 낮아 윗물이 턱에 막히지 않는다.
				Vector3(-212.4, 57.85, -304.24), Vector3(-211.4, 57.84, -304.32), Vector3(-209, 57.8, -304.5),
				Vector3(-206.6, 57.84, -304.22), Vector3(-205.6, 57.85, -304.11),
				Vector3(-196, 58, -303), Vector3(-180, 58.6, -297), Vector3(-172, 59, -289), Vector3(-170, 59.2, -286),
			]),
			"top": PackedFloat32Array([66.8, 71.5, 73.5, 74, 74, 74, 72.7, 72.7, 72.7, 74, 74, 74, 74, 59.2]),
			"ledges": PackedVector4Array([
				Vector4(80.2, 60.6, 2.4, 1.2), Vector4(78.2, 63.4, 2.6, 1.1), Vector4(75.7, 66, 2.4, 1.2),
				Vector4(78.2, 68.8, 2.4, 1.1), Vector4(79.7, 71.4, 2.6, 1.2),
				Vector4(88.2, 60.7, 2.4, 1.2), Vector4(90.7, 63.3, 2.4, 1.1), Vector4(88.7, 66.1, 2.4, 1.1),
				Vector4(91.2, 68.7, 2.6, 1.2), Vector4(89.2, 71.3, 2.4, 1.2),
				Vector4(73.2, 68.7, 2.2, 1.2),
			]),
		},
		# 처마바위. 가장 높은 구간 가운데 하나. 다섯째 턱에서 두 길이 만난다. 중심 u 78.6, 바닥 53.
		{
			"id": "K4", "map": "m2", "name": "처마바위", "climb": Vector2(53.6, 103.6),
			"foot": PackedVector3Array([
				Vector3(-169, 59.2, -285), Vector3(-167, 58.8, -281.5), Vector3(-163.5, 57, -262), Vector3(-158.5, 54.6, -236),
				Vector3(-156, 53.4, -222), Vector3(-156.5, 53, -208), Vector3(-158.5, 52.6, -193), Vector3(-159, 51.8, -179),
				Vector3(-154, 50.2, -160), Vector3(-148, 48, -138), Vector3(-141, 46.6, -114), Vector3(-131, 45.8, -90),
				Vector3(-118, 45.8, -72), Vector3(-106, 46.8, -62),
			]),
			"top": PackedFloat32Array([59.2, 74, 74, 74, 74, 74, 74, 73, 71, 68.5, 64, 58, 51.5, 46.8]),
			"ledges": PackedVector4Array([
				Vector4(77.5, 55.7, 2.2, 1.2), Vector4(75, 58.3, 2.4, 1.1), Vector4(72.5, 60.8, 2.4, 1.2),
				Vector4(74.5, 63.6, 2.4, 1.1), Vector4(77, 66.1, 2.4, 1.2), Vector4(75, 68.9, 2.4, 1.1),
				Vector4(77.5, 71.4, 2.2, 1.2),
				Vector4(80, 55.4, 2.2, 1.2), Vector4(82.5, 58.2, 2.4, 1.1), Vector4(85, 61, 2.4, 1.2),
				Vector4(82.5, 63.5, 2.3, 1.1), Vector4(80.5, 66.3, 2.4, 1.2), Vector4(82.5, 68.8, 2.4, 1.1),
				Vector4(80, 71.5, 2.2, 1.2),
				Vector4(87.5, 63.6, 2.3, 1.2),
			]),
		},
		# 뒷목. 짧은 벽이라 길이 하나다. 북쪽 끝은 경계 밖, 남쪽 끝은 산군바위 서면에 닿는다. 중심 u 65.7, 바닥 88.
		{
			"id": "K5", "map": "m2", "name": "뒷목", "climb": Vector2(56.7, 74.7),
			"foot": PackedVector3Array([
				Vector3(-72, 108, -512), Vector3(-64, 99, -488), Vector3(-55, 92, -474), Vector3(-49, 88.6, -462),
				Vector3(-46.5, 88, -452), Vector3(-48, 88.3, -442), Vector3(-55, 89.6, -427), Vector3(-66, 91, -410),
				Vector3(-78, 89.5, -390), Vector3(-86, 86.5, -370), Vector3(-90, 84.5, -354),
			]),
			"top": PackedFloat32Array([108, 107, 101, 94.4, 94, 94.4, 102, 111, 116, 113, 84.5]),
			"ledges": PackedVector4Array([
				Vector4(64.7, 90.1, 2.4, 1.2), Vector4(66.7, 92.1, 2.4, 1.2),
			]),
		},
		# 범벼랑. 억새재와 높은 선반을 가른다. 중심 u 124.2, 바닥 102.
		{
			"id": "K6", "map": "m3", "name": "범벼랑", "climb": Vector2(96.2, 152.2),
			"foot": PackedVector3Array([
				Vector3(154, 114, -192), Vector3(149, 110, -206), Vector3(143, 106.5, -232), Vector3(134, 104, -260),
				Vector3(119, 102.4, -283), Vector3(110.2, 102, -293.6), Vector3(102.4, 102, -302.7), Vector3(94.5, 102, -311.8),
				Vector3(83, 102.6, -325), Vector3(67, 104.5, -347), Vector3(50, 108.5, -372), Vector3(38, 113, -396),
				Vector3(31, 117.5, -412),
			]),
			"top": PackedFloat32Array([114, 122, 125.5, 125, 124, 124, 124, 124, 126, 129, 128, 123.5, 117.5]),
			"ledges": PackedVector4Array([
				Vector4(122.2, 104.7, 2.4, 1.2), Vector4(119.7, 107.4, 2.4, 1.1), Vector4(117.2, 110.2, 2.4, 1.2),
				Vector4(119.7, 113, 2.3, 1.1), Vector4(122.2, 115.7, 2.4, 1.2), Vector4(120.2, 118.5, 2.4, 1.1),
				Vector4(122.7, 121.2, 2.4, 1.2),
				Vector4(125.7, 104.8, 2.4, 1.2), Vector4(128.2, 107.6, 2.4, 1.1), Vector4(130.7, 110.3, 2.4, 1.2),
				Vector4(133.2, 113, 2.6, 1.1), Vector4(130.7, 115.8, 2.4, 1.2), Vector4(128.2, 118.5, 2.4, 1.1),
				Vector4(125.7, 121.2, 2.4, 1.2),
				Vector4(114.7, 113.1, 2.3, 1.2),
			]),
		},
	]


## 구도를 정하는 소품만 손으로 놓는다. 나머지 숲과 억새는 zones가 맡는다. y는 배치할 때 지면에 맞는다.
## cairn은 소원성취돌로 가는 길목에만 두고, 가까울수록 크다. D7
static func _props() -> Array:
	return [
		# --- 초가집 마당. 집은 오른쪽 앞, 여울은 왼쪽 앞으로 열린다. D3 ---
		{"kind": "house", "pos": Vector3(108, 10.9, 270), "yaw": -45.0},
		{"kind": "rock", "pos": Vector3(97, 10.1, 281), "yaw": 20.0, "scale": 0.7},
		{"kind": "rock", "pos": Vector3(80, 9.4, 300), "yaw": 110.0, "scale": 0.5},
		{"kind": "rock", "pos": Vector3(117, 12, 262), "yaw": -60.0, "scale": 0.9},
		{"kind": "rock", "pos": Vector3(120, 12.4, 276), "yaw": -85.0, "scale": 0.8},
		{"kind": "pine", "pos": Vector3(121, 13, 256), "yaw": 30.0, "scale": 1.1},
		{"kind": "pine", "pos": Vector3(126, 14, 284), "yaw": 200.0, "scale": 1.25},
		{"kind": "pine", "pos": Vector3(114, 11.8, 298), "yaw": 95.0, "scale": 0.9},
		# --- 여울과 물길의 너럭바위. D5 ---
		{"kind": "rock", "pos": Vector3(-9, 7.6, 239), "yaw": 15.0, "scale": 0.35},
		{"kind": "rock", "pos": Vector3(4, 7.4, 251), "yaw": 70.0, "scale": 0.35},
		{"kind": "rock", "pos": Vector3(-7, 7.2, 252), "yaw": 140.0, "scale": 0.45},
		{"kind": "rock", "pos": Vector3(3, 7.6, 236), "yaw": 220.0, "scale": 0.4},
		{"kind": "rock", "pos": Vector3(14, 6, 290), "yaw": 35.0, "scale": 0.9},
		{"kind": "rock", "pos": Vector3(36, 4.6, 330), "yaw": 80.0, "scale": 1.1},
		{"kind": "rock", "pos": Vector3(-64, 9.8, 192), "yaw": 130.0, "scale": 1.0},
		{"kind": "rock", "pos": Vector3(-96, 12.6, 130), "yaw": 40.0, "scale": 1.2},
		{"kind": "rock", "pos": Vector3(-121, 16.4, 86), "yaw": 65.0, "scale": 1.3},
		{"kind": "rock", "pos": Vector3(-145, 22.8, 34), "yaw": 120.0, "scale": 1.0},
		{"kind": "rock", "pos": Vector3(-179, 29, -12), "yaw": 10.0, "scale": 1.4},
		# 물골 어귀를 좁히는 두 바위
		{"kind": "rock", "pos": Vector3(-197, 34, -10), "yaw": 75.0, "scale": 2.4},
		{"kind": "rock", "pos": Vector3(-150, 43, -50), "yaw": -70.0, "scale": 2.0},
		# --- 솔등. 앞 다섯 그루가 V2에서 산군바위를 가린다. D2 ---
		{"kind": "pine", "pos": Vector3(3, 33.2, 150), "yaw": 10.0, "scale": 1.2},
		{"kind": "pine", "pos": Vector3(9, 32.6, 147), "yaw": 160.0, "scale": 1.3},
		{"kind": "pine", "pos": Vector3(14, 31.4, 153), "yaw": 250.0, "scale": 1.1},
		{"kind": "pine", "pos": Vector3(6, 32.4, 158), "yaw": 80.0, "scale": 1.0},
		{"kind": "pine", "pos": Vector3(12, 31.6, 141), "yaw": 310.0, "scale": 1.2},
		{"kind": "pine", "pos": Vector3(-26, 33, 143), "yaw": 45.0, "scale": 1.25},
		{"kind": "pine", "pos": Vector3(-33, 30, 150), "yaw": 190.0, "scale": 1.0},
		{"kind": "rock", "pos": Vector3(-32, 16.3, 197), "yaw": 20.0, "scale": 1.5},
		{"kind": "rock", "pos": Vector3(14, 16.2, 191), "yaw": -30.0, "scale": 1.2},
		{"kind": "rock", "pos": Vector3(25, 16.8, 184), "yaw": -45.0, "scale": 1.6},
		{"kind": "rock", "pos": Vector3(-3, 26.3, 188.6), "yaw": 5.0, "scale": 0.6},
		{"kind": "cairn", "pos": Vector3(10, 28.6, 101), "scale": 0.7},
		{"kind": "cairn", "pos": Vector3(-2.5, 33, 119), "scale": 0.95},
		{"kind": "cairn", "pos": Vector3(-15, 28.2, 176), "scale": 0.8},
		# --- 다랑이밭 석축. 모닥불과 표적 사이 x 111~121은 비운다. D4 ---
		{"kind": "rock", "pos": Vector3(124, 18.9, 150), "yaw": 5.0, "scale": 0.55},
		{"kind": "rock", "pos": Vector3(128, 19, 151), "yaw": 190.0, "scale": 0.55},
		{"kind": "rock", "pos": Vector3(132, 19.2, 153), "yaw": -20.0, "scale": 0.6},
		{"kind": "rock", "pos": Vector3(136, 19.6, 156), "yaw": 150.0, "scale": 0.55},
		{"kind": "rock", "pos": Vector3(114, 20.6, 138.6), "yaw": 0.0, "scale": 0.55},
		{"kind": "rock", "pos": Vector3(118.5, 20.7, 138), "yaw": 185.0, "scale": 0.6},
		{"kind": "rock", "pos": Vector3(123, 20.8, 138.6), "yaw": -10.0, "scale": 0.55},
		{"kind": "rock", "pos": Vector3(127.5, 21, 140), "yaw": 165.0, "scale": 0.55},
		{"kind": "rock", "pos": Vector3(132, 21.4, 142.4), "yaw": -25.0, "scale": 0.6},
		{"kind": "rock", "pos": Vector3(116, 22, 129.6), "yaw": 8.0, "scale": 0.55},
		{"kind": "rock", "pos": Vector3(120.5, 22.2, 129.4), "yaw": 178.0, "scale": 0.55},
		{"kind": "rock", "pos": Vector3(125, 22.5, 130.4), "yaw": -12.0, "scale": 0.6},
		{"kind": "rock", "pos": Vector3(129.5, 22.9, 132.2), "yaw": 160.0, "scale": 0.55},
		{"kind": "rock", "pos": Vector3(122, 23.6, 121), "yaw": 0.0, "scale": 0.55},
		{"kind": "rock", "pos": Vector3(126.5, 23.9, 122), "yaw": 170.0, "scale": 0.6},
		{"kind": "rock", "pos": Vector3(131, 24.4, 124), "yaw": -20.0, "scale": 0.55},
		# --- 장인 터. 주름 사이 좁은 목으로 들어간다. D11 ---
		{"kind": "house", "pos": Vector3(224, 36.6, 87), "yaw": -110.0, "scale": 0.8},
		{"kind": "rock", "pos": Vector3(206, 36.2, 93), "yaw": 30.0, "scale": 0.8},
		{"kind": "rock", "pos": Vector3(177, 37.4, 73), "yaw": 60.0, "scale": 1.1},
		{"kind": "rock", "pos": Vector3(187, 38.6, 55), "yaw": -40.0, "scale": 1.4},
		{"kind": "pine", "pos": Vector3(232, 38.6, 73), "yaw": 120.0, "scale": 0.95},
		# --- 기도굴 양옆. 앞마당과 두 지름길 입구는 비운다. D10 ---
		{"kind": "rock", "pos": Vector3(-38, 45.8, -17), "yaw": 25.0, "scale": 1.6},
		{"kind": "rock", "pos": Vector3(-12, 45.8, -18), "yaw": -20.0, "scale": 1.6},
		{"kind": "pine", "pos": Vector3(-38, 51, -33), "yaw": 60.0, "scale": 1.0},

		# --- 마당바위골 물길 ---
		{"kind": "rock", "pos": Vector3(-195, 35, -62), "yaw": 95.0, "scale": 1.1},
		{"kind": "rock", "pos": Vector3(-207, 38.5, -98), "yaw": 20.0, "scale": 1.3},
		{"kind": "rock", "pos": Vector3(-220, 44.4, -151), "yaw": 145.0, "scale": 1.2},
		{"kind": "rock", "pos": Vector3(-240, 48.6, -181), "yaw": 50.0, "scale": 1.0},
		{"kind": "rock", "pos": Vector3(-246, 51.8, -220), "yaw": 115.0, "scale": 1.2},
		{"kind": "rock", "pos": Vector3(-239, 53.6, -238), "yaw": 5.0, "scale": 1.4},
		{"kind": "rock", "pos": Vector3(-220, 56.2, -270), "yaw": 85.0, "scale": 1.1},
		{"kind": "rock", "pos": Vector3(-195, 52, -184), "yaw": 30.0, "scale": 0.9},
		{"kind": "rock", "pos": Vector3(-226, 52.4, -215), "yaw": -35.0, "scale": 1.1},
		# --- 폭포벽과 윗소. 모퉁이 큰 바위는 K3과 K4 사이 틈을 막는다 ---
		{"kind": "rock", "pos": Vector3(-228, 57.9, -296), "yaw": 15.0, "scale": 1.4},
		{"kind": "rock", "pos": Vector3(-189, 58.2, -291), "yaw": -25.0, "scale": 1.2},
		{"kind": "rock", "pos": Vector3(-173, 59, -287), "yaw": -45.0, "scale": 3.6},
		{"kind": "rock", "pos": Vector3(-220, 74.2, -307), "yaw": 5.0, "scale": 0.8},
		{"kind": "rock", "pos": Vector3(-198, 74.2, -399), "yaw": 70.0, "scale": 1.2},
		{"kind": "rock", "pos": Vector3(-185, 74.2, -399.6), "yaw": 160.0, "scale": 0.7},  # m2_B4_B3 길 중심에서 3.4 m 물가 쪽. 윗줄 바위와 개울 어귀를 마주 낀다
		{"kind": "rock", "pos": Vector3(-202, 74.2, -377), "yaw": 35.0, "scale": 1.4},
		# --- 처마바위 턱과 허리길. D9 ---
		{"kind": "rock", "pos": Vector3(-154.4, 74.2, -199), "yaw": -90.0, "scale": 0.8},
		{"kind": "pine", "pos": Vector3(-149, 74.2, -202), "yaw": 240.0, "scale": 0.9},
		{"kind": "cairn", "pos": Vector3(-149.5, 74.2, -219), "scale": 0.9},
		{"kind": "pine", "pos": Vector3(-112, 76, -272), "yaw": 15.0, "scale": 1.1},
		{"kind": "pine", "pos": Vector3(-110, 76.6, -318), "yaw": 130.0, "scale": 1.2},
		{"kind": "pine", "pos": Vector3(-146, 74.4, -300), "yaw": 280.0, "scale": 0.9},
		# --- 숲길 돌탑. 주막터로 갈수록 커진다. D7 ---
		{"kind": "cairn", "pos": Vector3(-264.4, 55.6, -227.8), "scale": 0.7},
		{"kind": "cairn", "pos": Vector3(-300.6, 64.2, -276.4), "scale": 0.85},
		{"kind": "cairn", "pos": Vector3(-292.3, 70.9, -330.3), "scale": 1.0},
		{"kind": "cairn", "pos": Vector3(-268.9, 76.4, -372.5), "scale": 1.15},
		{"kind": "cairn", "pos": Vector3(-281, 80.8, -394.7), "scale": 1.3},
		# --- 주막터. D11 ---
		{"kind": "house", "pos": Vector3(-300, 85.2, -419), "yaw": 55.0, "scale": 0.9},
		{"kind": "rock", "pos": Vector3(-301, 85.4, -402), "yaw": 100.0, "scale": 0.8},
		{"kind": "pine", "pos": Vector3(-310, 87.4, -408), "yaw": 20.0, "scale": 1.2},
		{"kind": "pine", "pos": Vector3(-286, 84.4, -425), "yaw": 210.0, "scale": 0.9},
		# --- 뒷목 ---
		{"kind": "rock", "pos": Vector3(-57, 88.6, -467), "yaw": 60.0, "scale": 1.2},
		{"kind": "rock", "pos": Vector3(-58, 88.8, -432), "yaw": 100.0, "scale": 1.0},
		{"kind": "pine", "pos": Vector3(-120, 85, -448), "yaw": 70.0, "scale": 1.2},
		{"kind": "pine", "pos": Vector3(-94, 87.4, -453), "yaw": 330.0, "scale": 1.0},

		# --- 벼랑띠 위 솔 다섯. 초가골에서 보는 하늘선이다. D1 ---
		{"kind": "pine", "pos": Vector3(60, 57, -35), "yaw": 25.0, "scale": 1.0},
		{"kind": "pine", "pos": Vector3(96, 61, -41), "yaw": 300.0, "scale": 1.2},
		{"kind": "pine", "pos": Vector3(138, 62.4, -42), "yaw": 110.0, "scale": 1.1},
		{"kind": "pine", "pos": Vector3(176, 63.4, -47), "yaw": 215.0, "scale": 1.3},
		{"kind": "pine", "pos": Vector3(258, 66, -52), "yaw": 50.0, "scale": 1.1},
		{"kind": "rock", "pos": Vector3(205, 60.4, -37), "yaw": 10.0, "scale": 1.0},
		{"kind": "rock", "pos": Vector3(222.5, 60.2, -32), "yaw": -5.0, "scale": 0.8},
		{"kind": "rock", "pos": Vector3(233, 60.8, -39), "yaw": -20.0, "scale": 1.2},
		# --- 벼랑길 바깥쪽 바위 ---
		{"kind": "rock", "pos": Vector3(36, 58.6, -42), "yaw": 40.0, "scale": 0.6},
		{"kind": "rock", "pos": Vector3(96, 73, -70), "yaw": 160.0, "scale": 0.6},
		{"kind": "rock", "pos": Vector3(124, 79.4, -84), "yaw": 25.0, "scale": 0.7},
		{"kind": "rock", "pos": Vector3(152, 86, -96), "yaw": 200.0, "scale": 0.7},
		# --- 솔숲. 길 좌우로 엇갈려 선다 ---
		{"kind": "pine", "pos": Vector3(247, 72, -146), "yaw": 35.0, "scale": 1.2},
		{"kind": "pine", "pos": Vector3(269, 75.4, -148), "yaw": 170.0, "scale": 1.35},
		{"kind": "pine", "pos": Vector3(250, 75, -163), "yaw": 260.0, "scale": 1.0},
		{"kind": "pine", "pos": Vector3(273, 78.4, -172), "yaw": 95.0, "scale": 1.3},
		{"kind": "pine", "pos": Vector3(252, 80, -193), "yaw": 320.0, "scale": 1.1},
		{"kind": "pine", "pos": Vector3(241, 91, -269), "yaw": 60.0, "scale": 1.1},
		{"kind": "pine", "pos": Vector3(215, 92.4, -262), "yaw": 185.0, "scale": 0.9},
		# --- 억새재 가장자리. 가운데 지름 54 m는 비운다. D8 ---
		{"kind": "rock", "pos": Vector3(199, 100.2, -342), "yaw": 45.0, "scale": 1.1},
		{"kind": "rock", "pos": Vector3(183, 100.6, -381), "yaw": 120.0, "scale": 0.9},
		{"kind": "rock", "pos": Vector3(141, 101, -362), "yaw": -15.0, "scale": 0.8},
		{"kind": "rock", "pos": Vector3(125, 102.4, -289), "yaw": 130.0, "scale": 1.4},
		{"kind": "rock", "pos": Vector3(88, 102.6, -332), "yaw": 115.0, "scale": 1.3},
		{"kind": "rock", "pos": Vector3(105.4, 124.2, -292.7), "yaw": 130.0, "scale": 0.8},
		# --- 되돌이길과 범바위. 외솔은 시작 마당에서 보이는 표지다. V1 ---
		{"kind": "cairn", "pos": Vector3(184, 101, -140), "scale": 0.7},
		{"kind": "cairn", "pos": Vector3(185, 110, -187), "scale": 0.85},
		{"kind": "cairn", "pos": Vector3(150, 121.4, -162), "scale": 1.0},
		{"kind": "cairn", "pos": Vector3(131, 127.4, -163), "scale": 1.15},
		{"kind": "rock", "pos": Vector3(169, 114, -196), "yaw": 75.0, "scale": 1.0},
		{"kind": "pine", "pos": Vector3(131, 127.4, -150), "yaw": 220.0, "scale": 1.6},
		{"kind": "rock", "pos": Vector3(117, 128, -147), "yaw": 15.0, "scale": 0.9},
		# --- 북릉, 어깨길, 바위문 ---
		{"kind": "pine", "pos": Vector3(88, 110, -472), "yaw": 140.0, "scale": 1.0},
		{"kind": "pine", "pos": Vector3(40, 119, -411), "yaw": 30.0, "scale": 1.0},
		{"kind": "pine", "pos": Vector3(-20, 126, -388), "yaw": 205.0, "scale": 1.2},
		{"kind": "pine", "pos": Vector3(-22, 131, -362), "yaw": 85.0, "scale": 1.1},
		{"kind": "rock", "pos": Vector3(2, 140, -313), "yaw": 150.0, "scale": 2.4},
		{"kind": "rock", "pos": Vector3(38, 141, -306), "yaw": 170.0, "scale": 2.4},
		# 구름길 표지. 새재 길가 정자(m41)에서 빌린 실루엣이다. C10
		{"kind": "pavilion", "pos": Vector3(101, 118.8, -552), "yaw": -15.0, "scale": 0.9},
		# --- 산군바위 턱에 붙은 솔. m33 ---
		{"kind": "pine", "pos": Vector3(-68, 135, -272), "yaw": 75.0, "scale": 1.1},
		{"kind": "pine", "pos": Vector3(-65, 131.6, -200), "yaw": 290.0, "scale": 1.0},
		{"kind": "pine", "pos": Vector3(-27, 120, -126), "yaw": 15.0, "scale": 1.2},
		{"kind": "pine", "pos": Vector3(64, 127, -129), "yaw": 180.0, "scale": 1.0},
		{"kind": "pine", "pos": Vector3(52, 156, -224), "yaw": 125.0, "scale": 0.9},
		{"kind": "pine", "pos": Vector3(-14, 160, -216), "yaw": 40.0, "scale": 0.8},
	]


## 돌은 A 1개, B 2개, C 1개. 여우의 reveals는 그 자리의 points id다.
## 모닥불은 표적에서 7 m 떨어진다. 불을 사이에 두고 표적 맞은편에 서서 찬다.
static func _points() -> Array:
	return [
		# --- m1 초가골 ---
		{"id": "A1", "map": "m1", "kind": "start", "name": "초가집 마당", "pos": A1, "yaw": 188.0},
		{"id": "G", "map": "m1", "kind": "prayer", "name": "산군바위 기도굴", "pos": Vector3(-25, 44, -7), "yaw": 12.0, "r": 5.0, "altar": true},
		{"id": "A3", "map": "m1", "kind": "wish", "name": "솔등의 소원성취돌", "pos": A3},
		{"id": "A8", "map": "m1", "kind": "artisan", "name": "장인 터", "pos": A8, "yaw": -70.0, "r": 4.0},
		{"id": "m1_fox", "map": "m1", "kind": "fox", "name": "물가 억새여우", "pos": Vector3(-55, 20, 110), "yaw": 60.0, "r": 4.0, "reveals": ["A8"]},
		{"id": "m1_fire", "map": "m1", "kind": "fire", "name": "다랑이밭 모닥불", "pos": Vector3(116, 19.6, 146), "target": Vector3(115.6, 18.3, 153)},
		{"id": "m1_tip_start", "map": "m1", "kind": "tip", "name": "마당", "pos": Vector3(90, 10, 288), "r": 8.0,
			"text": "북쪽 바위산이 산군바위입니다. 왼쪽 여울이나 오른쪽 밭길로 오르세요. 달리기 {run}, 지도 {map}"},
		{"id": "m1_tip_ford", "map": "m1", "kind": "tip", "name": "여울 갈림길", "pos": Vector3(19, 8.1, 246), "r": 6.0,
			"text": "왼쪽은 물가 길, 앞은 솔등 절벽, 오른쪽은 밭길입니다. 모두 산군바위 밑 기도굴에서 만납니다."},
		{"id": "m1_tip_climb", "map": "m1", "kind": "tip", "name": "솔등 앞바위", "pos": Vector3(-6, 14.8, 204), "r": 7.0, "once": "climb",
			"text": "{gaze} 길게 눌러 절벽을 올려다보고 튀어나온 턱을 고르세요. 턱 쪽으로 방향을 잡고 {jump}"},
		{"id": "m1_tip_kick", "map": "m1", "kind": "tip", "name": "다랑이밭", "pos": Vector3(107, 18.8, 150), "r": 7.0, "once": "stun",
			"text": "모닥불 위쪽에 서서 아래 허수아비를 바라보고 {kick}. 불씨에 맞은 적은 잠시 기절합니다."},
		{"id": "m1_tip_altar", "map": "m1", "kind": "tip", "name": "기도굴", "pos": Vector3(-25, 44, 2), "r": 6.0,
			"text": "소원성취돌은 한 번에 하나만 듭니다. 칼을 뽑으면 떨어집니다. 돌을 들고 기단 앞에서 {interact}"},
		{"id": "m1_tip_ways", "map": "m1", "kind": "tip", "name": "기도굴 갈림길", "pos": Vector3(4, 43.4, 6), "r": 6.0,
			"text": "서쪽은 마당바위골, 동쪽은 첫벼랑입니다. 북서쪽 바위틈과 북동쪽 벼랑길은 산 위에서 돌아오는 지름길입니다."},

		# --- m2 마당바위골 ---
		{"id": "B5", "map": "m2", "kind": "wish", "name": "처마바위의 소원성취돌", "pos": Vector3(-153, 74, -212)},
		{"id": "B4", "map": "m2", "kind": "wish", "name": "주막터의 소원성취돌", "pos": B4},
		{"id": "m2_fox", "map": "m2", "kind": "fox", "name": "숲길 억새여우", "pos": Vector3(-285, 62, -265), "yaw": -40.0, "r": 4.0, "reveals": ["B4"]},
		{"id": "m2_fire_west", "map": "m2", "kind": "fire", "name": "마당바위 서쪽 모닥불", "pos": Vector3(-224, 52, -186), "target": Vector3(-219, 52, -191)},
		{"id": "m2_fire_east", "map": "m2", "kind": "fire", "name": "마당바위 동쪽 모닥불", "pos": Vector3(-204, 52, -206), "target": Vector3(-209, 52, -201)},
		{"id": "m2_tip_yard", "map": "m2", "kind": "tip", "name": "마당바위", "pos": Vector3(-210, 51, -175), "r": 7.0, "once": "stun",
			"text": "모닥불을 사이에 두고 허수아비를 바라보며 {kick}. 불씨에 맞은 적은 잠시 기절합니다."},
		{"id": "m2_tip_brow", "map": "m2", "kind": "tip", "name": "처마바위", "pos": Vector3(-166, 53, -207), "r": 6.0, "once": "climb",
			"text": "{gaze} 길게 눌러 절벽을 올려다보고 튀어나온 턱을 고르세요. 턱 쪽으로 방향을 잡고 {jump}"},
		{"id": "m2_tip_fall", "map": "m2", "kind": "tip", "name": "폭포벽", "pos": Vector3(-204, 57.4, -283), "r": 6.0,
			"text": "폭포 양옆에 오르는 턱이 있습니다. 마당바위 서쪽 숲길로 돌아 걸어 올라갈 수도 있습니다."},
		{"id": "m2_tip_pool", "map": "m2", "kind": "tip", "name": "폭포벽 밑", "pos": Vector3(-205, 58, -298), "r": 5.0, "once": "climb",
			"text": "{gaze} 길게 눌러 절벽을 올려다보고 튀어나온 턱을 고르세요. 턱 쪽으로 방향을 잡고 {jump}"},
		{"id": "m2_tip_neck", "map": "m2", "kind": "tip", "name": "뒷목", "pos": Vector3(-56, 87.4, -450), "r": 6.0, "once": "climb",
			"text": "{gaze} 길게 눌러 절벽을 올려다보고 튀어나온 턱을 고르세요. 턱 쪽으로 방향을 잡고 {jump}"},

		# --- m3 억새재 ---
		{"id": "C8", "map": "m3", "kind": "wish", "name": "범바위의 소원성취돌", "pos": Vector3(123, 128, -156)},
		{"id": "m3_fox", "map": "m3", "kind": "fox", "name": "억새재 억새여우", "pos": Vector3(195, 101, -375), "yaw": 150.0, "r": 4.0, "reveals": ["C8"]},
		{"id": "m3_fire", "map": "m3", "kind": "fire", "name": "억새재 모닥불", "pos": Vector3(158, 100, -343), "target": Vector3(164.9, 100, -344.2)},  # 표적은 m3_C4_K6 길 중심에서 2.9 m 남쪽. 불과는 7 m
		{"id": "m1_tip_wall", "map": "m1", "kind": "tip", "name": "첫벼랑", "pos": Vector3(208, 42.8, -12), "r": 7.0, "once": "climb",
			"text": "{gaze} 길게 눌러 절벽을 올려다보고 튀어나온 턱을 고르세요. 턱 쪽으로 방향을 잡고 {jump}"},
		{"id": "m3_tip_pass", "map": "m3", "kind": "tip", "name": "억새재", "pos": Vector3(184, 99.6, -337), "r": 7.0, "once": "stun",
			"text": "모닥불을 사이에 두고 허수아비를 바라보며 {kick}. 불씨에 맞은 적은 잠시 기절합니다."},
		{"id": "m3_tip_fork", "map": "m3", "kind": "tip", "name": "억새재 갈림길", "pos": Vector3(150, 100.4, -346), "r": 6.0,
			"text": "왼쪽 범벼랑을 오르면 바위문이 가깝습니다. 오른쪽 북릉은 멀지만 끝까지 걸어서 갑니다."},
		{"id": "m3_tip_cliff", "map": "m3", "kind": "tip", "name": "범벼랑", "pos": Vector3(110, 101.8, -309), "r": 6.0, "once": "climb",
			"text": "{gaze} 길게 눌러 절벽을 올려다보고 튀어나온 턱을 고르세요. 턱 쪽으로 방향을 잡고 {jump}"},
		{"id": "m3_tip_gate", "map": "m3", "kind": "tip", "name": "산군 바위문 앞", "pos": Vector3(18, 137.6, -333), "r": 8.0,
			"text": "절벽 하나를 끝까지 오르고 모닥불로 허수아비를 기절시키면 문이 열립니다. 둘 다 동쪽 억새재에서 할 수 있습니다. 돌은 없어도 됩니다. 문 앞에서 {interact}"},
		{"id": "C7", "map": "m3", "kind": "boss", "name": "산군 바위문", "pos": C7, "yaw": 160.0, "r": 5.0},
		{"id": "m3_tip_cloud", "map": "m3", "kind": "tip", "name": "구름길", "pos": Vector3(89, 117.6, -553), "r": 7.0,
			"text": "산군전을 마치면 이 구름길로 이어집니다."},
	]


## 이 선 위에는 나무와 큰 바위를 두지 않는다. V1~V5는 설계 ID다.
## V2는 솔등 소나무까지만 비운다. 그 뒤 산군바위는 소나무에 가려야 한다.
static func _views() -> Array:
	return [
		{"id": "V1", "map": "m1", "pos": Vector3(90, 11.6, 290), "look": SUMMIT},
		{"id": "V1_pine", "map": "m1", "pos": Vector3(90, 11.6, 290), "look": Vector3(130, 137, -148)},
		{"id": "V2", "map": "m1", "pos": Vector3(10, 12.6, 220), "look": Vector3(9.5, 37, 168)},
		{"id": "V3", "map": "m1", "pos": Vector3(-90, 14.6, 155), "look": SUMMIT},
		{"id": "V3_field", "map": "m1", "pos": Vector3(115, 19.6, 170), "look": SUMMIT},
		{"id": "V4", "map": "m1", "pos": Vector3(-25, 45.6, 0), "look": Vector3(108, 14.5, 270)},
		# V5는 C8에서 남쪽으로 9 m, 범바위 턱 앞에 선 사람의 눈이다. C8에서는 6~7 m 앞 턱이 초가집을 가린다.
		# 실측(x 125, 지면+1.6 m, 지형만): 시선이 z -152까지는 턱에 막히고 z -151~-141에서는 지붕에 닿는다.
		# 카메라는 사람 뒤 5 m, 발 위 1.95 m다(view.gd 기본 각도). z -146에 서면 카메라는 z -151이고 턱 위로 0.36 m가 남는다(계산).
		# 턱은 z -143부터 50도가 넘어 설 수 없다(한계 42도). 그래서 3 m 안쪽 평지에 세웠다.
		# 검수 기록: docs/qa.md의 '지형과 시야'
		{"id": "V5", "map": "m3", "pos": Vector3(125, 129.3, -146), "look": Vector3(108, 14.5, 270)},
		{"id": "m1_view_gorge", "map": "m1", "pos": Vector3(-15, 37.6, 145), "look": Vector3(-170, 34, -25)},
		{"id": "m1_view_wall", "map": "m1", "pos": Vector3(-15, 37.6, 145), "look": Vector3(215, 58, -28)},
		{"id": "m2_view_brow", "map": "m2", "pos": Vector3(-215, 53.6, -195), "look": Vector3(-153, 74.8, -212)},
		{"id": "m2_view_fall", "map": "m2", "pos": Vector3(-207, 55.8, -236), "look": Vector3(-209, 72, -304)},
		{"id": "m3_view_gate", "map": "m3", "pos": Vector3(170, 101.6, -350), "look": Vector3(20, 152, -312)},
		{"id": "K1_look", "map": "m1", "pos": Vector3(4, 13.2, 220), "look": Vector3(-9, 25, 192)},
		{"id": "K2_look", "map": "m1", "pos": Vector3(196, 42, 2), "look": Vector3(215, 59, -28)},
		{"id": "K3_look", "map": "m2", "pos": Vector3(-203, 58, -270), "look": Vector3(-209, 73, -304)},
		{"id": "K4_look", "map": "m2", "pos": Vector3(-192, 53.6, -204), "look": Vector3(-156.5, 73, -208)},
		{"id": "K5_look", "map": "m2", "pos": Vector3(-76, 87, -441), "look": Vector3(-46.5, 94, -452)},
		{"id": "K6_look", "map": "m3", "pos": Vector3(126, 103, -323), "look": Vector3(102, 123, -303)},
	]
