extends RefCounted
## 풀밭의 칸을 걷는 동안 나눠 짓는다. grove.gd와 D의 field.gd가 함께 쓴다.
##
## 10 m 경계를 넘는 한 프레임에 새로 설 칸을 모두 짓고 물러난 칸을 모두 풀면 50 ms를 넘긴다. 어느 칸이 언제 보이는지는
## stream_grid.gd가 정한 그대로 두고, 짓고 푸는 때만 옮긴다.
##   앞    곧 넘을 경계 너머의 칸을 감춘 채 조금씩 짓는다.
##   경계  물러난 칸을 감추고 지어 둔 칸을 드러낸다. 덜 지은 칸은 그 자리에서 마저 지으므로 빈 칸이 서지 않는다.
##   뒤    감춘 칸은 떠난 자리에서 REACH걸음까지 쥐고 있다가 푼다. 그 안에서 돌아서면 다시 짓지 않는다.
## 짓고 푸는 일을 합쳐 경계까지 남은 프레임으로 나눈 것이 한 프레임의 몫이다. 그래서 아무리 빨리 걸어도, 프레임이 드물어도
## 풀 칸은 다음 경계 앞에서 다 풀리고 쌓이지 않는다. 시계를 보지 않으므로 같은 걸음이면 같은 프레임에 같은 일을 한다.
## 걷는 프레임 없이 경계를 잇달아 넘으면 남은 칸을 한 번만 더 미루고, 그다음 경계에서 마저 푼다.
## 칸의 그림은 자리와 정밀도로만 정해진다. 먼저 짓거나 나눠 짓거나 쥐었다 다시 써도 한 번에 지은 것과 같다.
## 순간 이동하거나 도구가 delta 0으로 부르면 아무것도 감추어 두지 않고 그 자리에서 짓고 푼다.
##
## 칸은 Vector3i(칸의 x, 칸의 z, 정밀도)로 부른다. 쓰는 쪽은 다음을 내놓는다.
##   EFFORT            정밀도마다 한 칸을 짓는 데 드는 일의 어림. 포기 후보 하나를 고르거나 세우는 몫이 1이다
##   fresh(center)     중심이 center로 바뀌면 새로 설 칸. 지금 그 정밀도로 서 있는 칸은 뺀다
##   plot(key)         감춘 빈 칸을 하나 연다. batch와 ready를 지닌 장부를 돌려준다
##   till(plot, quota) 그 칸을 quota만큼 더 짓고 쓴 몫을 돌려준다. 다 지으면 ready가 참이 된다

const StreamGrid := preload("res://art/shared/stream_grid.gd")
const RUNWAY := 0.6  # 남은 프레임 가운데 일하는 데 쓰는 몫. 나머지는 걷다가 달리거나 구를 때의 여유다
const LEAST := 60  # 한 프레임에 하는 가장 적은 일
const OPEN := 10  # 칸 하나를 여는 몫
const FREE := 20  # 칸 하나를 푸는 몫
const SOON := 3.0  # s. 이 안에 넘을 경계를 준비한다
const BESIDE := 3.0  # m. 이보다 가까운 경계는 어디로 걷든, 걷다 멈추었든 준비한다. 꺾으면 곧 넘는다
const REACH := 2  # 감춘 칸을 쥐고 있는 걸음 수
const LEAP := 3.0  # m. 한 프레임에 이보다 멀리 옮겨지면 걸은 것이 아니라 순간 이동이다
const STIR := 0.2  # m. 순간 이동한 뒤 이만큼 걸어야 준비를 시작한다. 자리만 옮겨 재는 도구는 감춘 칸을 만나지 않는다
const ALL := 1 << 30

var _host
var _kept := {}  # 칸 → 감춘 그림. 곧 설 칸과 물러난 칸이다
var _home := {}  # 칸 → 그 칸이 서는 중심. 물러난 칸은 떠난 중심, 지어 둔 칸은 넘어갈 중심이다
var _open := {}  # 감춘 칸 가운데 아직 짓는 중인 칸 → 장부
var _stale := []  # 풀 차례인 칸
var _late := []  # 지난 경계까지 다 풀지 못해 한 번 미룬 칸
var _lists := {}  # 이웃한 중심 → 그리로 넘으면 새로 설 칸
var _center := Vector2i.MAX
var _from := Vector2i.MAX  # 방금 떠난 중심
var _at := Vector2.INF
var _walked := 0.0  # 순간 이동한 뒤로 걸은 거리(m)
var _stray := true  # 걷지 않고 경계를 넘었다


func _init(host) -> void:
	_host = host


## 중심이 바뀐 프레임에 leave()와 take()보다 먼저 부른다. 새로 설 칸을 돌려준다.
func cross(point: Vector2, center: Vector2i, delta: float) -> Array[Vector3i]:
	var step := point.distance_to(_at)
	_stray = delta <= 0.0 or step > LEAP
	_walked = 0.0 if _stray else _walked + step
	_at = point
	_from = _center
	_center = center
	var due: Array[Vector3i] = _lists[center] if _lists.has(center) else _host.fresh(center)
	var back: Array[Vector3i] = []
	_lists = {_from: back}  # 되돌아가면 설 칸은 지금 물러나는 칸이다. leave()가 채운다
	for key: Vector3i in _late:  # 지금 설 칸은 남긴다
		if not due.has(key):
			_drop(key)
	_late = _stale
	_stale = _kept.keys().filter(func(key: Vector3i) -> bool: return _stray or not _near(key, center))
	if _stray:
		while not _stale.is_empty():
			_drop(_stale.pop_back())
		_lists.clear()
	return due


## 물러난 칸을 거둔다.
func leave(key: Vector3i, batch: Node3D) -> void:
	if _stray:
		batch.free()
		return
	batch.hide()
	_kept[key] = batch
	_home[key] = _from
	_lists[_from].append(key)


## 새로 설 칸을 드러낸다. 다 짓지 못했으면 이 자리에서 마저 짓는다.
func take(key: Vector3i) -> Node3D:
	if not _kept.has(key):
		_break_ground(key, _center)
	if _open.has(key):
		while not _open[key].ready:
			_host.till(_open[key], ALL)
	var batch: Node3D = _kept[key]
	_forget(key)
	batch.show()
	return batch


## 경계를 넘지 않은 프레임마다 부른다.
func walk(point: Vector2, delta: float) -> void:
	var step := point - _at
	_at = point
	_walked = 0.0 if delta <= 0.0 or step.length() > LEAP else _walked + step.length()
	if _walked < STIR:
		return
	var quota := LEAST
	var need := FREE * _stale.size()
	var todo := {}  # 지을 칸을 급한 차례로 → 그 칸이 설 중심
	var listed := false
	for row: Array in _ahead(point, step, delta):
		if not _lists.has(row[1]):
			if listed:  # 목록은 프레임마다 하나씩 뽑는다
				break
			listed = true
			_lists[row[1]] = _host.fresh(row[1])
		for key: Vector3i in _lists[row[1]]:
			if not todo.has(key) and (_open.has(key) or not _kept.has(key)):
				todo[key] = row[1]
				need += _host.EFFORT[key.z]
		quota = maxi(quota, ceili(need / (RUNWAY * row[0])))
	while quota > 0 and not _stale.is_empty():
		_drop(_stale.pop_back())
		quota -= FREE
	for key: Vector3i in todo:
		if quota <= 0:
			return
		if not _open.has(key):
			_break_ground(key, todo[key])
			quota -= OPEN
		if quota > 0:
			quota -= _host.till(_open[key], quota)
		if not _open[key].ready:
			return
		_open.erase(key)


## 준비할 이웃을 먼저 넘을 차례로. [그 경계까지 남은 프레임, 중심]이다.
func _ahead(point: Vector2, step: Vector2, delta: float) -> Array:
	var due := []
	var beside := []
	for axis in 2:
		for side: int in [-1, 1]:
			var next := _center
			next[axis] += side
			var gap := StreamGrid.gap(point, _center, axis, side)
			var pace := step[axis] * side
			if pace > 0.0 and gap * delta < SOON * pace:
				due.append([gap / pace, next])
			elif gap < BESIDE:
				beside.append([INF, next])
	if due.size() == 2:  # 비스듬히 걸으면 모서리 너머의 칸까지 이어서 짓는다
		if due[1][0] < due[0][0]:
			due.reverse()
		due.append([due[1][0], due[0][1] + due[1][1] - _center])
	return due + beside


func _break_ground(key: Vector3i, center: Vector2i) -> void:
	_open[key] = _host.plot(key)
	_kept[key] = _open[key].batch
	_home[key] = center


func _forget(key: Vector3i) -> void:
	_kept.erase(key)
	_home.erase(key)
	_open.erase(key)


## 풀 차례인 칸을 하나 푼다. 그사이 다시 섰거나 다시 물러난 칸은 둔다.
func _drop(key: Vector3i) -> void:
	if _kept.has(key) and (_stray or not _near(key, _center)):
		_kept[key].free()
		_forget(key)


func _near(key: Vector3i, center: Vector2i) -> bool:
	var off := (_home[key] as Vector2i - center).abs()
	return maxi(off.x, off.y) <= REACH
