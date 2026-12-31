extends CanvasLayer
## Private walking review. Only the initial placement and the explicit shortcuts
## move the player. Journey still owns portals, save data and gameplay progression.
const UIFont = preload("res://src/ui_font.gd")
const MAP_IDS = ["a","b","c","d","e","f"]
const SPOTS = {
    "a1":"폭포 아래", "a11":"눈 내린 솔숲", "b1":"달빛 골짜기", "b11":"솔숲 안길",
    "c1":"동틀 녘 숲길", "c2":"벼랑 위 억새밭", "d3":"꽃 그늘", "d2":"여울 건너는 길",
    "d1":"폭포로 가는 길", "e2":"솔숲 그늘", "e1":"절벽 꽃길",
    "f1":"물길 옆 바위틈", "f2":"산벚나무 아래", "f3":"고갯마루"
}
var points: Array = JSON.parse_string(FileAccess.get_file_as_string("res://review/route.json"))
var point := 0
var _pending := -1
var _selected := 0
var _now := ""
var recording := false  # replay.gd places the actor after sampling the actual map entrance.
var _caption := Label.new()
var _fade: Tween
@onready var _journey := get_node("/root/Journey")


func _ready() -> void:
    layer = 12
    _journey.map_entered.connect(_arrive)
    add_child(_caption)
    _caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _caption.position = Vector2(26., 26.)
    _caption.add_theme_font_override("font", UIFont.get_font())
    _caption.add_theme_font_size_override("font_size", 19)
    _caption.add_theme_constant_override("line_spacing", 7)
    _caption.add_theme_color_override("font_color", Color("f4f4ed"))
    var ink := StyleBoxFlat.new()
    ink.bg_color = Color(.035, .09, .11, .68)
    ink.set_corner_radius_all(3)
    ink.set_content_margin_all(13)
    _caption.add_theme_stylebox_override("normal", ink)
    _caption.hide()


func _first(id: String) -> int:
    for i in points.size():
        if points[i][0].begins_with(id):
            return i
    return -1


# The walking audit and the recorder observe the same live effects after streaming.
func has_art(stage: Node, id: String) -> bool:
    if id not in MAP_IDS or stage.data.map != id:
        return false
    var skin: Node = stage.piece("ground").get_node_or_null("Skin")
    if not skin:
        return false
    var grove := skin.get_node_or_null("Dressing" if id == "d" else "SeasonStudy")
    if not grove or not (grove.active_style == "light" if id == "d" else grove.built):
        return false
    var light := skin.get_node_or_null("FirstLight")
    var petals := skin.get_node_or_null("Blossom") as MultiMeshInstance3D
    if id in ["a", "b", "c"]:
        return light != null and petals == null and light.hour >= 0.0 and light.hour <= 1.0
    return light == null and petals != null and petals.is_visible_in_tree() and petals.multimesh != null \
        and petals.multimesh.instance_count == petals.COUNT + petals.NEAR


func _arrive(id: String, _entry: String) -> void:
    var stage = get_tree().current_scene
    if recording or not id in MAP_IDS or not stage or not stage.is_in_group("map"):
        return
    _now = id
    if _selected >= 0 and points[_selected][0].begins_with(id):
        _place(_selected)
    else:
        # Keep natural portal / checkpoint arrivals on their original tiles.
        point = _first(id)
        _message(stage.data.title + "     ·     H  조작 안내")
    _selected = -1


func _pin(stage, row: Array, col: int) -> Vector3:
    var x: float = row[col]
    var z: float = row[col+1]
    return Vector3(x,stage.ground.height(x,z),z)


func _place(index: int) -> void:
    var stage = get_tree().current_scene
    var row: Array = points[index]
    var start := _pin(stage, row, 1)
    var forward := _pin(stage, row, 3) - start
    var yaw := atan2(-forward.x,-forward.z) + deg_to_rad(row[5])
    stage.player.place(Transform3D(Basis(Vector3.UP,yaw),start))
    stage.player.camera.pitch = deg_to_rad(row[7])
    point = index
    _message("%02d / %02d    %s    ·    %s\n[  ]   촬영지 이동      1–6   맵 선택      H   조작 안내" % [
        point+1, points.size(), stage.data.title, SPOTS[row[0]]])
    print("REVIEW ",row[0]," ",stage.player.global_position)


func _message(words: String, seconds := 4.) -> void:
    if is_instance_valid(_fade):
        _fade.kill()
    _caption.text = words
    _caption.reset_size()
    _caption.modulate.a = 1.
    _caption.show()
    _fade = create_tween()
    _fade.tween_interval(seconds)
    _fade.tween_property(_caption,"modulate:a",0.,.4)
    _fade.tween_callback(_caption.hide)


func _input(event: InputEvent) -> void:
    if not (event is InputEventKey and event.pressed and not event.echo):
        return
    if _now == "" or _journey.traveling or _selected >= 0 or event.alt_pressed or event.ctrl_pressed or event.meta_pressed:
        return
    var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
    if key >= KEY_1 and key <= KEY_6:
        _pending = _first(MAP_IDS[key-KEY_1])
    elif key == KEY_BRACKETRIGHT:
        _pending = (point+1)%points.size()
    elif key == KEY_BRACKETLEFT:
        _pending = posmod(point-1,points.size())
    elif key == KEY_R:
        _pending = point
    elif key == KEY_H:
        _message("W A S D   걷기      마우스 · 방향키   둘러보기\n1–6   맵 선택      [  ]   촬영지 이동      R   제자리로\nM   지도      Esc   메뉴",8.)
    else:
        return
    get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
    if _selected >= 0 or _journey.traveling or not get_tree().current_scene:
        _pending = -1
        return
    if _pending >= 0:
        var index := _pending
        _pending = -1
        var id: String = points[index][0].left(1)
        if id == _now:
            _place(index)
        else:
            _selected = index
            _switch.call_deferred(id)


func _switch(id: String) -> void:
    if _journey.traveling:
        _selected = -1
        return
    _caption.hide()
    get_node("/root/Veil")._cover(.05)
    var err := get_tree().change_scene_to_file("res://maps/"+id+".tscn")
    if err != OK:
        get_node("/root/Veil")._open()
        _message("맵을 열지 못했습니다.")
        _selected = -1
        push_error(error_string(err))
