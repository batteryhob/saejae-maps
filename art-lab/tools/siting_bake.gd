extends SceneTree
## Called in a disposable copy. The game reads a plan and never performs a full Land flood.
var guard
var edits := []

func _initialize():
	_run.call_deferred()

func fit_site(stage, mesh: Mesh, point: Vector2, amount: float, tree: bool) -> float:
	if not guard:
		guard = preload("res://art/shared/siting.gd").new(preload("res://src/geo/land.gd").of(stage))
	var result: float = guard.allow(mesh,point,amount,tree)
	if amount != result:edits.append([point.x,point.y,result])
	return result

func _run():
	var args := OS.get_cmdline_user_args()
	if change_scene_to_file("res://maps/" + args[0] + ".tscn") != OK:
		quit(2)
		return
	await scene_changed
	var stage = current_scene
	if not stage.snapshot().playable:await stage.playable
	for tick in 4:await physics_frame
	if not guard or not guard.accepted.tree or not guard.accepted.rock or guard.rejected.has("invalid"):
		push_error("Incomplete siting pass " + args[0])
		quit(3)
		return
	var f := FileAccess.open(args[1],FileAccess.WRITE)
	f.store_string(JSON.stringify({"edits":edits,"stats":guard.stats()}, "", true, true)+"\n")
	f.close()
	print("SITING ",args[0]," ",JSON.stringify(guard.stats()))
	quit()
