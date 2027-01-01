extends "res://art/shared/season/turn.gd"
## 2스테이지(D–F)의 셰이더를 봄볕으로 돌린다. 한낮의 셰이더를 읽어 사본만 만들고 글은 고치지 않는다(turn.gd).
## 볕을 받지 않는 물, 물보라, 먼 산은 한낮의 것을 그대로 쓴다. 물빛은 7개 맵이 함께 맞춘 값이다.

const KINDS := {
	"crown.gdshaderinc": "BL_LEAF",
	"meadow.gdshaderinc": "BL_TURF",
	"varying vec3 facing;": "BL_PETAL",  # 공중의 꽃잎(firstlight/flying_petals.gdshader)
}


func _init() -> void:
	super("res://art/shared/season/bloom/")


func relight(day: Shader) -> Shader:
	return super(day) if day.code.contains("void light(") or day.code.contains("meadow.gdshaderinc") else day


func _kind(code: String) -> String:
	for mark: String in KINDS:
		if code.contains(mark):
			return "#define %s\n" % KINDS[mark]
	return ""
