extends "res://src/view/scenes/stage.gd"
## 한 동이 다 찼을 때. 카메라가 공장에서 배관을 따라 올라가며 마지막 층들이 켜지는 것을 보고, 불이 다 켜진 동을 한 번 바라본 뒤 하던 자리로 돌아온다.
## arg는 block_done 이벤트 {block, weird, empty}. 이상한 집이 있으면 끝에 그쪽으로 조금 다가간다.
##
## 카메라는 view.rig.visit()으로만 움직인다. 그래서 공장은 계속 돌고, 아무 단추나 누르면(view.skip_focus) 바로 돌아온다.

const Sim := preload("res://src/sim/factory_sim.gd")
const Tower := preload("res://src/view/tower.gd")
const Shell := preload("res://src/view/shell.gd")

const WAIT := 1.35              ## 트럭이 나가는 것을 보고 올라간다. 첫 창은 떠난 뒤 1.4초에 켜진다
const SECONDS := 4.4            ## 앞뒤 0.55초는 갔다가 오는 데 쓴다. 온전히 보는 시간은 4초쯤이다

var _path: Array[Rig] = []
var _eye := Rig.new()            # visit이 매 장 읽는 카메라. 이것을 고치면 길을 따라간다
var _going := false
var busy := false                ## 사람이 무엇을 끌고 있다. 그동안은 올라가지 않고 기다린다


func start(p_view: FactoryView, arg: Variant = null) -> void:
	super(p_view, arg)
	var e: Dictionary = arg if arg is Dictionary else {}
	var block: int = clampi(int(e.get("block", 0)), 0, Tower.PLACES.size() - 1)
	var frame := Tower.xf(block)
	var yaw := deg_to_rad(Tower.YAWS[block])
	var foot := frame * Vector3(10.0, Tower.FOOT, Tower.FRONT)
	var top := frame * Vector3(10.0, Tower.TOP, Tower.FRONT)
	# 공장 뒷벽에서 시작해 켜지는 층을 따라 오르고, 물러나 동 전체를 본다
	var side := 0.34 if block != 1 else -0.34
	var last := Rig.make(foot.lerp(top, 0.50) + Vector3(0, 0.25, 0), yaw + side * 0.62, 0.035, 17.5)
	var odd := _odd_home(block) if int(e.get("weird", 0)) > 0 else Vector3.INF
	var close := last.copy()
	close.far = 16.4
	if odd.is_finite():
		close = Rig.make(last.at.lerp(odd, 0.62), yaw + side * 0.35, 0.02, 10.5)
	_path = [
		Rig.make(Vector3(foot.x, 1.9, -0.6), yaw + side * 0.15, 0.30, 10.5),
		Rig.make(foot.lerp(top, 0.48), yaw + side * 0.45, 0.06, 11.0),
		Rig.make(foot.lerp(top, 0.76), yaw + side * 0.62, -0.02, 13.0),
		last, close]
	_follow(0.0)


func advance(delta: float) -> void:
	super(delta)
	if _done:
		return
	if not _going:
		if time < WAIT:
			return
		if busy:
			time = WAIT
			return
		_going = true
		_follow(0.0)
		view.rig.visit(_eye, SECONDS)
	elif not view.rig.is_visiting() or view.rig._visit.rig != _eye:
		end()  # 다 봤거나, 넘겼거나, 다른 것을 비추러 갔다.
		return
	_follow((time - WAIT) / SECONDS)


func skip() -> void:
	if _going and not _done and view.rig.is_visiting():
		view.rig.leave()
	end()


func _follow(t: float) -> void:
	var r := glide(_path, smoothstep(-0.10, 0.94, t))
	_eye.at = r.at
	_eye.yaw = r.yaw
	_eye.pitch = r.pitch
	_eye.far = r.far


## 그 동에서 카메라가 다가갈 이상한 집. 위쪽 가운데에 가까운 것을 고른다.
func _odd_home(block: int) -> Vector3:
	var best := Vector3.INF
	var least := INF
	for i in Tower.HOMES:
		var house := block * Tower.HOMES + i
		if house >= view.sim.houses.size() or view.sim.houses[house] != Sim.HOUSE_WEIRD:
			continue
		var off := absf(i % Tower.HOUSES_PER_FLOOR - 3.5) * 0.8 + absf(i / Tower.HOUSES_PER_FLOOR - 9.0)
		if off < least:
			least = off
			best = Tower.place_of(house) + Vector3(0, 0.27, 0)
	return best
