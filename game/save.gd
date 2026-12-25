extends RefCounted
## Save format for exploration state. Placement stays in data/stage1.gd; a save holds ids, dropped
## positions and fog. read() always returns a complete snapshot, blank when no save is usable.

const VERSION := 1
const WISH_MAX := 4


static func blank() -> Dictionary:
	return {
		checkpoint = "",
		carried = "",
		placed = [],
		dropped = {},
		found = {},
		done = {},
		fog = PackedByteArray(),
	}


static func write(path: String, state: Dictionary) -> bool:
	if path == "":
		return false
	var fog: Image = state.fog
	var out := {
		version = VERSION,
		checkpoint = state.checkpoint,
		carried = state.carried,
		placed = state.placed,
		dropped = state.dropped,
		found = state.found,
		done = state.done,
		fog = fog.get_data(),
	}
	# Written aside first, so quitting halfway leaves the previous save intact.
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_error("저장 실패: %s" % error_string(FileAccess.get_open_error()))
		return false
	var whole := file.store_var(out)
	file.close()
	# A file cut short by a full disk must not replace the previous save.
	if not whole or DirAccess.rename_absolute(temp, path) != OK:
		push_error("저장 실패: %s" % path)
		return false
	return true


static func erase(path: String) -> void:
	if path != "" and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


## Drops ids the current data does not have, so a save survives layout changes.
static func read(path: String, data: Dictionary) -> Dictionary:
	var out := blank()
	if path == "" or not FileAccess.file_exists(path):
		return out
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return out
	var raw: Variant = file.get_var()
	file.close()
	if not raw is Dictionary:
		return out
	var saved: Dictionary = raw
	var version: Variant = saved.get("version")
	if not version is int or version != VERSION:
		return out

	var kinds := {}
	for p: Dictionary in data.points:
		kinds[p.id] = p.kind

	var checkpoint: Variant = saved.get("checkpoint")
	if checkpoint is String and kinds.get(checkpoint) == "prayer":
		out.checkpoint = checkpoint
	for id: Variant in _array(saved, "placed"):
		if kinds.get(id) == "wish" and not out.placed.has(id) and out.placed.size() < WISH_MAX:
			out.placed.append(id)
	var carried: Variant = saved.get("carried")
	if carried is String and kinds.get(carried) == "wish" and not out.placed.has(carried):
		out.carried = carried
	var dropped := _dictionary(saved, "dropped")
	for id: Variant in dropped:
		var at: Variant = dropped[id]
		if kinds.get(id) == "wish" and at is Vector3 and id != out.carried and not out.placed.has(id):
			out.dropped[id] = at
	for id: Variant in _dictionary(saved, "found"):
		if kinds.has(id):
			out.found[id] = true
	for id: Variant in _dictionary(saved, "done"):
		if id is String:
			out.done[id] = true
	var fog: Variant = saved.get("fog")
	if fog is PackedByteArray:
		out.fog = fog
	return out


static func _array(from: Dictionary, key: String) -> Array:
	var value: Variant = from.get(key)
	if value is Array:
		return value
	return []


static func _dictionary(from: Dictionary, key: String) -> Dictionary:
	var value: Variant = from.get(key)
	if value is Dictionary:
		return value
	return {}
