extends RefCounted
## 물건 하나를 원료부터 창의 불까지 따라간다. 기계에 들어가면 그 재료로 만든 것으로 갈아타고,
## 실리면 트럭 옆에서 떠날 때까지 기다렸다가, 그 집 창에 불이 켜질 때 창을 비춘다.
## 손으로 화면을 옮기면 카메라가 먼저 놓고(CameraRig.stop_follow), 여기서도 그만둔다.

enum Stage { OFF, ITEM, MACHINE, TRUCK, HOME }

const Rig := CameraRig.Rig
## 창을 비추는 시간과 그 거리(칸)
const HOME_SECONDS := 5.0
const HOME_FAR := 8.5
## 야근의 집은 이웃 단지라 동 하나가 다 보이게 멀리서 본다. 앞 동 지붕 너머로 내려다봐야 뒤의 동이 안 가린다
const OVER_FAR := 18.0
const OVER_YAW := -.62
const OVER_PITCH := .45
## 이만큼의 집이 남았을 때 창으로 간다. 카메라가 닿을 즈음 불이 켜진다
const EARLY := 5
## 불이 켜지기를 이보다 오래 기다리지는 않는다(초)
const LONGEST := 12.0

var view: FactoryView
var item := -1            ## 따라가는 물건 번호. 실린 뒤에는 -1
var house := -1           ## 실린 집
var stage := Stage.OFF
## 따라가다 끝난 까닭. Main이 한 번 읽어 알린다
var said := ""
var _machine := -1        # 들어가 있는 기계 번호
var _truck := 0           # 실린 트럭의 차례
var _waited := 0.0
## 손이 무언가를 끌거나 누르고 있는지. 그동안은 창밖을 비추러 가지 않는다. 카메라가 움직이면 엉뚱한 칸에 놓인다
var busy := false


func start(p_view: FactoryView, id: int) -> void:
	view = p_view
	item = id
	house = -1
	stage = Stage.ITEM
	said = ""
	view.follow_item(id)


func stop() -> void:
	if stage != Stage.OFF and stage != Stage.HOME and is_instance_valid(view):
		view.unfollow()
	item = -1
	house = -1
	stage = Stage.OFF


func is_on() -> bool:
	return stage != Stage.OFF


## 매 장. 놓친 것이 없는지 보고, 트럭이 떠난 뒤에는 그 집에 불이 켜질 때를 기다린다.
func advance(delta: float) -> void:
	if stage == Stage.OFF:
		return
	if stage == Stage.HOME:
		if not view.is_focusing():
			stop()
		return
	if not view.is_following():  # 손으로 옮겼다.
		stop()
		return
	var sim := view.sim
	match stage:
		Stage.ITEM:
			if not sim.items.has(item) and not _is_waiting_outside(sim):
				_lose("따라가던 물건이 없어졌어요" if sim.hand == null or sim.hand.id != item else "")
		Stage.MACHINE:
			if not sim.buildings.has(_machine):
				_lose("따라가던 물건이 없어졌어요")
		Stage.TRUCK:
			if sim.truck.state == &"loading" and sim.truck.index == _truck:
				return
			_waited += delta
			if not busy and (view.room.is_home_lit(house, EARLY) or _waited > LONGEST):
				_go_home()


func on_events(events: Array[Dictionary]) -> void:
	for e in events:
		if stage != Stage.ITEM and stage != Stage.MACHINE:
			return
		match e.type:
			&"consumed":
				if e.item_id == item:
					stage = Stage.MACHINE
					_machine = e.id
					view.rig.follow(_machine_place)
			&"made":
				if (e.from_ids as Array).has(item):
					item = e.item_id
					stage = Stage.ITEM
					view.follow_item(item)
			&"trashed":
				if e.item_id == item:
					_lose("폐기구에 들어갔어요")
			&"gave_back":
				if e.item_id == item:
					_lose("뒷문 상자에 담겼어요")
			&"swallowed":
				if e.item_id == item:
					_lose("조립기로 되돌아가 버렸어요")
			&"shipped":
				if e.item_id == item:
					if not e.counted:
						_lose("")
						return
					house = e.house
					item = -1
					stage = Stage.TRUCK
					_truck = view.sim.truck.index
					_waited = 0.0
					view.rig.follow(func() -> Vector3: return view.room.truck.position)


func _lose(why: String) -> void:
	said = why
	stop()


func _machine_place() -> Vector3:
	var b: FactorySim.Building = view.sim.buildings.get(_machine)
	return Vector3(b.cell.x + b.size.x * .5, 0, b.cell.y + b.size.y * .5) if b != null else Vector3(INF, INF, INF)


## 다 만들었는데 앞이 막혀 기계에 걸쳐 있는지
func _is_waiting_outside(sim: FactorySim) -> bool:
	return sim.buildings.values().any(func(b: FactorySim.Building) -> bool: return b.out_item != null and b.out_item.id == item)


func _go_home() -> void:
	var nth := _truck - view.sim.night_trucks()
	var at := view.room.home_place(house, nth)
	view.unfollow()
	view.rig.visit(Rig.make(at, .30, .10, HOME_FAR) if nth < 0 else Rig.make(at, OVER_YAW, OVER_PITCH, OVER_FAR), HOME_SECONDS)
	stage = Stage.HOME
