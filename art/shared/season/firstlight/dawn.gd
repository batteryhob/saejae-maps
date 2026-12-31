extends "res://art/shared/season/turn.gd"
## 1스테이지(A–C)의 셰이더를 밤과 새벽의 빛으로 돌린다. 한낮의 셰이더를 읽어 사본만 만들고 글은 고치지 않는다.
## 붓을 부르는 셰이더는 turn.gd가 돌린다. 여기서는 빛을 받지 않는 물과 먼 산에 한 줄을 더하고, 산수 붓을 부르지 않는
## 두 재질(물보라와 열매)을 챙긴다.

const HOME := "res://art/shared/season/firstlight/"
const MEADOW := '#include "res://art/d/looks/light/meadow.gdshaderinc"'
const SIGHT := '#include "res://art/d/fall/sight.gdshaderinc"'
const STEP := 3  # vale 한 칸(12 m)을 나누는 수. 산 그늘의 가장자리는 4 m로 잰다
const AT := "(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz"
const LENS := "INV_VIEW_MATRIX[3].xyz"


func _init() -> void:
	super(HOME)


func _copy(day: Shader, path: String) -> Shader:
	var brush := '#include "%slight.gdshaderinc"\n\n#include "%sswap.gdshaderinc"\n' % [HOME, HOME]
	var code := day.code
	if code.contains(SIGHT) and not code.contains(WATER):  # 물보라
		code = code.replace(SIGHT, "#define FL_FLAT\n" + brush + SIGHT)
		code = _close(code, "ALBEDO=fl_vapour(ALBEDO);")
	elif code.contains("EMISSION=pig*vec3(.79,.82,.93);"):  # 낙상홍 열매
		var cut := code.find("uniform")
		code = code.insert(cut, "uniform sampler2D paper : filter_linear_mipmap,repeat_enable;\n" + brush)
		code = code.replace("EMISSION=pig*vec3(.79,.82,.93);", "vec3 dim=ss_shade(pig,0.);")
		code = code.replace("direct=pig-EMISSION;", "direct=ss_direct(pig,dim);")
	else:
		var turned: Shader = super(day, path)
		if path.ends_with("/snow/leaves.gdshader"):
			# A의 눈 소나무는 먹선 없이 한 겹으로 그린다(grove.gd). 쓰지 않는 먹 갈래를 사본에 남기지 않는다.
			turned.code = turned.code.replace("SS_BACK", "FL_NEVER")
		return turned
	var copy := Shader.new()
	copy.resource_path = path
	copy.code = code
	return copy


func _kind(code: String) -> String:
	if not _sunlit(code):
		return "#define FL_FLAT\n"
	if code.contains(LAND):
		return "#define FL_LAND\n"
	if code.contains("crown.gdshaderinc"):
		return "#define FL_LEAF\n"
	return "#define FL_TURF\n" if code.contains(MEADOW) else ""


func _finish(code: String) -> String:
	if code.contains(WATER):
		return _close(code, "ALBEDO=fl_water(ALBEDO,%s,%s);" % [AT, LENS])
	if _sunlit(code):
		return code
	return _close(code, "ALBEDO=fl_far(ALBEDO,%s,%s);" % [AT, LENS])


static func _sunlit(code: String) -> bool:
	return code.contains("void light(") or code.contains(MEADOW)


static func _close(code: String, line: String) -> String:
	return code.insert(_end(code, code.find("{", code.find("void fragment("))), "    " + line + "\n")


static func _end(code: String, from: int) -> int:
	var deep := 0
	for i in range(from, code.length()):
		if code[i] == "{":
			deep += 1
		elif code[i] == "}":
			deep -= 1
			if deep == 0:
				return i
	return -1


## 산 그늘. vale의 A에 그 자리에서 빛이 비로소 닿는 높이(m)를 적는다. 빛 쪽 끝에서부터 한 칸씩 물러나며 앞 칸의 땅과
## 그 그늘 가운데 높은 쪽을 빛의 기울기만큼 낮춰 넘긴다. 지면을 읽기만 한다.
static func lee(vale: Dictionary, ground, key: Vector3) -> Dictionary:
	var image: Image = vale.map.get_image()
	var frame: Vector4 = vale.bounds
	var size := Vector2i(image.get_width(), image.get_height()) * STEP
	image.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
	var cell := frame.z / size.x
	# 빛이 더 많이 기운 축을 따라 물러난다. 0은 x, 1은 z
	var run := 0 if absf(key.x) > absf(key.z) else 1
	var side := 1 - run
	var way := Vector2(key.x, key.z)
	var from := size[run] - 1 if way[run] > 0.0 else 0
	var back := -1 if way[run] > 0.0 else 1
	var slip := way[side] / absf(way[run])
	var fall := cell * key.y / absf(way[run])
	var land := PackedFloat32Array()
	var edge := PackedFloat32Array()
	for i in size[run]:
		var here := PackedFloat32Array()
		var next := PackedFloat32Array()
		here.resize(size[side])
		next.resize(size[side])
		for k in size[side]:
			var p := Vector2i.ZERO
			p[run] = from + back * i
			p[side] = k
			here[k] = ground.height(frame.x + (p.x + 0.5) * cell, frame.y + (p.y + 0.5) * cell)
			next[k] = here[k] - 60.0
			if i > 0:
				var at := clampf(k + slip, 0.0, size[side] - 1.0)
				var a := int(at)
				var b := mini(a + 1, size[side] - 1)
				next[k] = maxf(lerpf(land[a], land[b], at - a), lerpf(edge[a], edge[b], at - a)) - fall
			var c := image.get_pixelv(p)
			c.a = next[k]
			image.set_pixelv(p, c)
		land = here
		edge = next
	return {"map": ImageTexture.create_from_image(image), "bounds": frame}
