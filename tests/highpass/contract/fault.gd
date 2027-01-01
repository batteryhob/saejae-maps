extends "probe.gd"
## 디스크가 차서 임시 저장을 끝까지 쓰지 못한 기도. 확정한 저장은 그대로 남고, 실패를 알리고, 자리가 나면 다시 저장된다.
## 파일 크기 한도를 건 새 프로세스가 기도한다. 한도를 넘는 쓰기는 꽉 찬 디스크에 쓸 때처럼 실패한다. bash가 있어야 한다.

const PATH := "user://s1.json"
const LIMIT := 4  # 한도, KB
const CELLS := [1200, 3000]  # 밝힌 안개 칸. 저장이 5 KB면 파일을 닫으며 버퍼를 비울 때, 14 KB면 쓰는 도중에 막힌다


func _test() -> void:
	# 한도를 건 프로세스만 따로 불러도 남의 저장을 덮지 않게 둘 다 먼저 본다
	if not expect(not FileAccess.file_exists(PATH) and not FileAccess.file_exists(PATH + ".tmp"),
			"저장도 임시 파일도 없는 프로필에서만 돌린다: %s" % OS.get_user_data_dir()):
		return
	if "--limited" in OS.get_cmdline_user_args():
		_limited()
		return
	# 경로는 명령에 끼워 넣지 않고 인자로 넘긴다. 따옴표가 든 경로도 그대로 간다
	var command := ["-c", "trap '' XFSZ; ulimit -f %d; exec \"$@\"" % LIMIT, "bash", OS.get_executable_path(), "--headless",
			"--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--limited"]
	var out := []
	var code := OS.execute("bash", command.map(_escaped), out, true)
	var log := "".join(out)
	expect(code == 0 and "failures=0" in log and log.count("ERROR:") == CELLS.size(),
			"꽉 찬 디스크에서 기도한다. 오류는 막힌 기도마다 하나다\n" + log)

	# 막힌 기도가 남긴 임시 파일이 있어도 다음 기도는 저장된다
	journey.begin("a")
	journey.arrive("start")
	_reveal(CELLS.back())
	journey.pray("a_prayer")
	expect(journey.has_save() and FileAccess.get_file_as_string(PATH).length() > LIMIT * 1024, "자리가 나면 같은 크기도 저장된다")
	expect(not FileAccess.file_exists(PATH + ".tmp"), "저장하면 임시 파일이 남지 않는다")


## 한도보다 작은 저장을 확정한 다음, 다른 맵에서 한도를 넘는 저장을 기도한다.
func _limited() -> void:
	var prayers: Array[String] = []
	journey.saved.connect(func(id: String) -> void: prayers.append(id))
	journey.begin("a")
	journey.arrive("start")
	journey.pray("a_prayer")
	var good := FileAccess.get_file_as_string(PATH)
	expect(prayers == ["a_prayer"] and journey.has_save(), "한도보다 작은 저장은 확정된다")
	journey.begin("b")
	journey.arrive("AB")
	for cells: int in CELLS:
		_reveal(cells)
		notes.clear()
		journey.pray("b_prayer")
		expect(FileAccess.get_file_as_bytes(PATH + ".tmp").size() == LIMIT * 1024, "%d칸: 임시 저장이 한도에서 잘린다" % cells)
		expect(FileAccess.get_file_as_string(PATH) == good and journey.has_save(), "%d칸: 확정한 저장이 그대로다" % cells)
		expect(prayers.size() == 1 and journey.snapshot()["prayer"] == "a_prayer", "%d칸: 저장했다고 하지 않는다" % cells)
		expect(said("저장하지 못했다"), "%d칸: 실패를 알린다" % cells)


## OS.execute는 출력을 받을 때 인자를 큰따옴표로만 감싸 셸에 넘긴다. 그 안에서 뜻이 있는 글자를 막는다.
static func _escaped(text: String) -> String:
	for mark: String in ["\\", "\"", "$", "`"]:
		text = text.replace(mark, "\\" + mark)
	return text


func _reveal(cells: int) -> void:
	journey.reveal("a", PackedInt32Array(range(cells)))
