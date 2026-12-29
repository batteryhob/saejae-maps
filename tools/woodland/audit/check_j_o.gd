extends "nine.gd"
## The J~O entry to nine.gd: same walks, captures and exit codes, for these maps only.
## godot --headless --path . --fixed-fps 60 --script tools/woodland/audit/check_j_o.gd -- jklmno
## godot -w --path . --rendering-method gl_compatibility --audio-driver Dummy --resolution 1280x720
##   --disable-render-loop --fixed-fps 60 --script tools/woodland/audit/check_j_o.gd -- jkl /absolute/out

func _init() -> void:
	title = "J~O"
	usual = "jklmno"
	scope = usual
