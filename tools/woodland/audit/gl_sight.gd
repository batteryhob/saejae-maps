extends SceneTree
## 보여야 하는 단서(beats의 see)를 충돌 없는 그림이 덮는지 실제 GL 화면으로 잰다. 맵, 그림, 저장은 읽기만 한다.
##
## 단서 자리에 월드 표식을 두고 같은 카메라에서 [지형만 | 몸까지 | 그림까지] x [밝은 표식 | 검은 표식]을 그린다.
## 밝은 판과 검은 판의 차이가 곧 표식이 보이는 픽셀이다. 배경색, 계절, 반투명한 먹선에 흔들리지 않는다.
## 지형은 그림이 아니라 충돌 면에서 따로 뜬다. 그림의 노드 구조가 달라져도 견줄 기준은 그대로다.
##
## 카메라는 src/player/camera.gd가 정한다. 그 화면에서 표식 둘레만 잘라 그리므로 표식은 화면 어디에나 있고 한 장이 수십 ms다.
##
##   … --script tools/woodland/audit/gl_sight.gd -- <맵 글자> <결과 폴더> [--only=a_b26-a_fire3,…] [--full] [--sight=<qa/confirmed>]
##   --full --only=… --locked=<이전 결과 JSON> 은 이전 첫 각도로 한 번만 잰다. 회전·이동 대체 없음.
##
## 판정의 뜻, 한계와 재검 방법은 docs/nature/glsight.md에 있다.

const Rig := preload("res://src/player/camera.gd")

const SCREEN := Vector2(1280.0, 720.0)  # 게임의 기본 화면. 픽셀 수는 모두 이 화면으로 센다
const CROP := 128  # 표식 둘레를 그리는 창의 한 변. --full이면 화면 전체를 그린다
const WIDE := Vector2i(640, 360)  # 증거 사진 한 칸
const EYE := 1.25  # 발바닥에서 카메라가 좇는 가슴까지. player.gd와 같다
const REACH := 3.0  # docs/contracts.md 4절. 대상 3 m 앞까지 트이면 보인 것으로 센다
const BALL := 1.0  # 표식의 반지름, m
const BALL_PX := 8.0  # 먼 표식이 화면에서 이보다 작아지지 않게 키운다
const PATCH := {"walls": 6.0, "solids": 6.0, "links": 6.0, "relief": 3.0}  # 단서로 함께 보는 제 면의 반지름, m
const PITCHES := 24  # 올려다보기에서 내려다보기까지 나누는 수
const TURNS := [0.0, -12.0, 12.0, -24.0, 24.0]  # 그 자리에 서서 카메라만 돌려 보는 각도
const STEPS := [Vector2(1.5, 0.0), Vector2(-1.5, 0.0), Vector2(3.0, 0.0), Vector2(-3.0, 0.0), Vector2(0.0, 3.0)]  # 단서를 보고 선 몸의 오른쪽과 앞, m
const SEEN := 0.5  # 지형만 있을 때의 이만큼이 남으면 보인다고 본다
const LOST := 0.25  # 어디서 봐도 이보다 적게 남으면 덮였다고 본다
const LEAST := 12.0  # 지형만으로도 이보다 적게 보이면 잴 것이 없다, SCREEN 픽셀
const TRACE := 0.04  # 이만큼도 덮지 않는 것은 가린 것으로 적지 않는다

# 카메라마다 고르는 층. 게임의 그림은 1번 층에 있고 아래 층은 이 도구만 쓴다
const BODY := 1 << 13
const SOLO := 1 << 14
const BASE := 1 << 15
const BRIGHT := 1 << 16
const DARK := 1 << 17
const ART := 0xFFFFF & ~(BODY | SOLO | BASE | BRIGHT | DARK)

const WORDS := {"clear": "보임", "turn": "시점을 돌리면 보임", "step": "두세 걸음 옆에서 보임", "thin": "조금만 보임", "lost": "덮임",
	"terrain": "지형이 가림(그림 탓 아님)", "body": "제 몸이 가림(그림 탓 아님)"}

const FLAT := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform vec3 tint;
uniform float pull;
void vertex() {
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	seen.xyz *= 1.0 - pull;
	POSITION = PROJECTION_MATRIX * seen;
}
void fragment() {
	ALBEDO = tint;
}
"""
const CLAY := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
void fragment() {
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	float up = (INV_VIEW_MATRIX * vec4(n, 0.0)).y;
	ALBEDO = mix(vec3(0.62), vec3(0.16 + 0.3 * smoothstep(0.5, 0.85, up)) + 0.1 * n.x, exp(-length(VERTEX) / 260.0));
}
"""

var only := PackedStringArray()
var locked := {}
var lock_sha := ""
var frame := Vector2i(CROP, CROP)
var out := ""
var map: Node3D
var player: CharacterBody3D
var space: PhysicsDirectSpaceState3D
var spare: Camera3D  # 게임의 카메라와 같은 스크립트. 플레이어의 카메라는 건드리지 않는다
var panes := {}
var wide: Array[SubViewport] = []
var balls := {}
var skins := {}
var clock := {}
var lapped := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var words := PackedStringArray()
	var record := ""
	var baseline := ""
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--only="):
			only = word.trim_prefix("--only=").split(",", false)
		elif word.begins_with("--sight="):
			record = word.trim_prefix("--sight=")
		elif word.begins_with("--locked="):
			baseline = word.trim_prefix("--locked=")
			if not FileAccess.file_exists(baseline):
				_fail("이전 시점 파일이 없다")
				return
		elif word == "--full":
			frame = Vector2i(SCREEN)
		else:
			words.append(word)
	if DisplayServer.get_name() == "headless" or words.size() != 2 or not words[1].is_absolute_path():
		_fail("화면이 필요하다. 인자는 맵 글자 하나와 결과를 둘 절대 경로다")
		return
	if baseline != "" and not _load_angles(baseline, words[0]):
		_fail("--locked에는 --full, --only와 각 단서의 첫 시점이 든 이전 결과가 필요하다")
		return
	out = words[1]
	DirAccess.make_dir_recursive_absolute(out)
	RenderingServer.render_loop_enabled = false
	root.disable_3d = true
	lapped = Time.get_ticks_usec()
	_rig()
	var error: String = await _open(words[0])
	if error != "":
		_fail(error)
		return
	_lap("open")
	if record != "":
		_same_camera(record.path_join(words[0] + "-sight.json"))
	quit(1 if await _audit(words[0]) > 0 else 0)


func _fail(text: String) -> void:
	push_error("gl_sight: " + text)
	quit(2)


func _load_angles(path: String, id: String) -> bool:
	if frame != Vector2i(SCREEN) or only.is_empty():
		return false
	var report: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not report is Dictionary or not report.get("targets") is Array:
		return false
	for item: Variant in report.targets:
		if not item is Dictionary or item.get("map") != id or item.get("pair") not in only:
			continue
		if locked.has(item.pair) or not item.get("first") is Dictionary:
			return false
		for angle in ["yaw_deg", "pitch_deg"]:
			if typeof(item.first.get(angle)) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(item.first[angle]):
				return false
		locked[item.pair] = item.first
	lock_sha = FileAccess.get_sha256(path)
	return locked.size() == only.size() and not lock_sha.is_empty()


func _lap(name: String) -> void:
	var now := Time.get_ticks_usec()
	clock[name] = snappedf(clock.get(name, 0.0) + (now - lapped) / 1e6, 0.001)
	lapped = now


# 준비 ---------------------------------------------------------------------

func _rig() -> void:
	spare = Rig.new()
	root.add_child(spare)
	for row: Array in [["base", BASE], ["body", BASE | BODY], ["art", BASE | ART], ["solo", BASE | SOLO]]:
		panes[row[0]] = [_pane(frame, row[1] | BRIGHT), _pane(frame, row[1] | DARK)]
	wide = [_pane(WIDE, BASE | BRIGHT), _pane(WIDE, ART | BODY)]
	wide[1].get_camera_3d().environment = null  # 이 칸만 맵의 하늘과 빛깔을 쓴다
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	for tone: Array in [["bright", BRIGHT, 1.0], ["dark", DARK, 0.0]]:
		balls[tone[0]] = _mark(sphere, tone[1], Vector3(tone[2], 0.0, 0.0), 0.0)
		skins[tone[0]] = _mark(null, tone[1], Vector3(0.0, tone[2], 0.0), 0.002)


func _pane(size: Vector2i, mask: int) -> SubViewport:
	var pane := SubViewport.new()
	pane.size = size
	pane.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var lens := Camera3D.new()
	lens.projection = Camera3D.PROJECTION_FRUSTUM
	lens.cull_mask = mask
	lens.environment = Environment.new()  # 하늘과 안개를 그리지 않는다. 가림과 무관하다
	lens.environment.background_mode = Environment.BG_COLOR
	pane.add_child(lens)
	root.add_child(pane)
	lens.make_current()
	return pane


func _mark(mesh: Mesh, layer: int, tint: Vector3, pull: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.layers = layer
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override = _paint(FLAT)
	node.material_override.set_shader_parameter(&"tint", tint)
	node.material_override.set_shader_parameter(&"pull", pull)
	root.add_child(node)
	return node


static func _paint(code: String) -> ShaderMaterial:
	var tone := ShaderMaterial.new()
	tone.shader = Shader.new()
	tone.shader.code = code
	return tone


## 맵을 열고 층을 나눈다. 잴 수 없으면 까닭을 준다.
func _open(id: String) -> String:
	if not ResourceLoader.exists("res://maps/%s.tscn" % id) or change_scene_to_file("res://maps/%s.tscn" % id) != OK:
		return "맵 %s를 열지 못했다" % id
	await scene_changed
	map = current_scene
	if not map.snapshot().playable:
		await map.playable
	player = map.player
	space = map.get_world_3d().direct_space_state
	var skin: Node = map.piece("ground").get_node_or_null(^"Skin")
	if skin == null or not skin.scene_file_path.begins_with("res://art/"):
		return "맵 %s에 지면 그림(art/%s/ground.tscn)이 없다. 그림이 들어온 뒤에 잰다" % [id, id]
	for label in only:
		var cut := label.find("-")
		if not map.data.beats.any(func(beat: Dictionary) -> bool: return beat.id == label.left(cut) and label.substr(cut + 1) in beat.see):
			return "%s는 맵 %s의 see 쌍이 아니다" % [label, id]
	for portal: Node in map.props_of("portal"):
		portal.collision_layer = 0
	for n in 30:
		await process_frame
	if _sown()[1] == 0:
		return "맵 %s에 심긴 것이 없다. 지면 그림이 서다 만 것이다" % id
	for light: Light3D in map.find_children("*", "Light3D", true, false):
		light.visible = false  # 가림과 무관하고 빛마다 셰이더를 새로 굽는다
	for part: GeometryInstance3D in player.find_children("*", "GeometryInstance3D", true, false):
		part.layers = BODY
	for prop: Node in map.get_node(^"Props").get_children():
		var look := prop.get_node_or_null(^"Skin")
		if look != null and not look.scene_file_path.begins_with("res://art/"):  # 놓인 물건의 기본 대역은 원래 있던 것이다
			for part: GeometryInstance3D in look.find_children("*", "GeometryInstance3D", true, false):
				part.layers |= BASE
	_cast()
	return ""


## 충돌 면을 그대로 뜬 지형. 카메라와 광선이 막히는 것은 모두 여기에 있다.
func _cast() -> void:
	var cast := Node3D.new()
	var clay := _paint(CLAY)
	for holder: CollisionShape3D in map.get_node(^"Pieces").find_children("*", "CollisionShape3D", true, false):
		var shape := holder.shape as ConcavePolygonShape3D
		if holder.get_parent().collision_layer & 1 == 0 or not holder.is_visible_in_tree():
			continue
		if shape == null:
			push_warning("gl_sight: 삼각면이 아닌 충돌은 지형에서 빠진다: %s" % map.get_path_to(holder))
			continue
		var copy := MeshInstance3D.new()
		copy.mesh = _weave(shape.get_faces())
		copy.material_override = clay
		copy.layers = BASE
		copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		copy.transform = holder.global_transform
		cast.add_child(copy)
	map.add_child(cast)


static func _weave(faces: PackedVector3Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## 확정 기록의 카메라와 지금 카메라가 같은지 본다. 다르면 맵이나 카메라가 바뀐 것이라 아래 결과도 그 기록과 견줄 수 없다.
func _same_camera(path: String) -> void:
	var worst := 0.0
	var count := 0
	for beat: Dictionary in map.data.beats:
		for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(path)).records:
			if row.beat == beat.id and row.desired == "see":
				var q: Vector3 = map.anchor(row.target) + Vector3.UP
				spare.snap(atan2(beat.pos.x - q.x, beat.pos.z - q.z), beat.pos + Vector3.UP * EYE)
				worst = maxf(worst, spare.global_position.distance_to(Vector3(row.camera_pos[0], row.camera_pos[1], row.camera_pos[2])))
				count += 1
	print("확정 기록의 카메라 %d개와 가장 크게 %.4f m 다르다" % [count, worst])


# 카메라 -------------------------------------------------------------------

## 그 자리에 서서 이 방위와 높낮이로 멈춰 본 카메라
func _pose(chest: Vector3, yaw: float, pitch: float, q: Vector3) -> Dictionary:
	spare.snap(yaw, chest)
	spare.pitch = pitch
	for n in 12:  # 팔이 다 늘고 줄 때까지. 72틱을 기다린 카메라와 같다
		spare.follow(0.1, chest, Vector3.ZERO, false)
	var lens := spare.global_transform
	var seen := _project(lens, spare.fov, q)
	var framed := seen.z > 0.0 and Rect2(Vector2.ZERO, SCREEN).grow(-12.0).has_point(Vector2(seen.x, seen.y))
	return {"lens": lens, "fov": spare.fov, "yaw": spare.yaw, "pitch": pitch, "open": framed and _gap(lens.origin, q) <= REACH}


## 이 방위에서 지형에 막히지 않고 단서가 화면에 드는 카메라. 기본 시점이 먼저고, 다음은 올려다보고 내려다보는 범위의 가운데와 두 끝이다.
func _picks(foot: Vector3, turn: float, q: Vector3) -> Array[Dictionary]:
	var chest := foot + Vector3.UP * EYE
	var yaw := atan2(foot.x - q.x, foot.z - q.z) + deg_to_rad(turn)
	var open: Array[Dictionary] = []
	for n in PITCHES + 1:
		var pose := _pose(chest, yaw, lerpf(Rig.PITCH_DOWN, Rig.PITCH_UP, float(n) / PITCHES), q)
		if pose.open:
			open.append(pose)
	var picks: Array[Dictionary] = []
	var level := _pose(chest, yaw, Rig.GROUND_PITCH, q)
	if level.open:
		picks.append(level)
	if not open.is_empty():
		for pose: Dictionary in [open[open.size() >> 1], open[0], open[-1]]:
			if pose not in picks:
				picks.append(pose)
	return picks


static func _nth(poses: Array[Dictionary], n: int) -> Dictionary:
	return poses[n] if n < poses.size() else {}


## x와 y는 SCREEN의 픽셀, z는 렌즈에서 잰 깊이다.
static func _project(lens: Transform3D, fov: float, p: Vector3) -> Vector3:
	var v := lens.affine_inverse() * p
	if v.z > -0.01:
		return Vector3(0.0, 0.0, -1.0)
	var unit := _unit(fov)
	return Vector3(SCREEN.x * 0.5 + v.x / -v.z * unit, SCREEN.y * 0.5 - v.y / -v.z * unit, -v.z)


## 렌즈 1 m 앞의 1 m가 SCREEN에서 몇 픽셀인가
static func _unit(fov: float) -> float:
	return SCREEN.y * 0.5 / tan(deg_to_rad(fov) * 0.5)


func _gap(from: Vector3, to: Vector3) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	return 0.0 if hit.is_empty() else to.distance_to(hit.position)


## 자리를 옮기고 몸이 땅에 앉고 둘레의 그림이 다 심길 때까지 기다린다. 심긴 수와 그림이 아는 플레이어의 자리를 남긴다.
func _stand(at: Vector3, yaw: float) -> Dictionary:
	player.place(Transform3D(Basis(Vector3.UP, yaw), at))
	var before := []
	var same := 0
	var n := 0
	while same < 3 and n < 180:
		await process_frame
		n += 1
		var now := _sown()
		same = same + 1 if n > 12 and now == before and player.is_on_floor() else 0
		before = now
	return {"frames": n, "floor": player.is_on_floor(), "fields": before[0], "plants": before[1], "lag_m": _lag()}


func _sown() -> Array[int]:
	var fields := 0
	var plants := 0
	for field: MultiMeshInstance3D in map.piece("ground").get_node(^"Skin").find_children("*", "MultiMeshInstance3D", true, false):
		if field.is_visible_in_tree() and field.multimesh != null:
			fields += 1
			plants += field.multimesh.instance_count
	return [fields, plants]


## 그림이 아는 플레이어의 자리가 실제와 얼마나 먼가. 심는 범위와 렌즈 앞 걷어내기가 이 값을 쓴다. 그런 재질이 없으면 -1이다.
func _lag() -> float:
	for field: MultiMeshInstance3D in map.piece("ground").get_node(^"Skin").find_children("*", "MultiMeshInstance3D", true, false):
		if field.is_visible_in_tree() and field.multimesh != null and field.multimesh.mesh.get_surface_count() > 0:
			var paint := (field.material_override if field.material_override != null else field.multimesh.mesh.surface_get_material(0)) as ShaderMaterial
			var actor: Variant = paint.get_shader_parameter(&"actor_base") if paint != null else null
			if actor is Vector3:
				return snappedf(actor.distance_to(player.global_position), 0.001)
	return -1.0


# 표식 ---------------------------------------------------------------------

## 단서 하나. 공은 약속한 자리(anchor 1 m 위)에 놓고, 지형이면 제 면을, 놓인 물건이면 제 모델을 함께 칠한다.
func _clue(target: String) -> Dictionary:
	var at: Vector3 = map.anchor(target)
	var kind: String = map._lists.get(target, "")
	var faces := PackedVector3Array()
	var parts: Array[GeometryInstance3D] = []
	var reach := 0.0
	if kind in PATCH:
		reach = PATCH[kind]
		var piece: Node3D = map.piece(map._rows[target].id)
		for holder: CollisionShape3D in piece.find_children("*", "CollisionShape3D", true, false):
			var shape := holder.shape as ConcavePolygonShape3D
			if shape == null or holder.get_parent().collision_layer & 1 == 0 or not holder.is_visible_in_tree():
				continue
			var all := holder.global_transform * shape.get_faces()
			for i in range(0, all.size(), 3):
				if ((all[i] + all[i + 1] + all[i + 2]) / 3.0).distance_to(at) <= reach:
					faces.append_array(all.slice(i, i + 3))
	elif kind == "props":
		var skin: Node = map.piece(target).get_node_or_null(^"Skin")
		if skin != null:
			for part: GeometryInstance3D in skin.find_children("*", "GeometryInstance3D", true, false):
				if not part.is_visible_in_tree():
					continue
				parts.append(part)
				if part is MeshInstance3D and part.mesh != null:
					for v in part.global_transform * part.mesh.get_faces():
						faces.append(v)
						reach = maxf(reach, v.distance_to(at + Vector3.UP))
	return {"target": target, "kind": kind, "q": at + Vector3.UP, "reach": reach, "parts": parts,
		"own": _weave(faces) if not faces.is_empty() else null}


## 놓인 물건은 모델의 윤곽으로 잰다. 모델이 너무 작거나 지형에 묻혔을 때만 약속한 자리의 공으로 잰다.
## 작은 모델까지 공으로 재면, 모델은 줄기 뒤에 있는데 키운 공의 테두리가 비어져 나와 보인다고 나온다(a_b26-a_fire3).
func _measure(pose: Dictionary, clue: Dictionary, names: Array) -> Dictionary:
	var prop: bool = clue.kind == "props" and clue.own != null
	var got := _draw(pose, clue, names, "own" if prop else "both")
	if prop and got.base.y < LEAST:
		got = _draw(pose, clue, names, "ball")
	return got


## 한 카메라에서 names의 칸을 그려 보이는 픽셀을 센다. x는 공, y는 제 면이나 모델이다.
func _draw(pose: Dictionary, clue: Dictionary, names: Array, marks: String) -> Dictionary:
	var lens: Transform3D = pose.lens
	var spot: Vector3 = clue.q
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(lens.origin, spot, 1))
	if not hit.is_empty() and hit.position.distance_to(spot) <= REACH:
		spot = hit.position + (lens.origin - hit.position).normalized() * 0.3
	var unit := _unit(pose.fov)
	var seen := _project(lens, pose.fov, spot)
	var pixel := Vector2(seen.x, seen.y)
	var r := maxf(BALL, BALL_PX * seen.z / unit)
	var span := maxf(r, clue.reach) / seen.z * unit * 2.2
	var zoom := 1.0
	var middle := SCREEN * 0.5
	if frame.x == CROP:
		zoom = clampf(CROP / span, 0.5, 2.0)
		middle = pixel
	var size := Vector2(frame) / zoom
	var kept: Array = clue.parts.map(func(part: GeometryInstance3D) -> int: return part.layers)
	for part: GeometryInstance3D in clue.parts:
		part.layers = 0
	for tone: String in balls:
		balls[tone].visible = marks != "own"
		skins[tone].visible = marks != "ball"
		skins[tone].mesh = clue.own
		balls[tone].global_transform = Transform3D(Basis.from_scale(Vector3.ONE * r), spot)
		balls[tone].force_update_transform()  # 프레임을 넘기지 않으므로 렌더러에 바로 알린다
	for name: String in names:
		for pane: SubViewport in panes[name]:
			_aim(pane, lens, size.y, middle, unit)
	RenderingServer.force_draw(false, 0.0)
	for i in kept.size():
		clue.parts[i].layers = kept[i]
	var corner := middle - size * 0.5
	var box := Rect2(pixel - Vector2.ONE * span * 0.5, Vector2.ONE * span).intersection(Rect2(Vector2.ZERO, SCREEN)).intersection(Rect2(corner, size))
	var part := Rect2i(Rect2((box.position - corner) * zoom, box.size * zoom))
	var got := {"spot": spot, "pixel": pixel, "far": lens.origin.distance_to(spot), "r": r, "zoom": zoom, "marks": marks}
	got.merge(pose)
	for name: String in names:
		got[name] = _count(panes[name], part) / (zoom * zoom)
		for pane: SubViewport in panes[name]:
			pane.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_lap("look")
	return got


## 게임 화면에서 middle을 가운데로 세로 tall 픽셀만큼만 보는 카메라
func _aim(pane: SubViewport, lens: Transform3D, tall: float, middle: Vector2, unit: float) -> void:
	var eye := pane.get_camera_3d()
	var grain := spare.near / unit
	eye.set_frustum(tall * grain, Vector2(middle.x - SCREEN.x * 0.5, SCREEN.y * 0.5 - middle.y) * grain, spare.near, spare.far)
	eye.global_transform = lens
	eye.force_update_transform()
	pane.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _count(pair: Array, part: Rect2i) -> Vector2:
	var bright := _bytes(pair[0])
	var dark := _bytes(pair[1])
	var ball := 0
	var own := 0
	for y in range(part.position.y, part.end.y):
		var i := (y * frame.x + part.position.x) * 3
		for x in part.size.x:
			ball += bright[i] - dark[i]
			own += bright[i + 1] - dark[i + 1]
			i += 3
	return Vector2(ball, own) / 255.0


static func _bytes(pane: SubViewport) -> PackedByteArray:
	return _shot(pane).get_data()


static func _shot(pane: SubViewport) -> Image:
	var image := pane.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image


## 지형만 있을 때의 얼마가 남았나. 공과 제 면 가운데 더 잘 보이는 쪽이다. 잴 것이 없으면 -1이다.
static func _share(part: Vector2, whole: Vector2) -> float:
	var best := -1.0
	for i in 2:
		if whole[i] >= LEAST:
			best = maxf(best, part[i] / whole[i])
	return best


## 한 화면의 판정. keep은 그림이 남긴 몫이다. 지형이나 제 몸이 먼저 가린 화면은 why에 까닭을 적고 그림을 따지지 않는다.
func _look(pose: Dictionary, clue: Dictionary) -> Dictionary:
	var got := _measure(pose, clue, ["base", "body", "art"])
	got["keep"] = _share(got.art, got.base)
	got["why"] = "terrain" if got.keep < 0.0 else "body" if _share(got.body, got.base) < SEEN else ""
	return got


# 맵 하나 ------------------------------------------------------------------

func _audit(id: String) -> int:
	var rows: Array[Dictionary] = []
	var stands := {}
	for beat: Dictionary in map.data.beats:
		var targets: Array = beat.see.filter(func(target: String) -> bool:
			return only.is_empty() or "%s-%s" % [beat.id, target] in only)
		if targets.is_empty():
			continue
		stands[beat.id] = await _stand(beat.pos, _facing(beat.pos, map.anchor(targets[0])))
		_lap("stand")
		var foot := player.global_position
		var later := []
		for target: String in targets:
			var clue := _clue(target)
			var row := _search(beat, clue)
			rows.append(row)
			if locked.is_empty() and row.verdict in ["thin", "lost"]:
				later.append([row, clue])
		for pair: Array in later:
			await _aside(pair[0], pair[1], foot)
		for row in rows.slice(-targets.size()):
			_say(row)
	return _report(id, rows, stands)


## 그 자리에 서서 카메라만 움직여 찾는다. first는 지형과 몸이 가리지 않는 첫 화면이고, 절반 넘게 남는 화면이 나오면 그친다.
func _search(beat: Dictionary, clue: Dictionary) -> Dictionary:
	var row := {"pair": "%s-%s" % [beat.id, clue.target], "kind": clue.kind, "verdict": "terrain"}
	var foot := player.global_position
	if not locked.is_empty():
		return _locked_view(row, clue, foot)
	var poses := _picks(foot, 0.0, clue.q)
	var first := {}
	var best := {"keep": -1.0}
	for n in TURNS.size() + 3:  # 방위를 조금씩 돌려 본 다음 정면에서 높낮이를 바꿔 본다
		var pose := _nth(poses, n - TURNS.size() + 1) if n >= TURNS.size() else _nth(poses if n == 0 else _picks(foot, TURNS[n], clue.q), 0)
		if pose.is_empty():
			continue
		var got := _look(pose, clue)
		if got.why != "":
			if got.why == "body" and first.is_empty():
				row.verdict = "body"
				row["behind_body"] = true
			continue
		if first.is_empty():
			first = got
		if got.keep > best.keep:
			best = got
		if best.keep >= SEEN:
			break
	if first.is_empty():
		return row
	row.verdict = "clear" if first.keep >= SEEN else "turn" if best.keep >= SEEN else "thin" if best.keep >= LOST else "lost"
	row["first"] = _tell(first, foot)
	if row.verdict != "clear":
		row["best"] = _tell(best, foot)
		row["by"] = _blame(first, clue)
		row["shot"] = _shoot(row.pair, first, clue)
	return row


## 현재 접지점과 실제 카메라 팔을 유지하고 이전 방위와 높낮이만 재현한다.
func _locked_view(row: Dictionary, clue: Dictionary, foot: Vector3) -> Dictionary:
	var old: Dictionary = locked[row.pair]
	var pose := _pose(foot + Vector3.UP * EYE, deg_to_rad(old.yaw_deg), deg_to_rad(old.pitch_deg), clue.q)
	row["locked_sha256"] = lock_sha
	if not pose.open:
		return row
	var got := _look(pose, clue)
	row["first"] = _tell(got, foot)
	row.verdict = got.why if got.why != "" else "clear" if got.keep >= SEEN else "thin" if got.keep >= LOST else "lost"
	if row.verdict != "clear":
		row["best"] = row.first
		row["by"] = []
		row["shot"] = _shoot(row.pair, got, clue)
	return row


## 두세 걸음 안에 보이는 자리가 있는지 실제로 옮겨 서서 잰다. 사이가 막혔거나 설 수 없는 자리는 건너뛴다.
func _aside(row: Dictionary, clue: Dictionary, foot: Vector3) -> void:
	var ahead: Vector3 = ((clue.q - foot) * Vector3(1.0, 0.0, 1.0)).normalized()
	for step: Vector2 in STEPS:
		var to: Vector3 = foot + ahead.cross(Vector3.UP) * step.x + ahead * step.y
		var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(to + Vector3.UP * 1.5, to + Vector3.DOWN * 1.5, 1))
		if ground.is_empty() or ground.normal.angle_to(Vector3.UP) > Rig.FLOOR_LIMIT or _gap(foot + Vector3.UP, ground.position + Vector3.UP) > 0.0:
			continue
		await _stand(ground.position, _facing(foot, clue.q))
		_lap("stand")
		if not player.is_on_floor() or player.global_position.distance_to(ground.position) > 0.5:
			continue
		for pose: Dictionary in _picks(player.global_position, 0.0, clue.q).slice(0, 1):
			var got := _look(pose, clue)
			if got.why == "" and got.keep > row.best.keep:
				row.best = _tell(got, player.global_position)
		if row.best.keep >= SEEN:
			row.verdict = "step"
			return
	if row.best.keep >= LOST:
		row.verdict = "thin"


# 가린 것 ------------------------------------------------------------------

## 그 화면에서 단서를 덮은 그림을 덮은 몫이 큰 것부터 준다. 하나씩만 지형 위에 그려 보고 고른다.
func _blame(got: Dictionary, clue: Dictionary) -> Array:
	var parts := []
	for part: GeometryInstance3D in map.find_children("*", "GeometryInstance3D", true, false):
		if part.layers & ART != 0 and part.layers & BASE == 0 and part.is_visible_in_tree() and part not in clue.parts \
				and _between(part.global_transform * part.get_aabb(), got):
			parts.append(part)
	var hits := _sift(parts, func(some: Array) -> float:
		for part: GeometryInstance3D in some:
			part.layers |= SOLO
		var left := _draw(got, clue, ["solo"], got.marks)
		for part: GeometryInstance3D in some:
			part.layers &= ~SOLO
		return 1.0 - _share(left.solo, got.base))
	var rows := []
	for hit: Array in hits.slice(0, 4):
		var part: GeometryInstance3D = hit[0]
		var row := {"what": part.get_meta(&"catalog", part.name), "covers": hit[1], "node": str(map.get_path_to(part))}
		if part is MultiMeshInstance3D:
			row["roots"] = _roots(part, got, clue)
		rows.append(row)
	return rows


## 한 묶음에서 단서를 덮은 그루의 뿌리 자리
func _roots(part: MultiMeshInstance3D, got: Dictionary, clue: Dictionary) -> Array:
	var field := part.multimesh
	var ids := range(field.instance_count).filter(func(i: int) -> bool:
		return _between(part.global_transform * field.get_instance_transform(i) * field.mesh.get_aabb(), got))
	var twin := MultiMeshInstance3D.new()
	twin.layers = SOLO
	twin.material_override = part.material_override
	twin.extra_cull_margin = part.extra_cull_margin
	twin.top_level = true
	map.add_child(twin)
	twin.global_transform = part.global_transform
	twin.force_update_transform()
	var hits := _sift(ids, func(some: Array) -> float:
		var few := MultiMesh.new()
		few.transform_format = field.transform_format
		few.use_colors = field.use_colors
		few.use_custom_data = field.use_custom_data
		few.mesh = field.mesh
		few.instance_count = some.size()
		for i in some.size():
			few.set_instance_transform(i, field.get_instance_transform(some[i]))
			if few.use_colors:
				few.set_instance_color(i, field.get_instance_color(some[i]))
			if few.use_custom_data:
				few.set_instance_custom_data(i, field.get_instance_custom_data(some[i]))
		twin.multimesh = few
		return 1.0 - _share(_draw(got, clue, ["solo"], got.marks).solo, got.base))
	twin.free()
	return hits.slice(0, 3).map(func(hit: Array) -> Dictionary:
		var root: Vector3 = part.global_transform * field.get_instance_transform(hit[0]).origin
		return {"at": _xyz(root), "covers": hit[1], "from_lens_m": snappedf(root.distance_to(got.lens.origin), 0.1)})


## 상자가 렌즈와 표식 사이에 걸치는가
static func _between(box: AABB, got: Dictionary) -> bool:
	return box.grow(got.r).intersects_segment(got.lens.origin, got.spot) != null


## 절반씩 나눠 가며 덮는 것만 남긴다. cover는 그 묶음만 그렸을 때 덮이는 몫이다. [것, 몫]을 큰 것부터 준다.
func _sift(list: Array, cover: Callable) -> Array:
	if list.is_empty():
		return []
	var much := snappedf(cover.call(list), 0.001)
	if much < TRACE:
		return []
	if list.size() == 1:
		return [[list[0], much]]
	var half := list.size() >> 1
	var hits := _sift(list.slice(0, half), cover) + _sift(list.slice(half), cover)
	hits.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	return hits


# 남기기 -------------------------------------------------------------------

## 왼쪽은 지형과 표식, 오른쪽은 게임의 화면. 모서리의 작은 칸은 표식 둘레를 키운 것이고 고리가 단서의 자리다.
func _shoot(name: String, got: Dictionary, clue: Dictionary) -> String:
	_draw(got, clue, ["base", "art"], got.marks)
	for pane in wide:
		_aim(pane, got.lens, SCREEN.y, SCREEN * 0.5, _unit(got.fov))
	RenderingServer.force_draw(false, 0.0)
	var sheet := Image.create_empty(WIDE.x * 2, WIDE.y, false, Image.FORMAT_RGB8)
	for i in 2:
		wide[i].render_target_update_mode = SubViewport.UPDATE_DISABLED
		sheet.blit_rect(_shot(wide[i]), Rect2i(Vector2i.ZERO, WIDE), Vector2i(WIDE.x * i, 0))
		var near := _shot(panes[["base", "art"][i]][0])
		if frame.x != CROP:
			near = near.get_region(Rect2i(Vector2i(got.pixel) - Vector2i.ONE * (CROP >> 1), Vector2i.ONE * CROP))
		near.resize(176, 176, Image.INTERPOLATE_NEAREST)
		var corner := Vector2i(WIDE.x * i + (8 if got.pixel.x > SCREEN.x * 0.5 else WIDE.x - 184), 8)
		sheet.fill_rect(Rect2i(corner - Vector2i.ONE * 2, Vector2i.ONE * 180), Color.WHITE)
		sheet.blit_rect(near, Rect2i(0, 0, 176, 176), corner)
		var r: float = got.r / got.far * _unit(got.fov) * 0.5 + 5.0
		for n in 720:
			var at := Vector2i(got.pixel * 0.5 + Vector2.from_angle(n * TAU / 720.0) * (r + n % 2))
			if Rect2i(Vector2i.ZERO, WIDE).has_point(at):
				sheet.set_pixelv(at + Vector2i(WIDE.x * i, 0), Color.YELLOW)
	sheet.save_png(out.path_join(name + ".png"))
	_lap("photo")
	return name + ".png"


func _say(row: Dictionary) -> void:
	if row.verdict == "clear":
		return
	var line := "%s %s" % [WORDS[row.verdict], row.pair]
	if row.has("first"):
		line += " 처음 %.0f%% 가장 나은 화면 %.0f%%" % [row.first.keep * 100.0, row.best.keep * 100.0]
		for hit: Dictionary in row.by.slice(0, 2):
			line += " | %s %.0f%% %s" % [hit.what, hit.covers * 100.0, hit.roots[0].at if not hit.get("roots", []).is_empty() else ""]
	print(line)


## 결과와, tests/spring/qa-eye/views.gd가 그대로 받는 재현 시점을 남긴다. 덮인 단서의 수를 준다.
func _report(id: String, rows: Array[Dictionary], stands: Dictionary) -> int:
	var count := {}
	var views := []
	for row in rows:
		count[row.verdict] = count.get(row.verdict, 0) + 1
		if row.has("best"):
			views.append({"map": id, "id": row.pair, "x": row.first.foot[0], "y": row.first.foot[1], "z": row.first.foot[2],
				"yaw_deg": row.first.yaw_deg, "pitch_deg": row.first.pitch_deg})
	var lines := rows.map(func(row: Dictionary) -> String: return JSON.stringify(row, "", false))
	_save(id + "-glsight.json", "{\"map\": \"%s\", \"frame\": %s, \"count\": %s, \"seconds\": %s, \"stands\": %s, \"pairs\": [\n%s\n]}\n" % [
		id, JSON.stringify([frame.x, frame.y]), JSON.stringify(count), JSON.stringify(clock), JSON.stringify(stands), ",\n".join(lines)])
	_save(id + "-views.json", JSON.stringify(views, "  ", false) + "\n")
	print("맵 %s 단서 %d개: " % [id, rows.size()], ", ".join(count.keys().map(func(key: String) -> String: return "%s %d" % [WORDS[key], count[key]])),
		" | 첫 시점이 제 몸에 가려 시점을 옮겨 잰 쌍 ", rows.filter(func(row: Dictionary) -> bool: return row.has("behind_body")).size(), " | 초 ", JSON.stringify(clock))
	if not locked.is_empty():
		return rows.size() - count.get("clear", 0)
	return count.get("lost", 0)


func _save(name: String, text: String) -> void:
	var file := FileAccess.open(out.path_join(name), FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _tell(got: Dictionary, foot: Vector3) -> Dictionary:
	return {"keep": snappedf(got.keep, 0.001), "foot": _xyz(foot), "camera": _xyz(got.lens.origin), "yaw_deg": snappedf(rad_to_deg(got.yaw), 0.01),
		"pitch_deg": snappedf(rad_to_deg(got.pitch), 0.01), "fov_deg": snappedf(got.fov, 0.01), "pixel": [roundi(got.pixel.x), roundi(got.pixel.y)],
		"mark": _xyz(got.spot), "mark_by": got.marks, "mark_r_m": snappedf(got.r, 0.01), "far_m": snappedf(got.far, 0.1),
		"terrain_px": [roundi(got.base.x), roundi(got.base.y)], "body_px": [roundi(got.body.x), roundi(got.body.y)], "art_px": [roundi(got.art.x), roundi(got.art.y)]}


static func _facing(from: Vector3, to: Vector3) -> float:
	return atan2(from.x - to.x, from.z - to.z)


static func _xyz(p: Vector3) -> Array[float]:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]
