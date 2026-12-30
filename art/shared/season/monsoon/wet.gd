extends "res://art/shared/season/turn.gd"
## 3스테이지(G–I)의 장마를 칠하는 붓. 맑은 날의 셰이더를 이 폴더의 빛으로 돌린 사본을 쓴다(turn.gd).
## 재질은 새로 만들지 않고 셰이더만 바꾼다. 배치 도구와 grove.gd가 쥔 재질은 그대로다.

const LINES := {  # 빛을 받지 않는 재질은 다 칠한 색을 fragment()의 끝에서 적신다
	"ss_galpil": "ALBEDO=mon_river(ALBEDO,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,INV_VIEW_MATRIX[3].xyz);",
	"ss_current": "ALBEDO=mon_fall(ALBEDO,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,INV_VIEW_MATRIX[3].xyz);",
	"tier=": "ALBEDO=mon_range(ALBEDO,UV.x);",
	"uniform bool bed": "ALBEDO=mon_jade(ALBEDO);",
}


func _init() -> void:
	super("res://art/shared/season/monsoon/")


func _kind(code: String) -> String:
	if code.contains("sansu_land.gdshaderinc") and code.contains("root_mask"):
		return "#define MON_LAND\n"
	if code.contains("meadow.gdshaderinc"):
		return "#define MON_TURF\n"
	if code.contains("uniform int pigment"):  # 건축 채색. 나무의 붓을 빌려 쓰지만 기와와 화강암도 이 셰이더다
		return "#define MON_HOUSE\n"
	if code.contains("sansu_bark.gdshaderinc"):
		return "#define MON_WOOD\n"
	return "#define MON_LEAF\n" if code.contains("crown.gdshaderinc") else "#define MON_STONE\n"


func _finish(code: String) -> String:
	if not code.contains("unshaded"):
		return code
	for mark: String in LINES:
		if code.contains(mark):
			return _close(code, LINES[mark])
	return code


## fragment()의 닫는 괄호 앞에 한 줄을 넣는다.
static func _close(code: String, line: String) -> String:
	var deep := 0
	for i in range(code.find("{", code.find("void fragment()")), code.length()):
		if code[i] == "{":
			deep += 1
		elif code[i] == "}":
			deep -= 1
			if deep == 0:
				return code.insert(i, "\t" + line + "\n")
	return code
