extends SceneTree
## 캐시 없는 소스와 임포트된 프로젝트에서 모두 한글 글리프를 가진 같은 글꼴이 연결돼야 한다.

const UIFont := preload("res://src/ui_font.gd")


func _initialize() -> void:
	var font := UIFont.get_font()
	var imported := ResourceLoader.exists(UIFont.PATH, "FontFile")
	var expected := OS.get_cmdline_user_args()
	var ok := font == UIFont.get_font() and expected.size() == 1
	var mode := "imported" if imported else "source"
	ok = ok and expected[0] == mode
	if imported:
		ok = ok and font == ResourceLoader.load(UIFont.PATH, "FontFile")
	for code: int in "문경새재산길이어하기".to_utf32_buffer().to_int32_array():
		ok = ok and font.has_char(code)
	print("UI_FONT ", mode, " ", font.get_font_name(), " ok=", ok)
	quit(0 if ok else 1)
