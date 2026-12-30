extends RefCounted
## 제목, 로딩, HUD가 같은 한글 글꼴을 공유한다.
const PATH := "res://fonts/NanumGothic-Bold.ttf"
static var _font: FontFile


static func get_font() -> FontFile:
	if _font != null:
		return _font
	# 내보낸 게임에서는 임포트된 리소스만 남을 수 있다.
	if ResourceLoader.exists(PATH, "FontFile"):
		_font = ResourceLoader.load(PATH, "FontFile") as FontFile
	if _font == null:
		# 에디터로 열기 전인 소스 사본에서도 바로 실행한다.
		_font = FontFile.new()
		var error := _font.load_dynamic_font(PATH)
		if error != OK:
			push_error("한글 글꼴을 열 수 없다 %s (%s)" % [PATH, error_string(error)])
			(Engine.get_main_loop() as SceneTree).quit(2)
	return _font
