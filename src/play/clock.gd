extends RefCounted
## 공장 시계. 멈춤, 빠르기, 물들 때 잠깐 멈추기를 한곳에서 셈한다. 계산은 늘 한 틱씩만 간다.

const TICK := 1.0 / FactorySim.TICKS_PER_SEC
## 화면 한 장에 몰아서 가는 가장 많은 틱(1배 기준). 느린 컴퓨터에서 밀린 시간은 버린다
const MAX_STEPS := 8
const SPEEDS: Array[float] = [1.0, 2.0, 3.0]
## 카메라가 다가가 물드는 것을 끝까지 보고 돌아오는 시간. 아무 단추나 누르면 바로 돌아온다
const FREEZE_SECONDS := 2.4

var paused := false
var speed := 1.0
var freeze := 0.0        ## 남은 물듦 멈춤(초)
var frozen_once := false
var slowed_once := false ## 처음 물들 때 1배로 돌렸는지
var _time := 0.0


## 화면 한 장이 흘렀다. stopped면 시계는 그대로다.
func feed(delta: float, stopped: bool) -> void:
	if freeze > 0.0:
		freeze -= delta
	elif not stopped:
		_time += minf(delta * speed, MAX_STEPS * TICK * maxf(speed, 1.0))


## 한 틱을 가도 되면 true. 부른 쪽은 그때마다 sim.step()을 한 번 한다.
func take() -> bool:
	if _time < TICK or freeze > 0.0:
		return false
	_time -= TICK
	return true


## 지난 틱에서 다음 틱까지 0~1
func alpha() -> float:
	return clampf(_time / TICK, 0.0, 1.0)


## 1, 2, 3배를 돈다.
func next_speed() -> float:
	speed = SPEEDS[(SPEEDS.find(speed) + 1) % SPEEDS.size()]
	return speed


## 1배로 돌린다. 빨랐으면 true. 이 장에 남은 몫도 버려서 바로 느려진다.
func slow_down() -> bool:
	if speed <= 1.0:
		return false
	speed = 1.0
	_time = minf(_time, TICK * .99)
	return true


## 물들 때 한 판에 한 번 멈춘다. 멈췄으면 true
func freeze_once() -> bool:
	if frozen_once:
		return false
	frozen_once = true
	freeze = FREEZE_SECONDS
	return true
