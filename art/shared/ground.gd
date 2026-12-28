extends Node3D
## Visual host only. Keep the same rendered faces as the map's own loader.
const Blockout = preload("res://src/view/blockout.gd")

func _ready() -> void:
	var piece := get_parent()
	var stage := piece
	while stage and not stage.is_in_group(&"map"):
		stage = stage.get_parent()
	if not stage or piece.get_meta(&"id", "") != "ground":
		push_error("Ground Skin has no map owner")
		return
	var tones: Dictionary = Blockout._tones()
	var surface: Node3D
	if piece.scene_file_path.is_empty():
		surface = Blockout._terrain(piece, stage.get("ground"), tones.ground)
	else:
		surface = Blockout._shell(piece, tones)
	surface.name = "Surface"
	add_child(surface)
