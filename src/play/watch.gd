extends RefCounted
## 공장을 지켜본다. 1초마다 맥박을 재고, 화면과 소리가 같이 쓸 놀이 이벤트를 만든다.
##
## 만드는 이벤트: short_forecast {index, forecast, quota, neck}, idle {seconds}

const Pulse := preload("res://src/sim/pulse.gd")
## 이 비율(%)보다 덜 실릴 것 같으면 미리 말한다
const SHORT := 85
const IDLE := 40.0

var sim: FactorySim
var pulse: Pulse
var _warned := -1
var _idle := 0.0
var _events: Array[Dictionary] = []


func setup(of: FactorySim) -> void:
	sim = of
	pulse = Pulse.new(sim)
	_warned = -1
	_idle = 0.0
	_events.clear()


## 한 틱 뒤에 부른다.
func after_tick() -> void:
	if sim.tick % FactorySim.TICKS_PER_SEC != 0:
		return
	pulse.sample()
	var t := sim.truck
	if t.state != &"loading" or t.ticks_left < 0 or _warned == t.index or not pulse.is_sure():
		return
	if t.ticks_left > sim.tick - int(t.since):  # 아직 절반이 안 지났다
		return
	var guess := pulse.forecast()
	if guess * 100 < int(t.quota) * SHORT:
		_warned = t.index
		_events.append({"type": &"short_forecast", "index": t.index, "forecast": guess, "quota": t.quota, "neck": pulse.neck()})


## 화면 한 장이 흘렀다. 멈춘 동안은 부르지 않는다.
func advance(delta: float) -> void:
	var before := int(_idle / IDLE)
	_idle += delta
	if int(_idle / IDLE) > before:
		_events.append({"type": &"idle", "seconds": roundi(_idle)})


## 사람이 무엇이든 눌렀다.
func touched() -> void:
	_idle = 0.0


## 마지막으로 누른 뒤 흐른 시간(초). 멈춘 동안은 안 흐른다.
func quiet() -> float:
	return _idle


func take_events() -> Array[Dictionary]:
	var out := _events
	_events = []
	return out


## 글자판에 넘길 지금 맥박 {per_minute, forecast(-1은 제한 없음), reach(트럭이 차도 안 떠난다고 칠 때), neck}. 덜 지켜봤으면 0과 -1이라 아무 말도 안 뜬다.
func read() -> Dictionary:
	if not pulse.is_sure():
		return {"per_minute": 0.0, "forecast": -1, "reach": -1, "neck": pulse.neck()}
	return {"per_minute": pulse.per_minute(), "forecast": pulse.forecast(), "reach": pulse.reach(), "neck": pulse.neck()}


func to_dict() -> Dictionary:
	return {"warned": _warned}


func from_dict(d: Dictionary) -> void:
	_warned = d.get("warned", -1)
