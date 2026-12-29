class_name CameraRig
extends Node3D
## 궤도 카메라 하나. 손으로 움직이기, 제자리, 비추고 돌아오기, 따라가기를 맡는다. 공장 계산은 모른다.
## 화면 점은 모두 이 카메라가 그리는 구역의 픽셀이다. 시간은 advance()의 실제 시간으로 흐른다.
##
## 글자판이 가리는 자리는 set_safe()로 받는다. 제자리 화면은 안 가린 네모의 가운데에 공장을 맞춘다.

## 세로 시야각(도). 모형을 들여다보는 망원에 가깝게 잡아 줄이 덜 휜다.
const FOV := 40.0
## 제자리 각도: 왼쪽으로 11도 틀고 33도로 내려다본다. 더 눕히면 아파트가 높이를 다 차지해 공장이 작아진다.
const HOME_YAW := -0.19
const HOME_PITCH := 0.575
## 제자리 화면의 안 가린 네모에 꼭 들어와야 하는 점. 바닥 네 귀퉁이, 출하구 앞 트럭, 뒷문, 그리고 101동 여섯째 층의 양 끝.
const HOME_POINTS: Array[Vector3] = [
	Vector3(-0.3, 0, 0), Vector3(-0.3, 0, 12.3), Vector3(20.3, 0, 12.3), Vector3(20.3, 0, 0), Vector3(22.6, 1.0, 7.4),
	Vector3(5.2, 6.7, -3.2), Vector3(14.8, 6.7, -3.2)]
const LEVEL_ZOOM: Array[float] = [1.0, 1.5, 2.3]
const PITCH_LOW := 0.16
const PITCH_HIGH := 1.45
const NEAREST := 3.2
const FARTHEST := 74.0
const EASE := 11.0
## 한 칸을 비출 때와 따라갈 때 거리
const FOCUS_FAR := 7.0
const FOLLOW_FAR := 7.5
## 자판으로 옮기는 빠르기. 1초에 화면 높이의 이만큼
const NUDGE := 0.9


## at을 바라보며 yaw만큼 돌고 pitch만큼 내려다보고 far만큼 떨어진다.
class Rig:
	extends RefCounted
	var at := Vector3(10, 0, 6)
	var yaw := 0.0
	var pitch := 0.8
	var far := 30.0

	func copy() -> Rig:
		return make(at, yaw, pitch, far)

	static func make(p_at: Vector3, p_yaw: float, p_pitch: float, p_far: float) -> Rig:
		var r := Rig.new()
		r.at = p_at
		r.yaw = p_yaw
		r.pitch = p_pitch
		r.far = p_far
		return r

	func toward(other: Rig, w: float) -> Rig:
		return make(at.lerp(other.at, w), lerpf(yaw, other.yaw, w), lerpf(pitch, other.pitch, w), exp(lerpf(log(far), log(other.far), w)))

	func basis() -> Basis:
		return Basis.from_euler(Vector3(-pitch, yaw, 0))


var camera := Camera3D.new()
var _now := Rig.new()              # 지금
var _goal := Rig.new()             # 가려는 곳
var _moved := false                # 손으로 만졌는지. 만졌으면 창 크기가 바뀌어도 그대로 둔다
var _level := 0
var _safe := Rect2()               # 비어 있으면 화면 전체
var _screen_seen := Vector2.ZERO
var _visit := {}                   # {rig, time, seconds}
var _target := Callable()          # 따라가는 자리
## 바닥에 끌어 놓는 동안 따라가기를 세워 둔다. 화면이 밀리면 벨트가 엉뚱한 칸으로 간다
var held := false
var _home: Rig = null              # 셈해 둔 제자리
var _home_for := [Rect2(), Vector2.ZERO]
var _jolt := 0.0                   # 남은 떨림
var _jolt_time := 0.0


func _init() -> void:
	camera.fov = FOV
	camera.near = 0.25
	camera.far = 420.0
	add_child(camera)
	reset()
	settle()


func _enter_tree() -> void:
	if not _moved:
		_refit()


# ---------------------------------------------------------------- 안전 영역

## 글자판이 늘 가리는 폭을 뺀 네모(픽셀). 달라졌을 때만 움직인다. 빈 네모면 화면 전체다.
func set_safe(area: Rect2) -> void:
	if area == _safe:
		return
	_safe = area
	if not _moved:
		_refit()


func safe() -> Rect2:
	return _safe if _safe.has_area() else Rect2(Vector2.ZERO, screen())


## 그 자리가 open(잠깐 뜬 판까지 뺀 네모) 밖이면 보일 만큼만 옮긴다.
func reveal(at: Vector3, open: Rect2) -> void:
	var p := _unproject(_goal, at)
	if not open.has_area() or open.has_point(p):
		return
	_moved = true
	_slide(p.clamp(open.position, open.end) - p)


# ---------------------------------------------------------------- 손으로 움직이기

## 끌기. pixels만큼 끈 쪽으로 바닥이 따라온다.
func pan(pixels: Vector2) -> void:
	_moved = true
	stop_follow()
	_slide(pixels)
	_now.at = _goal.at
	place()


## 자판과 가장자리. way는 화면 쪽 방향(오른쪽 +x, 아래 +y). 매 장 부른다.
func nudge(way: Vector2, delta: float) -> void:
	if way == Vector2.ZERO:
		return
	_moved = true
	stop_follow()
	_slide(-way.limit_length(1.0) * screen().y * NUDGE * delta)


func _slide(pixels: Vector2) -> void:
	var middle := safe().get_center()
	var a := floor_under(_goal, middle)
	var b := floor_under(_goal, middle - pixels)
	if a.is_finite() and b.is_finite():
		_goal.at = _clamp_at(_goal.at + b - a, _goal.far)


## 끌어서 돌리고(가로) 기울인다(세로).
func orbit(pixels: Vector2) -> void:
	_moved = true
	var unit := 2.6 / screen().y
	_goal.yaw -= pixels.x * unit
	_goal.pitch = clampf(_goal.pitch + pixels.y * unit, PITCH_LOW, PITCH_HIGH)


## 한 번에 45도씩 돌린다. 제자리 각도에서 센다.
func turn(steps: int) -> void:
	_moved = true
	_goal.yaw = roundf((_goal.yaw - HOME_YAW) / (PI / 4.0) + steps) * (PI / 4.0) + HOME_YAW


## 한 번에 조금씩 세우거나(+) 눕힌다(-).
func tilt(steps: int) -> void:
	_moved = true
	_goal.pitch = clampf(_goal.pitch + steps * 0.16, PITCH_LOW, PITCH_HIGH)


## 당기거나 민다. factor가 1보다 크면 가까이. around의 바닥은 그 자리에 남는다.
func dolly(factor: float, around: Vector2) -> void:
	var far := home().far
	# 평소 화면에서 끝까지 밀어내면 그 자리에 붙는다. 한 번 더 밀면 아파트까지 보이게 물러난다.
	if factor < 1.0 and _goal.far < far * 0.995 and _goal.far / factor >= far * 0.995 and absf(angle_difference(_goal.yaw, HOME_YAW)) < 0.02 and absf(_goal.pitch - HOME_PITCH) < 0.02:
		reset()
		return
	_moved = true
	_pull_to(_goal.far / factor, around)
	_level = 0
	for i in LEVEL_ZOOM.size():
		if _goal.far <= far / LEVEL_ZOOM[i] * 1.12:
			_level = i


func _pull_to(far: float, around: Vector2) -> void:
	far = clampf(far, NEAREST, FARTHEST)
	var spot := floor_under(_goal, around)
	_goal.far = far
	if spot.is_finite():
		var moved := floor_under(_goal, around)
		if moved.is_finite():
			_goal.at += spot - moved
	_goal.at = _clamp_at(_goal.at, _goal.far)


## 정해 둔 세 단계(0 전체 ~ 2 가까이). 사진과 검사에서 쓴다.
func set_level(level: int, around: Vector2) -> void:
	_level = clampi(level, 0, LEVEL_ZOOM.size() - 1)
	if _level == 0 and not _moved:
		_goal = home()
		return
	_pull_to(home().far / LEVEL_ZOOM[_level], around)


func level() -> int:
	return _level


## 제자리. 평소 각도와 거리로 돌아간다.
func reset() -> void:
	_moved = false
	_level = 0
	stop_follow()
	_goal = home()
	_now.yaw = HOME_YAW + wrapf(_now.yaw - HOME_YAW, -PI, PI)


func is_home() -> bool:
	return not _moved


## 평소 짓는 화면. 안 가린 네모에 바닥 전체와 아파트 여섯 층이 들어오는 가장 가까운 자리다. 앞쪽 끝을 네모 아래에 붙인다.
func home() -> Rig:
	if _home == null or _home_for != [safe(), screen()]:
		_home_for = [safe(), screen()]
		_home = _fit(safe())
	return _home.copy()


## 각도를 정해 두면 답이 하나로 떨어진다. 카메라 축으로 옮긴 점마다 "네모의 네 변 안"이라는 조건을 세우고 가장 가까운 거리를 고른다.
func _fit(open: Rect2) -> Rig:
	var want := open.grow_individual(-open.size.x * 0.035, 0.0, -open.size.x * 0.035, -open.size.y * 0.018)
	var half := screen() * 0.5
	var unit := _slope() / half.y                      # 화면 한 픽셀이 거리 1에서 차지하는 폭
	var left := (want.position.x - half.x) * unit
	var right := (want.end.x - half.x) * unit
	var top := (half.y - want.position.y) * unit
	var bottom := (half.y - want.end.y) * unit
	var axes := Rig.make(Vector3.ZERO, HOME_YAW, HOME_PITCH, 1.0).basis()
	var x_low := INF
	var x_high := -INF
	var y_low := INF
	var y_high := -INF
	for p in HOME_POINTS:
		var q := p * axes
		x_low = minf(x_low, q.x + left * q.z)
		x_high = maxf(x_high, q.x + right * q.z)
		y_low = minf(y_low, q.y + bottom * q.z)
		y_high = maxf(y_high, q.y + top * q.z)
	var away := maxf((x_high - x_low) / (right - left), (y_high - y_low) / (top - bottom))
	var stand := axes * Vector3((x_low - left * away + x_high - right * away) * 0.5, y_low - bottom * away, away)
	# 바라보는 점은 네모 가운데에 놓이는 바닥 위의 점이다(eye의 셈을 거꾸로)
	var off := (open.get_center() - half) * 2.0 * _slope() / screen().y
	var far := stand.y / (axes.z.y + off.y * axes.y.y)
	return Rig.make(stand - (axes.z - axes.x * off.x + axes.y * off.y) * far, HOME_YAW, HOME_PITCH, clampf(far, NEAREST, FARTHEST))


# ---------------------------------------------------------------- 비추기와 따라가기

## seconds 동안 rig로 갔다가 하던 자리로 돌아온다. 공장이 멈춰 있어도 움직인다.
func visit(rig: Rig, seconds: float) -> void:
	_visit = {"rig": rig, "time": 0.0, "seconds": maxf(seconds, 0.1)}


## 비추던 것을 그만두고 바로 돌아온다. 아무 단추나 눌렀을 때 쓴다.
func leave() -> void:
	if is_visiting():
		_visit.time = maxf(_visit.time, _visit.seconds - _ramp())


func is_visiting() -> bool:
	return not _visit.is_empty()


## 비추는 정도 0~1. 0이면 평소 카메라다.
func visit_weight() -> float:
	if _visit.is_empty():
		return 0.0
	var s: float = _visit.seconds
	var t: float = _visit.time
	return smoothstep(0.0, _ramp(), t) * (1.0 - smoothstep(s - _ramp(), s, t))


## 비추기 시작한 뒤 지난 정도 0~1
func visit_part() -> float:
	return clampf(_visit.time / _visit.seconds, 0.0, 1.0) if is_visiting() else 0.0


func _ramp() -> float:
	return minf(0.55, float(_visit.seconds) * 0.3)


## point()가 주는 자리(Vector3)를 따라간다. 유한하지 않은 값이면 그 장은 가만히 있는다. 돌리기와 당기기는 그대로 된다.
func follow(point: Callable) -> void:
	_target = point
	_moved = true
	_goal.far = minf(_goal.far, FOLLOW_FAR)


func stop_follow() -> void:
	_target = Callable()


func is_following() -> bool:
	return _target.is_valid()


# ---------------------------------------------------------------- 장면이 직접 잡기

## 바로 그 자리에 둔다. at은 바라보는 점, 각도는 도, far는 거리(칸).
func look_from(at: Vector3, yaw_deg: float, pitch_deg: float, far: float) -> void:
	aim(Rig.make(at, deg_to_rad(yaw_deg), deg_to_rad(pitch_deg), far))


func aim(rig: Rig) -> void:
	_moved = true
	_now = rig.copy()
	_goal = rig.copy()
	place()


## 움직이던 것을 바로 끝낸다(검사와 첫 화면용).
func settle() -> void:
	_now = _goal.copy()
	_visit = {}
	place()


## 지금 화면에 보이는 카메라
func shown() -> Rig:
	return _now.toward(_visit.rig, visit_weight()) if is_visiting() else _now


func advance(delta: float) -> void:
	if screen() != _screen_seen and not _moved:
		_refit()
	_screen_seen = screen()
	if _target.is_valid() and held:
		_goal.at = _now.at
	elif _target.is_valid():
		var at: Vector3 = _target.call()
		if at.is_finite():
			# 트럭이 굴속으로 사라져도 땅속까지 따라가지 않고 굴 어귀에서 배웅한다
			_goal.at = Vector3(clampf(at.x, -1.5, 22.6), 0, clampf(at.z, -1.5, 13.0))
	_now = _now.toward(_goal, 1.0 - exp(-delta * EASE))
	if is_visiting():
		_visit.time += delta
		if _visit.time >= _visit.seconds:
			_visit = {}
	_jolt_time += delta
	_jolt = maxf(0.0, _jolt - delta * 2.2)
	place()


## 쿵 하고 아주 조금 흔든다. 켜고 끄는 일은 factory_view의 shaking이 본다.
func jolt(amount: float) -> void:
	_jolt = clampf(maxf(_jolt, amount), 0.0, 1.0)


func still() -> void:
	_jolt = 0.0


func place() -> void:
	var r := shown()
	camera.basis = r.basis()
	var at := eye(r)
	at.y = maxf(at.y, 0.35)
	if _jolt > 0.0:
		var size := _jolt * _jolt * 0.0022 * r.far
		at += camera.basis.x * sin(_jolt_time * 47.0) * size * 0.6 + camera.basis.y * sin(_jolt_time * 61.0) * size
	camera.position = at


func _refit() -> void:
	_screen_seen = screen()
	_goal = home()
	_now = _goal.copy()


# ---------------------------------------------------------------- 셈

func screen() -> Vector2:
	return get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1600, 900)


## 지금 한 칸의 화면 폭(픽셀). 바라보는 자리에서 잰다.
func cell_pixels() -> float:
	return screen().y / (2.0 * _slope() * shown().far)


## 눈의 자리. at이 안 가린 네모의 가운데에 오게 옆으로 비켜 선다.
func eye(r: Rig) -> Vector3:
	var off := (safe().get_center() - screen() * 0.5) * (2.0 * _slope() * r.far / screen().y)
	var b := r.basis()
	return r.at + b.z * r.far - b.x * off.x + b.y * off.y


## 그 카메라로 봤을 때 화면 점이 닿는 바닥. 하늘을 보면 유한하지 않은 값이다.
func floor_under(r: Rig, p: Vector2) -> Vector3:
	var size := screen()
	var q := (p / size * 2.0 - Vector2.ONE) * Vector2(_slope() * size.x / size.y, -_slope())
	var way := r.basis() * Vector3(q.x, q.y, -1.0)
	if way.y > -0.02:
		return Vector3(INF, INF, INF)
	var from := eye(r)
	return from - way * (from.y / way.y)


func _unproject(r: Rig, at: Vector3) -> Vector2:
	var local := r.basis().inverse() * (at - eye(r))
	var size := screen()
	var q := Vector2(local.x, -local.y) / maxf(-local.z, 0.01) / Vector2(_slope() * size.x / size.y, _slope())
	return (q + Vector2.ONE) * 0.5 * size


static func _slope() -> float:
	return tan(deg_to_rad(FOV) * 0.5)


## 공장을 놓치지 않을 만큼만 움직인다.
static func _clamp_at(at: Vector3, far: float) -> Vector3:
	var slack := clampf(far * 0.12, 0.0, 4.0)
	return Vector3(clampf(at.x, -1.0 - slack, 22.0 + slack), at.y, clampf(at.z, -3.0 - slack, 13.0 + slack))
