extends Control
## 왼쪽 위 트럭 판. 남은 대수와 시간, 실은 만큼 켜지는 창, 공장 맥박 두 줄. 야근에는 끝나는 수까지 얼마나 찼는지 한 줄이 더 붙는다.
## 한 층이 여덟 집이라 창도 여덟 개씩 끊는다. 이대로 가면 어디까지 실릴지는 창 줄 밑의 바늘이 가리킨다.

signal neck_pressed(id: int)

const Kit := preload("res://src/ui/ui_kit.gd")
const Plate := preload("res://src/ui/plate.gd")
const Words := preload("res://src/ui/words.gd")
const WIDTH := 364.0
const SHORT_HEIGHT := 124.0   ## 시간 제한이 없는 1번 트럭
const TALL_HEIGHT := 176.0    ## 그 뒤로는 늘 이 높이. 말이 없는 동안에도 줄을 비워 두지 줄이지 않는다
const BUDGET_HEIGHT := 46.0   ## 야근에 붙는 줄
const HURRY := 30          ## 남은 시간이 이 초 아래면 주황으로
const GUESS_AFTER := 20    ## 트럭이 오고 이만큼 지나야 예상 대수를 말한다(초)
const NECK_HOLD := 6.0     ## 한 번 띄운 까닭은 이만큼은 둔다(초)
## 예상은 물건이 몰려올 때마다 몇 대씩 오르내린다. 이 초만큼 고르게 펴서 보고, 말은 넉넉히 달라져야 바꾼다.
const EVEN := 12.0
const RATE_EVEN := 6.0     ## 분당 대수도 이 초만큼 고르게 편다. 7대와 8대를 몇 초마다 오가면 눈이 거기로 간다
const RATE_STEP := 0.7     ## 편 값이 이만큼 벌어져야 숫자를 바꾼다(대)
const RATE_JUMP := 3.0     ## 한 번에 이만큼 달라지면 펴지 않고 바로 바꾼다
enum Say { NOTHING, SHORT, TIGHT, FINE }
const ENOUGH := 3.0        ## 이만큼 남으면 다 싣는다고 한다(대). 모자라다고도 이만큼은 모자라야 한다
const PAD := 16.0

var _shown: Array = []     ## [state, index, 남은 대수, 초, 멈춤, 받을 것, 실은 대수, 물량]
var _pulse_line := ""
var _rate := -1            ## 보여 주는 분당 대수
var _rate_even := 0.0      ## 고르게 편 분당 대수와 마지막으로 편 틱
var _rate_at := 0
var _say := Say.NOTHING    ## 이대로면 어떤지
var _even := 0.0           ## 고르게 편 예상
var _even_at := -1         ## 마지막으로 편 틱과 그때 트럭
var _even_for := -1
var _neck := ""
var _neck_id := -1
var _neck_why := ""
var _neck_age := 0.0
var _guess := -1
var _budget: Array[Array] = []   ## 야근의 [이름, 지금, 끝나는 수, 색]. 첫 밤에는 비었다
var _last := {}            ## 방금 떠난 트럭의 기록. 규칙이 저장까지 해 둔 것을 읽는다
var _button := Button.new()


func _init() -> void:
	size = Vector2(WIDTH, SHORT_HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_button.flat = true
	_button.focus_mode = Control.FOCUS_NONE
	_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_button.tooltip_text = "누르면 그 기계로 이동"
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_button.position = Vector2(6, 144)
	_button.size = Vector2(WIDTH - 12, 28)
	_button.pressed.connect(func() -> void: neck_pressed.emit(_neck_id))
	_button.mouse_entered.connect(queue_redraw)
	_button.mouse_exited.connect(queue_redraw)
	add_child(_button)


## 다른 판을 펼 때 앞 판의 말을 지운다.
func start_over() -> void:
	_shown = []
	_neck = ""
	_neck_id = -1
	_neck_why = ""
	_neck_age = 0.0
	_rate = -1
	_say = Say.NOTHING
	_even_for = -1
	_pulse_line = ""
	_budget = []


func refresh(sim: FactorySim, paused: bool, pulse := {}, delta := 0.0) -> void:
	var truck := sim.truck
	_last = sim.records.back() if not sim.records.is_empty() else {}
	var seconds := -1
	# 이상한 집이 다 찼으면 이 차가 떠날 때 끝난다. 받을 것도 없다.
	var reward := "" if sim.is_overtime() and sim.weird_houses() >= sim.weird_limit() else Words.reward(sim, truck.index)
	var quota: int = truck.quota
	var loaded: int = truck.loaded
	if truck.state == &"loading" and truck.ticks_left >= 0:
		seconds = ceili(float(truck.ticks_left) / FactorySim.TICKS_PER_SEC)
	elif truck.state == &"away":
		seconds = ceili(float(truck.ticks_to_next) / FactorySim.TICKS_PER_SEC)
		quota = Words.quota(sim, truck.index + 1)
		loaded = 0
	var budget: Array[Array] = []
	if sim.is_overtime():
		if sim.anomalies_on():
			budget.append(["이상한 집", sim.weird_houses(), sim.weird_limit(), Kit.GAUGE])
		budget.append(["빈집", sim.empty_houses(), sim.empty_limit(), Kit.CREAM])
	var more := budget != _budget
	_budget = budget
	var now := [truck.state, truck.index, truck.quota - truck.loaded, seconds, paused, reward, loaded, quota]
	var changed := now != _shown or more
	_shown = now
	changed = _read_pulse(sim, pulse, delta) or changed
	var want := Vector2(WIDTH, SHORT_HEIGHT if truck.state == &"done" or truck.index == 0 and truck.state == &"loading" else TALL_HEIGHT + (BUDGET_HEIGHT if not budget.is_empty() else 0.0))
	if size != want:
		size = want
	_button.visible = _neck != "" and _neck_id >= 0 and size.y > SHORT_HEIGHT
	if changed:
		queue_redraw()


func _read_pulse(sim: FactorySim, pulse: Dictionary, delta: float) -> bool:
	var before := [_pulse_line, _say, _neck, _neck_id, _guess]
	var rate := _settle(sim.tick, pulse.get("per_minute", 0.0))
	var truck := sim.truck
	_guess = -1
	if truck.state == &"loading" and sim.tick - int(truck.since) >= GUESS_AFTER * FactorySim.TICKS_PER_SEC:
		_judge(sim, pulse.get("reach", -1))
	else:
		_say = Say.NOTHING
	if truck.state == &"done" or (rate == 0 and _say == Say.NOTHING and _pulse_line == ""):
		_pulse_line = ""
	else:
		_pulse_line = "분당 %d대" % rate
		match _say:
			Say.SHORT:
				_pulse_line += "  ·  이대로면 %d대" % _guess
				if sim.is_overtime() and sim.empty_houses() + int(truck.quota) - _guess >= sim.empty_limit():
					_pulse_line += " 싣고 끝나요"
			Say.TIGHT:
				_pulse_line += "  ·  이대로면 빠듯해요"
			Say.FINE:
				_pulse_line += "  ·  이대로면 다 실어요"
	_neck_age += delta
	var told: Dictionary = pulse.get("neck", {})
	# 빈 판별기와 물든 기계는 늘 말하고, 나머지는 모자라거나 빠듯할 때만 말한다.
	if not told.is_empty() and not String(told.why) in ["blank", "tainted"] and not _say in [Say.SHORT, Say.TIGHT]:
		told = {}
	if truck.state == &"done":
		told = {}
	var line := Words.neck(told, sim)
	var why := String(told.get("why", ""))
	# 빈 판별기를 가르쳤거나 물든 기계를 바꿨으면 기다리지 않고 말을 거둔다.
	if line != _neck and (_neck == "" or _neck_age >= NECK_HOLD or _neck_why in ["blank", "tainted"] and why != _neck_why):
		_neck = line
		_neck_why = why
		_neck_age = 0.0
	if line != "" and line == _neck:
		_neck_id = Words.neck_place(told, sim)
	return before != [_pulse_line, _say, _neck, _neck_id, _guess]


## 분당 대수를 고르게 펴서 보여 줄 숫자를 정한다.
func _settle(tick: int, per_minute: float) -> int:
	if _rate < 0 or tick < _rate_at or absf(per_minute - _rate_even) >= RATE_JUMP:
		_rate_even = per_minute
		_rate = roundi(per_minute)
	else:
		_rate_even = lerpf(_rate_even, per_minute, clampf(float(tick - _rate_at) / FactorySim.TICKS_PER_SEC / RATE_EVEN, 0.0, 1.0))
		if absf(_rate_even - _rate) >= RATE_STEP:
			_rate = roundi(_rate_even)
	_rate_at = tick
	return _rate


## 예상을 고르게 펴서 _guess와 _say를 정한다. 한 번 한 말은 그 반대쪽으로 넉넉히 넘어가야 바꾼다.
func _judge(sim: FactorySim, reach: int) -> void:
	var truck := sim.truck
	var quota: int = truck.quota
	if reach < 0:
		_say = Say.NOTHING
		return
	if _even_for != truck.index:
		_even_for = truck.index
		_even = reach
		_say = Say.NOTHING
	else:
		# 떠날 때가 가까우면 예상이 거의 맞으니 덜 편다.
		var over := minf(EVEN, maxf(truck.ticks_left / 80.0, 1.0))
		_even = lerpf(_even, reach, clampf(float(sim.tick - _even_at) / FactorySim.TICKS_PER_SEC / over, 0.0, 1.0))
	_even_at = sim.tick
	var spare := _even - quota
	match _say:
		Say.NOTHING:
			_say = Say.SHORT if spare <= -ENOUGH else Say.TIGHT if spare < ENOUGH else Say.FINE
		Say.SHORT:
			if spare >= 0.0:
				_say = Say.FINE if spare >= ENOUGH else Say.TIGHT
		Say.TIGHT:
			if absf(spare) >= ENOUGH:
				_say = Say.FINE if spare > 0.0 else Say.SHORT
		Say.FINE:
			if spare < 0.0:
				_say = Say.SHORT if spare <= -ENOUGH else Say.TIGHT
	if _say == Say.SHORT:
		_guess = clampi(roundi(_even), truck.loaded, quota - 1)


func _draw() -> void:
	Plate.draw_on(self, Rect2(Vector2.ZERO, size), Color(Kit.PLATE, Kit.CLEAR), Color(Kit.PLATE_LINE, .8))
	if _shown.is_empty():
		return
	var state: StringName = _shown[0]
	var index: int = _shown[1]
	var right := size.x - PAD
	var inside := right - PAD
	if state == &"done":
		Kit.write(self, "트럭이 모두 떠났어요", PAD, 24, Kit.SMALL, Kit.CREAM_SOFT)
		return
	# 첫 줄: 무슨 트럭이고 떠나면 무엇을 받는지
	if state == &"loading":
		Kit.write(self, "%d번 트럭" % (index + 1), PAD, 24, 17, Kit.CREAM, true)
		var gift: String = _shown[5]
		Kit.write(self, "보상: " + gift if gift != "" else "마지막 차예요", PAD, 24, 15, Kit.CREAM_SOFT, false, false, HORIZONTAL_ALIGNMENT_RIGHT, inside)
	else:
		var gone := "%d번 트럭이 떠났어요" % (index + 1)
		Kit.write(self, gone, PAD, 24, 17, Kit.CREAM, true)
		if not _last.is_empty():
			Kit.write(self, "%d대, %s" % [_last.loaded, Words.took(_last.ticks)], PAD, 24, 15, Kit.CREAM_SOFT, false, true, HORIZONTAL_ALIGNMENT_RIGHT, inside)
	# 둘째 줄: 큰 숫자 둘
	var y := 63.0
	var seconds: int = _shown[3]
	if state == &"loading":
		_number(PAD, y, str(_shown[2]), "대 남음", Kit.CREAM)
		if seconds < 0:
			Kit.write(self, "시간 제한 없음", PAD, y + 8, Kit.SMALL, Kit.CREAM_SOFT, false, false, HORIZONTAL_ALIGNMENT_RIGHT, inside)
		else:
			Kit.write(self, Words.clock(seconds), PAD, y, 42, Kit.ORANGE if seconds <= HURRY else Kit.CREAM, true, true, HORIZONTAL_ALIGNMENT_RIGHT, inside)
	else:
		_number(PAD, y, Words.clock(seconds), "뒤에 %d번 트럭" % (index + 2), Kit.CREAM)
		Kit.write(self, "%d대" % int(_shown[7]), PAD, y + 8, Kit.SMALL, Kit.CREAM_SOFT, false, true, HORIZONTAL_ALIGNMENT_RIGHT, inside)
	_windows(Rect2(PAD, 94, inside, 13), int(_shown[7]), int(_shown[6]))
	if size.y == SHORT_HEIGHT:
		return
	Kit.write(self, _pulse_line, PAD, 132, Kit.SMALL, Kit.ORANGE if _say == Say.SHORT else Kit.CREAM if _say == Say.TIGHT else Kit.CREAM_SOFT, false, true)
	if _neck != "":
		var hot := _button.is_hovered()
		var ink := Kit.CREAM if not hot else Color.WHITE
		var text_size := Kit.SMALL
		while text_size > 12 and Kit.width_of(_neck, text_size) > inside - 14:
			text_size -= 1
		var line := 157.0
		Kit.write(self, _neck, PAD, line, text_size, ink)
		if _neck_id >= 0:
			var x := PAD + Kit.width_of(_neck, text_size) + 9
			draw_polyline(PackedVector2Array([Vector2(x, line - 5), Vector2(x + 5, line), Vector2(x, line + 5)]), Kit.ORANGE, 2.0, true)
	elif _say == Say.FINE:
		Kit.write(self, "부족한 기계가 없어요", PAD, 157.0, Kit.SMALL, Kit.CREAM_SOFT)
	elif state == &"loading" and _say == Say.NOTHING:
		Kit.write(self, "몇 대 실릴지 계산 중이에요", PAD, 157.0, Kit.SMALL, Kit.CREAM_SOFT)
	if not _budget.is_empty():
		_draw_budget(Rect2(PAD, TALL_HEIGHT, inside, BUDGET_HEIGHT))


## 끝나는 수까지 얼마나 찼는지. 빈집은 이대로 떠나면 더 생길 만큼을 옅게 이어 그린다.
func _draw_budget(box: Rect2) -> void:
	draw_rect(Rect2(box.position, Vector2(box.size.x, 1)), Color(Kit.PLATE_LINE, .8))
	var between := 22.0
	var wide := (box.size.x - between * (_budget.size() - 1)) / _budget.size()
	for i in _budget.size():
		var count: int = _budget[i][1]
		var limit: int = _budget[i][2]
		var x := box.position.x + i * (wide + between)
		var y := box.position.y + 17.0
		var near := count >= limit * .8
		Kit.write(self, _budget[i][0], x, y, 15, Kit.CREAM_SOFT)
		Kit.write(self, "%d / %d" % [count, limit], x, y, 15, Kit.ORANGE if near else Kit.CREAM, true, true, HORIZONTAL_ALIGNMENT_RIGHT, wide)
		var bar := Rect2(x, y + 13, wide, 5)
		draw_rect(bar, Color(Kit.CREAM, .16))
		var soon := int(_shown[7]) - _guess if i == _budget.size() - 1 and _guess >= 0 else 0
		if soon > 0:
			draw_rect(Rect2(bar.position, Vector2(wide * minf(float(count + soon) / limit, 1.0), bar.size.y)), Color(Kit.ORANGE, .5))
		draw_rect(Rect2(bar.position, Vector2(wide * minf(float(count) / limit, 1.0), bar.size.y)), _budget[i][3])


func _number(x: float, y: float, number: String, unit: String, ink: Color) -> void:
	Kit.write(self, number, x, y, 42, ink, true, true)
	Kit.write(self, unit, x + Kit.width_of(number, 42, true, true) + 8, y + 8, Kit.SMALL, Kit.CREAM_SOFT)


## 창 quota개. 실은 만큼 켜지고, 여덟 개마다 한 층이다.
func _windows(box: Rect2, quota: int, lit: int) -> void:
	if quota <= 0:
		return
	var floors := ceili(quota / 8.0)
	var between := 5.0 if floors > 5 else 8.0
	var slim := 1.0 if floors > 5 else 2.0
	var pitch := (box.size.x - between * (floors - 1)) / (floors * 8.0)
	for i in quota:
		var x := box.position.x + i * pitch + (i / 8) * between
		var pane := Rect2(x, box.position.y, maxf(pitch - slim, 1.5), box.size.y)
		draw_rect(pane, Kit.CREAM if i < lit else Color(Kit.CREAM, .16))
	if _guess >= 0 and _guess < quota:
		var x := box.position.x + _guess * pitch + (_guess / 8) * between - slim * .5
		draw_colored_polygon(PackedVector2Array([Vector2(x - 4.5, box.end.y + 9), Vector2(x + 4.5, box.end.y + 9), Vector2(x, box.end.y + 2)]), Kit.ORANGE)
