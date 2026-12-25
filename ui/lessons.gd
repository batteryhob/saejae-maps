extends RefCounted
## Picks the one control lesson that fits this moment. Each is taught once, then retired.

const Cliff := preload("res://stage/terrain_cliff.gd")

const TEXT: Dictionary = {
	"walk": "{move} 걷기   {look} 둘러보기   {run} 달리기",
	"map": "{map} 지도 펼치기",
	"gaze": "{gaze} 누른 채로 절벽 올려다보기",
	"grab": "턱 아래에서 {jump} 붙잡기",
	"hop": "{gaze} 다음 턱 찾기   {move} + {jump} 옮겨 잡기   맨 위 턱에서 {move} 앞으로 길게 밀어 올라서기",
	"carry": "{attack} 칼을 뽑으면 소원돌을 떨어뜨린다   돌을 든 채로는 벽을 오를 수 없다",
}
## Seconds on screen before the player is assumed to have read it.
const LINGER: Dictionary = {"walk": 16.0, "map": 8.0, "gaze": 14.0, "grab": 14.0, "hop": 24.0, "carry": 7.0}
## A hint from outside that names this button has already taught the lesson.
const TOKENS: Dictionary = {"map": "{map}", "gaze": "{gaze}", "grab": "{jump}", "carry": "{attack}"}

const WALK: float = 14.0  # metres that prove the player can move
const WANDER: float = 70.0  # metres before the map is worth opening
const SIGHT: float = 14.0  # metres from a wall that ask for a look up
const REACH: float = 6.0
const UP: float = 0.3  # camera direction y that counts as looking up

var _state: Dictionary
var _walls: PackedVector3Array = PackedVector3Array()  # foot of the wall under each hold a climb can start from
var _ledges: Array = []
var _learned: Dictionary = {}
var _shown: Dictionary = {}
var _held: Dictionary = {}  # ledges touched so far
var _last: Vector3
var _walked: float = 0.0
var _raised: float = 0.0
var _beat: float = 0.0
var _deeds: int = 0
var _wall: float = INF  # metres to the nearest foot at this height
var _on_ledge: bool = false


func _init(data: Dictionary, terrain: Node3D, state: Dictionary) -> void:
	_state = state
	_ledges = terrain.get("ledges")
	_last = state.get("pos", Vector3.ZERO)
	var rules: Dictionary = data.get("rules", {})
	var reach_up: float = rules.get("reach_up", 3.2)
	var cliffs: Array = data.get("cliffs", [])
	for cliff: Dictionary in cliffs:
		# The foot line runs on past the climb as a bare barrier, so only holds in reach of the ground count.
		var body: Cliff = Cliff.new(cliff)
		for ledge: Vector4 in body.ledges:  # u, lip Y, width, depth
			var foot: Vector3 = body.base(ledge.x)
			if ledge.y - foot.y <= reach_up:
				_walls.append(foot)


func learn(id: String) -> void:
	_learned[id] = true


## Words shown by someone else. Retires any lesson they already cover.
func heard(text: String) -> void:
	for id: String in TOKENS:
		if text.contains(TOKENS[id]) and (id != "grab" or _wall < SIGHT):
			learn(id)


## The lesson to show now, or "". While `muted`, progress still counts but no lesson runs down.
func tick(delta: float, view: Vector3, muted: bool) -> String:
	var pos: Vector3 = _state.get("pos", Vector3.ZERO)
	var step: float = pos.distance_to(_last)
	_last = pos
	if step < 2.0:  # longer is a spawn, not a stride
		_walked += step
	_beat -= delta
	if _beat <= 0.0:
		_beat = 0.2
		_survey(pos)
	_raised = _raised + delta if view.y > UP and _wall < SIGHT else 0.0
	if _raised > 0.6:
		learn("gaze")
	if _walked > WALK:
		learn("walk")

	var id: String = _pick()
	if id == "" or muted:
		return ""
	var shown: float = _shown.get(id, 0.0)
	_shown[id] = shown + delta
	if shown > float(LINGER[id]):
		learn(id)
	return TEXT[id]


func _pick() -> String:
	if _wants("carry") and str(_state.get("carried", "")) != "":
		return "carry"
	if _wants("hop") and _on_ledge:
		return "hop"
	if _wants("gaze") and _wall < SIGHT:
		return "gaze"
	if _wants("grab") and _wall < REACH:
		return "grab"
	if _wants("walk"):
		return "walk"
	if _wants("map") and _walked > WANDER:
		return "map"
	return ""


func _wants(id: String) -> bool:
	return not _learned.has(id)


# Where the player stands against the nearest climbable wall.
func _survey(pos: Vector3) -> void:
	var done: Dictionary = _state.get("done", {})
	if done.size() < _deeds:  # progress only shrinks when the game starts over
		_learned.clear()
		_shown.clear()
		_held.clear()
		_walked = 0.0
	_deeds = done.size()
	if done.get("climb", false):
		for id: String in ["walk", "map", "gaze", "grab", "hop"]:
			learn(id)
	_wall = INF
	_on_ledge = false
	if not _wants("gaze") and not _wants("grab") and not _wants("hop"):
		return
	var nearest: float = INF
	var rise: float = 0.0
	for foot: Vector3 in _walls:
		var away: float = Vector2(foot.x - pos.x, foot.z - pos.z).length()
		if away < nearest:
			nearest = away
			rise = pos.y - foot.y
	if absf(rise) < 4.0:
		_wall = nearest
	if nearest > SIGHT or rise < 1.2:
		return
	for ledge: Dictionary in _ledges:
		var xf: Transform3D = ledge["xf"]
		if ledge.get("top", false) or xf.origin.distance_squared_to(pos) > 25.0:
			continue
		var at: Vector3 = xf.affine_inverse() * pos
		var half: float = ledge["w"] * 0.5 + 0.6
		var depth: float = ledge["d"] + 0.4
		if absf(at.x) < half and at.z > -depth and at.z < 1.2 and at.y > -2.7 and at.y < 0.7:
			_on_ledge = true
			_held[ledge["id"]] = true
			learn("grab")
			if _held.size() >= 3:
				learn("hop")
			return
