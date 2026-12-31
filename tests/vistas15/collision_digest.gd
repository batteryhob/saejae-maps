extends SceneTree
## 같은 Godot 빌드로 시각물 교체 전후의 실제 물리 도형을 비교한다.
## 카메라와 플레이어는 제외한다. SCENE 한 줄씩 정렬된 결과는 A~O 순서다.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# 신호를 받은 자리에서 바로 떠나면 뒤의 준비 작업이 트리 밖에서 깨어날 수 있다.
	var immediate := OS.get_cmdline_user_args().has("--immediate")
	for key in "abcdefghijklmno":
		if change_scene_to_file("res://maps/%s.tscn" % key) != OK:
			quit(2)
			return
		await scene_changed
		if not current_scene.snapshot().playable:
			await current_scene.playable
		if not immediate:
			await physics_frame
		var solids := _shapes("StaticBody3D")
		var triggers := _shapes("Area3D")
		if solids.is_empty() or triggers.is_empty() or current_scene.data.map != key:
			push_error("Missing geometry on " + key)
			quit(1)
			return
		print("SCENE ", key, " ", solids.size(), " ", _digest(solids), " ", triggers.size(), " ", _digest(triggers))
	quit()


# 노드 이름과 내부 RID는 로딩 순서에 따라 달라진다. 동일 도형이 겹쳐도 개수까지 보존한다.
func _shapes(type: String) -> Array[String]:
	var hashes: Array[String] = []
	for body: CollisionObject3D in current_scene.find_children("*", type, true, false):
		for owner in body.get_shape_owners():
			var transform := body.global_transform * body.shape_owner_get_transform(owner)
			for index in body.shape_owner_get_shape_count(owner):
				var shape := body.shape_owner_get_shape(owner, index)
				hashes.append(_digest([body.collision_layer, body.collision_mask, body.is_shape_owner_disabled(owner),
						transform, shape.get_class(), shape.margin, PhysicsServer3D.shape_get_data(shape.get_rid())]))
	hashes.sort()
	return hashes


func _digest(value: Array) -> String:
	var sha := HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	sha.update(var_to_bytes(value))
	return sha.finish().hex_encode()
