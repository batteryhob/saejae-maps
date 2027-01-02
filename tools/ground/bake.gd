extends SceneTree
## 지면을 미리 셈해 maps/<맵>_ground.res에 담는다. 이미 맞는 맵은 건드리지 않으므로 몇 번을 돌려도 결과가 같다.
## 맵 데이터, src/geo/ground.gd, 엔진 가운데 하나라도 바뀌면 다시 돌린다. 그때까지 그 맵은 새로 셈하느라 늦게 열린다. docs/load.md
##   굽기  godot --headless --path . --script res://tools/ground/bake.gd
##   검사  godot --headless --path . --script res://tools/ground/bake.gd -- --check
## 검사는 아무것도 쓰지 않고, 하나라도 없거나 낡았으면 종료값 1로 끝난다. 배포하기 전에 돌린다.

const Ground := preload("res://src/geo/ground.gd")
const Baked := preload("res://src/geo/baked.gd")
const MapData := preload("res://src/map_data.gd")

var _rules := PackedStringArray()


func _initialize() -> void:
	var check := "--check" in OS.get_cmdline_user_args()
	var faults := 0
	for id: String in Baked.maps():
		var data := MapData.of(id)
		var why := Baked.flaw(Baked.read(Baked.PATH % id), data)
		if why != "" and not check:
			print("[bake] %s 다시 굽는다. %s" % [id, why])
			why = _bake(id, data)
		print("[bake] %s %s" % [id, "맞음" if why == "" else "못 씀. " + why])
		faults += int(why != "")
	quit(mini(faults, 1))


## 굽고, 쓴 파일을 다시 읽어 판정한다.
func _bake(id: String, data: Dictionary) -> String:
	if _rules.is_empty():
		_rules = _hash_rules()
	if _rules.is_empty() or Baked.engine() == "":
		return "식이나 엔진의 해시를 얻지 못해 굽지 않았다"
	var ground := Ground.new()
	ground.setup(data)
	var row := {"format": Baked.FORMAT, "engine": Baked.engine(), "rules": _rules, "data": Baked.digest(data), "parts": ground.solved()}
	row["seal"] = Baked.seal(row)
	var kept := Resource.new()
	kept.set_meta(Baked.META, row)
	var error := ResourceSaver.save(kept, Baked.PATH % id, ResourceSaver.FLAG_COMPRESS)
	return Baked.flaw(Baked.read(Baked.PATH % id), data) if error == OK else error_string(error)


## ground.gd의 원문, 토큰 파일, 압축한 토큰 파일의 해시. 내보낸 게임에는 설정에 따라 셋 가운데 하나가 실린다. 얻지 못하면 비어 있다.
## 토큰 파일은 원문과 엔진만 따르므로 이 스크립트 하나뿐인 빈 프로젝트에서 내보내 얻는다.
func _hash_rules() -> PackedStringArray:
	var source := FileAccess.get_file_as_string(Baked.RULE)
	var out := PackedStringArray([Baked.rule_text(source)])
	var folder := DirAccess.create_temp("saejae-ground")
	var home := folder.get_current_dir()
	for key: String in ["HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "APPDATA", "LOCALAPPDATA"]:
		OS.set_environment(key, home)  # 자식 편집기가 쓰는 사람의 편집기 설정을 건드리지 않게 한다
	_write(home.path_join("project.godot"), "config_version=5\n")
	_write(home.path_join("ground.gd"), source)
	for mode: int in [1, 2]:
		_write(home.path_join("export_presets.cfg"), ("[preset.0]\nname=\"p\"\nplatform=\"Linux\"\nexport_filter=\"all_resources\"\n"
				+ "script_export_mode=%d\n[preset.0.options]\nnone=0\n") % mode)
		var path := home.path_join("%d.zip" % mode)
		OS.execute(OS.get_executable_path(), ["--headless", "--path", home, "--export-pack", "p", path], [], true)
		var pack := ZIPReader.new()
		if pack.open(path) != OK or not pack.file_exists("ground.gdc"):
			return PackedStringArray()
		var sha := HashingContext.new()
		sha.start(HashingContext.HASH_SHA256)
		sha.update(pack.read_file("ground.gdc"))
		out.append(sha.finish().hex_encode())
	return out


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
