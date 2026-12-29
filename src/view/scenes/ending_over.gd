extends "res://src/view/scenes/stage.gd"
## 야근 끝. 공장 불이 차례로 꺼지고, 카메라가 축대 위로 올라가 야근 트럭이 채운 동쪽 단지를 보여 준다.
## 이상한 집이 많아서 끝났으면(haunted) 불이 다 나간 뒤에도 저 혼자 도는 물든 기계를 먼저 본다.
## 끝난 뒤에는 그 단지가 결과 글자 뒤에 남는다.
##
## 물든 기계만 움직이게 하려고 판을 하나 베껴 그 판의 기계만 돌린다. 진짜 계산은 만지지 않는다.

const Sim := preload("res://src/sim/factory_sim.gd")

const LENGTH := 7.0                               ## 반장 말(audio_director.gd의 _end_overtime)이 끝나는 때보다 길다
const HAUNTED := 10.4                             ## 물든 기계를 보고 가는 판
const OUT: Array[float] = [0.45, 0.95, 1.45]      ## 공장 불이 꺼지는 세 번
const KEEP := 0.07                                ## 창밖 빛만 남은 밝기
const REACH := 2.2                                ## 기계 앞에 닿는 때
const RISE := 4.0                                 ## 거기서 다시 올라가는 때

var haunted := false

var _again: Sim                      # 불이 나간 뒤에도 물든 기계가 도는 판
var _awake: Array[Sim.Building] = []
var _owed := 0.0
var _near: Rig
var _to_machine: Array[Rig] = []
var _to_town: Array[Rig] = []


static func length_of(p_haunted: bool) -> float:
	return HAUNTED if p_haunted else LENGTH


func start(p_view: FactoryView, arg: Variant = null) -> void:
	super(p_view, arg)
	var home := view.home_rig()
	var over := Rig.make(Vector3(29.0, 4.4, -1.5), -0.45, 0.36, 37.0)
	_to_town = [home, over, _town(0.0)]
	if not haunted:
		return
	_wake_tainted()
	var one := _nearest_awake()
	if one == null:  # 물든 기계를 다 치운 판
		haunted = false
		return
	var at := Vector3(one.cell.x + one.size.x * 0.5, 0.85, one.cell.y + one.size.y * 0.5)
	_near = Rig.make(at, -0.42, 0.40, 6.6)
	_to_machine = [home, _near]
	_to_town = [_creep(1.0), over, _town(0.0)]


func advance(delta: float) -> void:
	super(delta)
	var level := 1.0
	for at in OUT:
		if time > at:
			level -= (1.0 - KEEP) / OUT.size()
	view.set_lights(maxf(level, KEEP))
	view.room.animate(view.sim, delta)
	_run(delta)
	view.things.render(0.0, view.sim.tick / 20.0 + time, 0.0, delta)
	view.aim_rig(_where())
	if time >= length_of(haunted):
		end()


func skip() -> void:
	time = maxf(time, length_of(haunted))
	super()


# ---------------------------------------------------------------- 카메라

func _where() -> Rig:
	var end_at := length_of(haunted)
	if time >= end_at:
		return _town(time - end_at)
	if not haunted:
		return glide(_to_town, smoothstep(0.7, end_at + 0.2, time))
	if time < REACH:
		return glide(_to_machine, smoothstep(0.15, REACH, time))
	if time < RISE:
		return _creep((time - REACH) / (RISE - REACH))
	return glide(_to_town, smoothstep(RISE - 0.1, end_at + 0.2, time))


## 기계 앞에서 조금씩 다가간다.
func _creep(t: float) -> Rig:
	return Rig.make(_near.at, _near.yaw + 0.05 * t, _near.pitch - 0.02 * t, _near.far - 0.55 * t)


## 글자는 왼쪽에 놓이니 야근 트럭이 채운 단지를 오른쪽에 둔다. 왼쪽 아래에 불 꺼진 공장이 걸린다.
func _town(t: float) -> Rig:
	return Rig.make(Vector3(43.0, 6.4, -7.0), deg_to_rad(-39.0 + 2.5 * sin(t * 0.05)), deg_to_rad(10.0), 50.0 - 3.0 * smoothstep(0.0, 40.0, t))


# ---------------------------------------------------------------- 물든 기계

func _wake_tainted() -> void:
	_again = Sim.new(view.sim._balance, 1994, view.sim.anomalies_on())
	if not _again.from_dict(view.sim.to_dict()):
		_again = null
		return
	view.things.sim = _again
	for b: Sim.Building in _again.buildings.values():
		if b.taint >= 3 and b.duration > 0:
			b.out_item = null  # 내보낼 데가 막혀 서 있던 것도 다시 돈다
			_awake.append(b)


## 야근을 시작할 때 놓이는 구석에서 가장 가까운 것
func _nearest_awake() -> Sim.Building:
	var best: Sim.Building = null
	for b in _awake:
		if best == null or b.cell.distance_squared_to(Vector2i(18, 0)) < best.cell.distance_squared_to(Vector2i(18, 0)):
			best = b
	return best


func _run(delta: float) -> void:
	if _awake.is_empty():
		return
	_owed += delta * Sim.TICKS_PER_SEC
	while _owed >= 1.0:
		_owed -= 1.0
		for b in _awake:
			b.progress = (b.progress + 1) % b.duration
