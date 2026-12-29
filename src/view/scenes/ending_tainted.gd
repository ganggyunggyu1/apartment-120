extends "res://src/view/scenes/stage.gd"
## 물든 납품. 불이 나가고 바닥이 비었다가, 내가 놓은 순서대로 공장이 저절로 다시 지어진다. 다 지어지면 눈금이 하나씩 켜지고 혼자 돈다.
##
## 재생은 흉내가 아니라 계산을 그대로 쓴다. 새 판(_again)에 command_log를 차례로 넣고, 트럭이 떠난 자리(records)마다 그때의 보상을 준다.
## 그래서 놓기, 옮기기, 돌리기, 자리 잡기, 지하 벨트, 되돌리기가 모두 그때와 똑같이 되풀이된다. 짓는 동안에도 판을 돌려서 벨트에 물건이 흐른다.
## 저절로 채워진 자리의 번호까지 맞지 않으면(물든 기계가 보관함에 섞인 판) 마지막에 진짜 공장을 그대로 옮긴다.

const Sim := preload("res://src/sim/factory_sim.gd")
const Ghost := preload("res://src/view/ghost.gd")
const Tower := preload("res://src/view/tower.gd")
const Look := preload("res://src/view/look.gd")

const DARK_AT := 0.9
const BUILD_FROM := 2.1
const BUILD_TIME := 8.9
const WAKE_FROM := 11.3        ## 다 지어진 기계의 눈금이 하나씩 켜지는 때
const RISE_FROM := 13.0        ## 카메라가 아파트로 올라가는 때
const LENGTH := 18.4
const NIGHT := 0.17            ## 불이 나간 바닥에 남는 빛
const AHEAD := 4               ## 이만큼 앞의 자리에 윤곽이 먼저 뜬다
const FAINT := 0.15            ## 그 윤곽의 진하기

var _home: Rig
var _again: Sim                      # 다시 짓는 판
var _ops: Array[Dictionary] = []     # command_log와 보상을 시간 순서로. 보상은 {reward: 트럭 번호}
var _next := 0
var _emptied := false
var _drift := false                  # 번호가 어긋났는지
var _copied := false                 # 그래서 마지막에 진짜 공장을 그대로 옮겼는지
var _owed := 0.0                     # 아직 안 돌린 틱
var _outline: Ghost
var _spot := Vector3(6, 0, 4)        # 지금 짓는 자리
var _lit := Vector3(6, 0, 4)         # 작업등이 비추는 자리(뒤따라간다)


func start(p_view: FactoryView, arg: Variant = null) -> void:
	super(p_view, arg)
	_home = view.home_rig()
	_again = Sim.new(view.sim._balance, 1994, false)
	_again.truck.state = &"done"  # 이 판에는 트럭이 오지 않는다. 다 만든 것은 출하구 앞에 쌓인다.
	_again.take_events()
	var log: Array[Dictionary] = view.sim.command_log
	var at := 0
	for r: Dictionary in view.sim.records:
		# 보상은 그 틱의 계산 안에서 들어왔고, 같은 틱의 명령은 그 뒤에 왔다
		while at < log.size() and int(log[at].tick) < int(r.tick):
			_ops.append(log[at])
			at += 1
		_ops.append({"reward": r.index})
	_ops.append_array(log.slice(at))
	_outline = Ghost.new(Ghost.PLAN)
	for paint in _outline._paints:
		paint.set_shader_parameter("strong", FAINT)  # 어두운 바닥에서 석고처럼 튀지 않게
	add_child(_outline)


func advance(delta: float) -> void:
	super(delta)
	_lights()
	view.room.animate(view.sim, delta)
	if time > DARK_AT and not _emptied:
		_empty()
	if _emptied:
		_build()
		_run(delta)
	else:
		view.things.render(0.0, view.sim.tick / 20.0, 0.0, delta)
	_look(delta)
	if time > RISE_FROM:
		_haunt(smoothstep(RISE_FROM + 0.4, LENGTH - 1.9, time))
	if time >= LENGTH:
		end()


func skip() -> void:
	if not _done:
		if not _emptied:
			_empty()
		time = LENGTH
		curtain(0.0)
	super()


## 남은 기록을 한꺼번에 다시 짓는다(검사용). 짓는 명령 수를 돌려준다.
func replay_all() -> int:
	while _next < _ops.size():
		_do(_ops[_next])
		_next += 1
	return _ops.size()


func plan() -> Dictionary:
	return _again.buildings


# ---------------------------------------------------------------- 짓기

## 화면을 다시 짓는 판으로 바꿔 끼운다. 여기부터 바닥은 이 판을 그린다.
func _empty() -> void:
	_emptied = true
	view.items.clear()
	view.things.sim = _again
	_show(false)


func _show(animated: bool) -> void:
	view.show_plan(_again.buildings, animated, false)
	view.things._log_seen = _again.command_log.size()  # 이미 맞췄으니 집게를 부르지 않는다.


## 기록 순서대로 다시 짓는다. 처음에는 하나씩, 뒤로 갈수록 빨라진다.
func _build() -> void:
	if _next >= _ops.size():
		return
	var s := clampf((time - BUILD_FROM) / BUILD_TIME, 0.0, 1.0)
	var goal := ceili(_ops.size() * pow(s, 1.55))
	if goal <= _next:
		if _next == 0:
			_point_ahead()
		return
	while _next < goal:
		_do(_ops[_next])
		_next += 1
	if _next == _ops.size() and (_drift or not _is_same()):
		_copy_real()
	_show(true)
	_point_ahead()


func _do(op: Dictionary) -> void:
	if op.has("reward"):
		_again._give_reward(_again._balance["rewards"][op.reward])
		return
	match String(op.cmd):
		"grab", "hand_to_shelf", "shelf_to_hand", "discard_hand":
			return  # 손에 든 물건은 다시 지을 것이 아니다.
		"teach":
			var b := _again.building_at(op.cell)
			var real: Sim.Building = view.sim.buildings.get(op.get("id", 0))
			if b != null:
				b.taught = real.taught if real != null and real.taught != 0 else Sim.TALK
			return
		"choose_reward":
			if not _again.pending_choice:  # 뒷문에서 받은 것
				_again.pending_choice = true
				_again._choices_left = 1
	var done := _again.run_command(op)
	if not done.ok or (op.has("id") and done.has("id") and int(done.id) != int(op.id)):
		_drift = true
	if op.has("cell") and op.cell is Vector2i:
		_spot = Vector3(op.cell.x + 0.5, 0, op.cell.y + 0.5)


## 곧 지을 자리에 윤곽을 먼저 띄운다.
func _point_ahead() -> void:
	var list: Array[Dictionary] = []
	for i in range(_next, _ops.size()):
		var op := _ops[i]
		if op.get("cmd", "") in ["place", "plan"]:
			list.append({"type": StringName(op.type), "cell": op.cell, "dir": op.dir, "reach": op.get("reach", 0), "ok": true})
			if list.size() >= AHEAD:
				break
	_outline.show_many(list)


func _is_same() -> bool:
	if _again.buildings.size() != view.sim.buildings.size():
		return false
	for b: Sim.Building in view.sim.buildings.values():
		var mine: Sim.Building = _again.buildings.get(b.id)
		if mine == null or mine.type != b.type or mine.cell != b.cell or mine.dir != b.dir or mine.reach != b.reach:
			return false
	return true


## 진짜 공장을 그대로 옮긴다. 위에 있던 물건도 그대로다.
func _copy_real() -> void:
	var copy := Sim.new(view.sim._balance, 1994, view.sim._anomalies_on)  # 이상 현상을 켠 판의 기록은 켠 판만 읽는다
	if not copy.from_dict(view.sim.to_dict()):
		push_error("물든 결말: 공장을 옮기지 못했어요. %s" % copy.save_problem(view.sim.to_dict()))
		return
	copy._anomalies_on = false
	copy._bags.clear()  # 새로 만드는 것에는 이상한 것이 안 섞인다
	copy.truck.state = &"done"
	copy.take_events()
	_again = copy
	_copied = true
	view.items.clear()
	view.things.sim = _again


# ---------------------------------------------------------------- 혼자 돌기

func _run(delta: float) -> void:
	var before := _again.tick + _owed
	_owed += delta * Sim.TICKS_PER_SEC * (2.0 if time < WAKE_FROM else 1.3)
	while _owed >= 1.0:
		_owed -= 1.0
		_again.step()
	_again.take_events()
	if time > WAKE_FROM:
		_wake()
	view.things.render(_owed, (_again.tick + _owed) / Sim.TICKS_PER_SEC, (_again.tick + _owed - before) / Sim.TICKS_PER_SEC, delta)


## 기계마다 조금씩 늦게 눈금이 셋까지 찬다.
func _wake() -> void:
	for b: Sim.Building in _again.buildings.values():
		if b.size.x < 2 or b.taint >= 3:
			continue
		var since := time - WAKE_FROM - float((b.id * 29) % 17) / 17.0 * 1.1
		while b.taint < clampi(int(since / 0.30) + 1, 0, 3) and since > 0.0:
			_again._gauge_up(b)


## 창이 하나씩 꺼지고 그 자리에 사람이 선다. 창빛이 벽과 앞마당에 번지던 것도 같이 준다.
func _haunt(amount: float) -> void:
	view.room.haunt(amount)
	var left := 1.0 - amount
	var lit := Vector3.ZERO
	for i in view.room.towers.size():
		lit[i] = view.room.towers[i].brightness() * left
	Look.shader("land").set_shader_parameter("tower_light", lit)
	var glow := Vector3.ZERO
	for h in mini(Tower.HOMES, view.sim.houses.size()):
		if view.sim.houses[h] == Sim.HOUSE_OK:
			glow[h / (Tower.HOMES / 3)] += 0.050 * left
	RenderingServer.global_shader_parameter_set(&"tower_glow", glow)


# ---------------------------------------------------------------- 빛과 카메라

func _lights() -> void:
	# 한 번 깜빡이고 꺼진다. 다시 희미하게 보일 때는 바닥이 비어 있다.
	var level := 1.0
	if time > DARK_AT:
		level = NIGHT * smoothstep(DARK_AT + 0.6, DARK_AT + 1.4, time)
	elif (time > 0.50 and time < 0.60) or (time > 0.72 and time < 0.76):
		level = 0.22
	# 다 지으면 형광등 몇 개가 저절로 돌아온다
	level = lerpf(level, 0.46, smoothstep(WAKE_FROM + 0.4, WAKE_FROM + 1.6, time) * (0.55 if sin(time * 31.0) > 0.86 and time < WAKE_FROM + 1.8 else 1.0))
	view.set_lights(level)
	var work := smoothstep(BUILD_FROM - 0.3, BUILD_FROM + 0.4, time) * (1.0 - smoothstep(WAKE_FROM - 0.4, WAKE_FROM + 0.5, time))
	var focus := view.lighting.focus
	focus.visible = work > 0.0
	focus.light_energy = 15.0 * work * (0.93 + 0.07 * sin(time * 27.0) * sin(time * 11.0))
	focus.light_color = Color("d6ecec")
	focus.spot_angle = 27.0
	focus.spot_range = 11.0


func _look(delta: float) -> void:
	_lit = _lit.lerp(_spot, 1.0 - exp(-delta * 5.0))
	view.lighting.focus.look_at_from_position(_lit + Vector3(-1.9, 6.2, 1.2), _lit, Vector3.FORWARD)
	var close := Rig.make(Vector3(9.4, 0.2, 5.6).lerp(_lit, 0.34), lerpf(-0.30, -0.62, smoothstep(BUILD_FROM, WAKE_FROM, time)), lerpf(0.60, 0.50, smoothstep(BUILD_FROM, WAKE_FROM, time)), 19.0)
	var whole := Rig.make(Vector3(10.6, 0.2, 5.4), -0.50, 0.46, 24.0)
	# 불 꺼진 창가에 선 사람들이 보일 만큼 다가갔다가, 결과 글자가 뜨면 물러나 글자 오른쪽에 둔다
	var after := maxf(time - LENGTH, 0.0)
	var both := Rig.make(Vector3(10.0, 5.6, -2.0), -0.34, 0.15, 25.0)
	var close_up := Rig.make(Tower.place_of(51) + Vector3(0.55, 0.3, 0), -0.24, -0.02, 6.6)
	var last := Rig.make(Vector3(5.6, 6.7, -2.6), -0.30 + 0.05 * sin(after * 0.05), 0.12, 27.0)
	var r := _home.toward(close, smoothstep(DARK_AT, BUILD_FROM + 1.6, time))
	r = r.toward(whole, smoothstep(BUILD_FROM + BUILD_TIME - 2.4, WAKE_FROM + 0.8, time))
	r = r.toward(both, smoothstep(RISE_FROM - 0.3, RISE_FROM + 2.2, time))
	r = r.toward(close_up, smoothstep(RISE_FROM + 1.5, LENGTH + 0.3, time))
	r = r.toward(last, smoothstep(0.2, 5.0, after))
	view.aim_rig(r)
