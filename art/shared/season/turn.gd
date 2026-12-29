extends RefCounted
## 한낮의 셰이더를 읽어, 산수 붓을 부르는 자리만 다른 철의 빛으로 돌린 사본을 만든다. 글은 고치지 않는다.
## 그래서 한낮의 셰이더가 고쳐지면 해질녘(dusk/)과 한겨울(frost/)에도 따라온다.
##
## 사본의 resource_path는 없는 파일을 가리킨다. 끝의 폴더와 이름이 원본과 같아 배치 도구가 재질을 알아본다.

# 산수 붓을 부르는 자리. 앞의 것부터 찾는다. 풀은 그 자리가 안쪽 파일에 있어 paper를 선언하는 물감 파일 뒤에 먼저 부른다.
const BRUSH := '#include "res://art/shared/season/sansu.gdshaderinc"'
const WATER := '#include "res://art/shared/hydro/sansu_water.gdshaderinc"'
const LAND := '#include "res://art/shared/season/sansu_land.gdshaderinc"'
const PAINTS := '#include "res://art/shared/shaders/paint.gdshaderinc"'

static var _made := {}  # 사본의 경로 → 셰이더. 맵을 건너가도 한 번만 만든다

var home: String  # 빛을 적은 폴더. light.gdshaderinc와 swap.gdshaderinc가 있다
var _turned := {}  # 한낮의 셰이더 → 사본


func _init(folder: String) -> void:
	home = folder


## 두 파일 사이의 빈 줄은 지우지 않는다. 전처리기가 거기서 앞 파일을 마무리해야 매크로가 되돌아가지 않는다.
func relight(day: Shader) -> Shader:
	if _turned.has(day):
		return _turned[day]
	var path := home + "turned/" + day.resource_path.trim_prefix("res://")
	if not _made.has(path):
		_made[path] = _copy(day, path)
	_turned[day] = _made[path]
	_turned[_made[path]] = _made[path]
	return _made[path]


func _copy(day: Shader, path: String) -> Shader:
	for call: String in [BRUSH, WATER, LAND, PAINTS]:
		if not day.code.contains(call):
			continue
		var light := _kind(day.code) + '#include "%slight.gdshaderinc"\n\n#include "%sswap.gdshaderinc"' % [home, home]
		if call == PAINTS:
			light = call + "\n" + light
		elif call != BRUSH:
			light += "\n" + call
		var copy := Shader.new()
		copy.resource_path = path
		copy.code = _finish(day.code).replace(call, light)
		return copy
	return day


## 셰이더에 맞춰 빛 파일 앞에 적는 #define
func _kind(_code: String) -> String:
	return ""


## 붓을 돌리기 전에 셰이더의 글에 더할 것
func _finish(code: String) -> String:
	return code
