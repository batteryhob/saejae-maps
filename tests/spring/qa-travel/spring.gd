extends "tail_sight.gd"
# External QA only. Read state after actual input, never write actors/world/save.

# Expected placement from the brief. GATE: stage -> [field, requires in exactly this order].
const GATE := {2: ["f", ["skirt"]], 3: ["i", ["trace_g", "trace_h", "trace_i"]], 4: ["l", ["help", "story"]], 5: ["o", []]}
const FOX_PAIR := {"d": "midboss stone", "e": "npc stone", "f": "stone stone",
	"g": "npc stone", "h": "midboss stone", "i": "stone stone",
	"j": "npc stone", "k": "midboss stone", "l": "stone stone",
	"m": "npc stone", "n": "midboss stone", "o": "stone stone"}
const SUBJECT := {"j_story": "사연", "l_help": "증표"}  # the word that names each S4 errand on screen
const HELD_GAP := 0.001  # m. Read in one frame, a carried stone sits exactly on carry_point(). One frame late, it does not

# Runs after every other _process and so sees each frame as it is drawn.
class FrameEnd extends Node:
	signal reached

	func _init() -> void:
		process_priority = 1 << 30

	func _process(_delta: float) -> void:
		reached.emit()

var fox_before := {}
var n_fox := 0
var n_kick := 0
var carry_run_ticks := 0
var carry_climb_ticks := 0
var carry_waist_ticks := 0
var carry_hand_ticks := 0
var max_carry_speed := 0.0
var held_gap := INF  # stone to carry_point() in the last drawn frame, INF without a stone
var max_attachment_error := 0.0
var n_held := 0
var peak_height := -INF
var low_height := INF
var seen_floors := {}
var n_open := 0
var n_closed := 0

func _boot() -> void:
	if int(config.stage) != journey.get("stage"):
		_fail("--stage not selected by Journey")
		return
	var frame_end := FrameEnd.new()
	frame_end.reached.connect(_measure_held)
	root.add_child(frame_end)
	await super()
	if failure:
		return
	if root.get_visible_rect().size != Vector2(1280,720):
		_fail("expected 1280x720 viewport, found " + str(root.get_visible_rect().size))

func _arrive(map_id: String, entry: String, old_count: int) -> void:
	await super(map_id, entry, old_count)
	if failure:
		return
	var actual: Array = arrival.journey.fog.keys()
	actual.sort()
	if not _same(actual, config.fields):
		_fail("fog keys do not belong to this stage")
	if scene_id not in config.fields:
		_fail("arrived outside selected stage")
	if int(config.stage) != journey.get("stage"):
		_fail("Journey.stage lost across transition")
	if int(config.stage) == 2 and scene_id == "f":
		_skirt_state("f_skirt" in arrival.journey.marks.taken)

func _check_save(disk: Dictionary, live: Dictionary, resumed: bool) -> void:
	super(disk, live, resumed)
	for key in disk:
		if not live.has(key) or not _same(live[key], disk[key]):
			_fail("unmatched persisted field " + str(key))
	if disk.has("stage") and int(disk.stage) != int(config.stage):
		_fail("stage in save is incorrect")
	if disk.get("map", "") not in config.fields:
		_fail("save belongs to a different stage")

# The tick moves the actor and _process then moves the stone. _pulse can resume between the two, as headless runs do,
# and would pair this tick's actor with the last tick's stone. So the pair is read here, whatever _next_boundary awaits.
func _measure_held() -> void:
	held_gap = INF
	if is_instance_valid(actor) and actor.is_inside_tree() and not journey.get("traveling"):
		var obj: Node3D = world.call("piece", journey.call("carried"))
		if obj:
			held_gap = obj.global_position.distance_to(actor.call("carry_point").origin)

func _pulse(actions: Dictionary, allow_cross := false) -> void:
	var old: String = journey.call("carried")
	await super(actions, allow_cross)
	if failure or paused or not last_frame.has("pos") or journey.get("traveling"):
		return
	peak_height = maxf(peak_height, float(last_frame.pos[1]))
	low_height = minf(low_height, float(last_frame.pos[1]))
	if last_frame.on_floor and last_frame.floor:
		seen_floors[last_frame.floor] = int(seen_floors.get(last_frame.floor, 0)) + 1
	var carried: String = last_frame.carried
	if old != "" and old != carried and not actions.has("interact") and not actions.has("attack") and not actions.has("kick"):
		_fail("stone left hand without deposit or combat")
		return
	n_held = n_held + 1 if carried != "" and old == carried else 0
	if not carried or n_held < 3:
		return
	if last_frame.armed:
		_fail("carrying while weapon is drawn")
		return
	var obj: Node3D = world.call("piece", carried)
	if not obj or not obj.is_visible_in_tree() or obj.call("state") != "carried":
		_fail("stone was not present while carrying")
		return
	max_attachment_error = maxf(max_attachment_error, held_gap)
	if held_gap > HELD_GAP:
		_fail("stone detached from actor by %.3f m" % held_gap)
	var belt := float(actor.get("_stow"))
	if last_frame.state in ["climb", "mantle"]:
		carry_climb_ticks += 1
		if belt >= 0.999:
			carry_waist_ticks += 1
	elif last_frame.state == "ground" and last_frame.on_floor:
		if belt <= 0.001:
			carry_hand_ticks += 1
		if actions.get("run", 0.0) > 0.0:
			var speed := Vector2(last_frame.vel[0],last_frame.vel[2]).length()
			max_carry_speed = maxf(max_carry_speed, speed)
			if speed > 4.1:
				carry_run_ticks += 1

func _messages() -> Array:
	var result := []
	for box: Control in world.get_node("Hud").get("_talk").get_children():
		for label: Label in box.find_children("*","Label",true,false):
			if box.modulate.a > 0.0 and label.is_visible_in_tree():
				result.append(label.text.replace("\n"," "))
	return result


func _skirt_state(taken: bool) -> void:
	var obj: Node3D = world.call("piece","f_skirt")
	var gate: Node3D = world.call("piece","BOSS")
	if not obj or not gate or obj.get("row").get("item") != "skirt" or obj.get_meta("kind","") != "loot":
		_fail("missing F quest pickup or gate")
		return
	var marks: Array = journey.call("snapshot").marks.taken
	if "d_skirt" in marks or "e_skirt" in marks or ("f_skirt" in marks) != taken:
		_fail("expected only the F skirt as quest progress")
		return
	if obj.call("state") != ("taken" if taken else "there") or obj.is_visible_in_tree() == taken:
		_fail("skirt visibility does not match progress")
		return
	if obj.call("prompt") != ("" if taken else "성황신의 치마 챙기기"):
		_fail("quest prompt disagrees with pickup state")
		return
	if gate.call("state") != ("open" if taken else "shut"):
		_fail("F gate disagrees with quest progress")
		return
	_note("quest_state",{"taken":taken,"visible":obj.is_visible_in_tree(),"prompt":obj.call("prompt"),"gate":gate.call("state"),"marks":marks})


func _gate(c: Dictionary) -> void:
	var opening: bool = c.get("expect","open") == "open"
	var number := int(config.stage)
	if number >= 3:
		var gate := _row("props","BOSS")
		if failure:
			return
		var ready := true
		for item in _quest_items():
			ready = ready and journey.marked("taken", item)
		var needs: Array = gate.get("requires",[])
		if scene_id != GATE[number][0] or needs != GATE[number][1] or opening != ready:
			_fail("S%d gate belongs to %s and requires %s and nothing else. Found %s in %s, quest complete %s, plan expects %s" % [
				number, GATE[number][0], GATE[number][1], needs, scene_id, ready, c.get("expect","open")])
			return
	var prior := boss
	var notice_count := notices.size()
	if int(config.stage) == 2:
		var gate := _row("props","BOSS")
		if failure or scene_id != "f" or gate.get("requires",[]) != ["skirt"]:
			_fail("F gate must require skirt only")
			return
		_skirt_state(opening)
		if failure:
			return
	await super(c)
	if failure:
		return
	var gate_note := {"state": c.get("expect", "open"),"boss_events":boss,"frame":last_frame}
	if number in [2, 4, 5]:
		await _idle(24)
		if failure:
			return
		if number == 2:
			_skirt_state(opening)
		var talks := _messages()
		var latest := notices.slice(notice_count)
		var text := " ".join(PackedStringArray(talks))
		var atlas: Control = world.get_node("Hud").get("_atlas")
		var pin_count := 0
		for p: Dictionary in atlas.get("_pins"):
			if p.id == "BOSS" and p.kind == "gate":
				pin_count += 1
		gate_note.merge({"notices":latest,"hud":talks,"pin_count":pin_count,"boss_after_wait":boss})
		_note("gate_feedback",gate_note)
		if boss != prior + (1 if opening else 0):
			_fail("duplicate gate event while standing still")
		if pin_count != 1:
			_fail("gate marker missing or duplicated in actual atlas")
		if number != 2:
			_gate_words(opening, latest, text)
		elif opening:
			if "성황신의 치마" not in text or "성황신전" not in text or "2스테이지" not in text:
				_fail("S2 completion text missing in HUD")
		else:
			var prompt := "아직 할 일이 남았다. 성황신의 잃어버린 치마를 찾아 가져오기"
			if latest.count(prompt) != 1 or prompt not in text:
				_fail("gate refusal must explain the missing skirt in HUD")
	if failure:
		return
	if opening:
		n_open += 1
	else:
		n_closed += 1
	_note("gate_checked",gate_note)

# S4 and S5. The arrival line names its own stage. A refusal comes once and names
# exactly the errands still missing, so one of the two S4 errands is never enough.
func _gate_words(opening: bool, latest: Array, text: String) -> void:
	if opening:
		if "%d스테이지" % int(config.stage) not in text:
			_fail("S%d completion text missing in HUD: %s" % [int(config.stage), text])
		return
	var refusals := latest.filter(func(line: String) -> bool: return line.begins_with("아직 할 일이 남았다."))
	if refusals.size() != 1 or refusals[0] not in text:
		_fail("gate refusal must appear once in HUD: " + text)
		return
	for item in _quest_items():
		if (SUBJECT[item] in refusals[0]) == journey.marked("taken", item):
			_fail("gate refusal disagrees with " + item + ": " + refusals[0])


func _object(c: Dictionary) -> void:
	var id := str(c.get("id",""))
	var obj: Node3D = world.call("piece",id)
	var was_fox: bool = obj != null and obj.get_meta("kind","") == "fox"
	var notice_count := notices.size()
	var prior_boss := boss
	var errand: bool = int(config.stage) == 4 and id in _quest_items()
	if id == "f_skirt":
		_skirt_state(false)
		if failure:
			return
	elif errand:
		var row := _row("props",id)
		if failure or row.kind != "loot" or row.get("item","") != QUEST[4][id] or not obj.is_visible_in_tree():
			_fail("S4 errand %s must be visible loot carrying item %s" % [id, QUEST[4][id]])
			return
	await super(c)
	if failure:
		return
	if was_fox:
		_audit_fox(id)
	elif c.op == "kick" and obj and obj.get_meta("kind","") in KICKED.values():
		var hit := []
		for target: Area3D in world.call("props_of","dummy"):
			if target.get("row").arena == obj.get("row").arena and target.call("state") == "stunned":
				hit.append(str(target.name))
		_note(obj.get_meta("kind"),{"id":id,"stunned":hit})
		if c.get("stun",true) == hit.is_empty():
			_fail("unexpected dummy stun result")
		n_kick += 1
	elif int(config.stage) == 3 and id in _quest_items():
		var count := 0
		for trace in _quest_items():
			count += int(journey.marked("taken", trace))
		var text := "왕꾸구리 흔적 %d/3" % count
		var lines := notices.slice(notice_count)
		_note("quest_pickup", {"id":id, "notices":lines, "boss":boss})
		if lines.size() != 1 or text not in lines[0] or boss != prior_boss or not journey.marked("taken",id):
			_fail("unexpected clue feedback")
	elif errand:
		var count := 0
		for item in _quest_items():
			count += int(journey.marked("taken", item))
		var lines := notices.slice(notice_count)
		var talks := _messages()
		_note("quest_pickup", {"id":id, "notices":lines, "hud":talks, "boss":boss})
		if lines.size() != 1 or lines[0] not in talks or SUBJECT[id] not in lines[0] or "%d/%d" % [count, _quest_items().size()] not in lines[0]:
			_fail("S4 errand feedback missing, repeated or miscounted: " + str(lines))
		elif boss != prior_boss or not journey.marked("taken",id) or obj.is_visible_in_tree() or obj.call("prompt") != "":
			_fail("S4 errand not recorded, still offered or opened the gate early")
	elif id == "f_skirt":
		_skirt_state(true)
		var message := "성황신의 잃어버린 치마를 챙겼다. 성황신전 입구로 가져가자."
		var talks := _messages()
		_note("quest_pickup",{"hud":talks,"notices":notices.slice(notice_count),"boss":boss})
		if notices.slice(notice_count).count(message) != 1 or message not in talks or boss != prior_boss:
			_fail("quest pickup feedback missing, repeated or triggered boss before gate")

func _note(event: String,data: Variant) -> void:
	super(event,data)
	if event == "before_action" and data.kind == "fox":
		fox_before = {"id":data.id, "pins":_pin_ids(),"fog":journey.call("snapshot").fog,"pos":actor.global_position}

func _audit_fox(id: String) -> void:
	if fox_before.get("id","") != id:
		_fail("missing before-action fox sample")
		return
	var current: Dictionary = journey.call("snapshot")
	if actor.global_position.distance_to(fox_before.pos) > 0.1 or not _same(current.fog,fox_before.fog):
		_fail("fox interaction moved actor or altered fog")
		return
	var goals: Array = _row("props",id).reveals
	if goals.size() != 2 or goals[0] == goals[1]:
		_fail("expected two distinct fox targets")
		return
	var actual := _pin_ids()
	var atlas: Control = world.get_node("Hud").get("_atlas")
	var atlas_pins := {}
	for row: Dictionary in atlas.get("_pins"):
		atlas_pins[row.id] = row
	for pin in actual:
		if pin not in fox_before.pins and pin not in goals:
			_fail("unexpected fox reveal " + str(pin))
	for pin in fox_before.pins:
		if pin not in actual:
			_fail("previous pin disappeared " + str(pin))
	var kinds := []
	for goal in goals:
		var row := _row("props",goal)
		if failure:
			return
		var kind: String = "midboss" if row.get("role","") == "midboss" else row.kind
		kinds.append(kind)
		var held_stone: Dictionary = current.stones.get(goal,{})
		if held_stone.get("at","") in ["carried","plinth"] or held_stone.get("map",scene_id) != scene_id:
			if goal in actual or atlas_pins.has(goal):
				_fail("spurious pin for unavailable stone")
			continue
		var obj: Node3D = world.call("piece",goal)
		if not obj or goal not in actual or not atlas_pins.has(goal) or atlas_pins[goal].kind != kind or obj.global_position.distance_to(atlas_pins[goal].pos) > 0.01:
			_fail("missing or misplaced atlas pin " + str(goal))
	kinds.sort()
	if " ".join(PackedStringArray(kinds)) not in ["midboss stone","npc stone","stone stone"]:
		_fail("invalid fox target combination")
	if FOX_PAIR.has(scene_id) and " ".join(PackedStringArray(kinds)) != FOX_PAIR[scene_id]:
		_fail("wrong fox pair for field %s: %s" % [scene_id, kinds])
	n_fox += 1
	_note("fox_audit",{"id":id,"goals":goals,"kinds":kinds,"before":fox_before.pins,"after":actual,"atlas":atlas_pins.keys(),"unchanged_fog":_same(current.fog,fox_before.fog),"cells":current.fog[scene_id].size()})
	fox_before = {}

func _finish() -> void:
	var summary := {"fields":config.get("fields",[]),"foxes":n_fox,"open_gate":n_open,"closed_gate":n_closed,
		"run_carry_ticks":carry_run_ticks,"climb_carry_ticks":carry_climb_ticks,"waist_ticks":carry_waist_ticks,
		"hand_ticks":carry_hand_ticks,"max_carry_ground_speed":max_carry_speed,"max_attachment_gap":max_attachment_error,
		"low":low_height,"high":peak_height,"floor_ticks":seen_floors}
	for number in KICKED:
		summary[KICKED[number]] = n_kick if int(config.stage) == number else 0
	for metric in config.get("minimum",{}):
		if not summary.has(metric) or float(summary[metric]) < float(config.minimum[metric]):
			_fail("missing required coverage for " + str(metric))
	var file := FileAccess.open(out.path_join("audit.json"),FileAccess.WRITE)
	if file:
		file.store_line(JSON.stringify(summary,"  "))
		file.close()
	else:
		_fail("cannot write audit.json")
	super()

func _dispatch(c: Dictionary) -> void:
	if c.op == "rock_suite":
		if not KICKED.has(int(config.stage)) or c.get("map",scene_id) != scene_id:
			_fail("rock_suite stage or map mismatch")
			return
		var audit: Script = load(out.get_base_dir().path_join("rock_audit.gd"))
		if not audit or not audit.can_instantiate():
			_fail("missing rock audit")
			return
		var observer: RefCounted = audit.new()
		await observer.call("execute",self,c)
	else:
		await super(c)
	if failure or not c.has("sample"):
		return
	var tag := str(c.sample)
	var atlas: Control = world.get_node("Hud").get("_atlas")
	var pins := []
	for p: Dictionary in atlas.get("_pins"):
		pins.append({"id": p.id,"kind":p.kind,"pos": _xyz(p.pos)})
	var progress: Dictionary = journey.call("snapshot")
	_note("sample",{"tag":tag, "full":atlas.get("full"),"paused":paused,
		"camera":_xyz(root.get_camera_3d().global_position),"frame":last_frame,"notices":notices,
		"pins":_pin_ids(),"atlas":pins,"journey":progress,"atlas_visible":atlas.is_visible_in_tree()})
	if tag.begins_with("full_") or tag.begins_with("mini_"):
		if not atlas.is_visible_in_tree() or atlas.get("full") != tag.begins_with("full_") or paused != tag.begins_with("full_"):
			_fail("unexpected map mode " + tag)
	if DisplayServer.get_name() != "headless":
		RenderingServer.force_draw(false,0.0)
		var shot := root.get_texture().get_image()
		if not shot or shot.is_empty() or shot.save_png(out.path_join("%04d-%s.png" % [step,tag.validate_filename()])) != OK:
			_fail("sample capture failed " + tag)
