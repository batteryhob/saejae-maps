extends SceneTree
## architecture.py의 빈 프로젝트에서 가져오기 캐시와 그림 없이 지형 조각을 조립한다.

func _initialize() -> void:
	var paths := OS.get_cmdline_user_args()
	for path in paths:
		var resource := load("res://" + path)
		if resource == null or (resource is Script and not resource.can_instantiate()):
			quit(1)
			return
		if resource is PackedScene:
			var piece: Node = resource.instantiate()
			if not piece is Node3D:
				quit(1)
				return
			piece.free()
	print("LOADED ", paths.size())
	quit()
