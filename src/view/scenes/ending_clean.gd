extends "res://src/view/scenes/stage.gd"
## 정상 납품. 공장 불이 차례로 꺼지고, 앞마당을 가로질러 퇴근해서, 12층 복도를 걸어 우리 집 벨을 누른다.
## 벨이 울리는 시각(bell_at)은 소리와 같아야 해서 ending_stage가 정해 준다. 끝난 뒤에는 결과 글자 뒤로 불이 다 켜진 단지를 보여 준다.

const Kit := preload("res://src/view/mesh_kit.gd")
const Look := preload("res://src/view/look.gd")
const Shell := preload("res://src/view/shell.gd")
const Tower := preload("res://src/view/tower.gd")
const Corridor := preload("res://src/view/scenes/corridor.gd")

const LENGTH := 11.4
const OUT: Array[float] = [0.45, 0.95, 1.45]     ## 공장 불이 꺼지는 세 번
const KEEP := 0.07                               ## 창밖 빛만 남은 밝기
const CUT := 3.45                                ## 복도로 넘어가는 때
const STOP := 6.45                               ## 우리 집 앞에 서는 때

var bell_at := 6.8
var empty_home := false                          ## 모자란 납품. 우리 집에도 인터폰이 안 왔다

var _home: Rig
var _path: Array[Rig] = []
var _hall: Corridor
var _walker: Node3D
var _legs: Array[Node3D] = []
var _inside := false


func start(p_view: FactoryView, arg: Variant = null) -> void:
	super(p_view, arg)
	_home = view.home_rig()
	_hall = Corridor.new()
	_hall.visible = false
	add_child(_hall)
	if empty_home:
		_hall.move_out()
	_build_walker()
	var door := _entrance()
	var window := Tower.place_of(Corridor.HOUSE) + Vector3(0, 0.28, 0)
	_path = [_home, Rig.make(door + Vector3(0.45, 0.42, 0.3), 0.20, 0.17, 5.2), Rig.make(door + Vector3(0.1, 0.9, 0.2), 0.27, 0.10, 5.0), Rig.make(window + Vector3(0.1, 0, 0), 0.34, -0.05, 4.6)]


func advance(delta: float) -> void:
	super(delta)
	if _done:
		_after(delta)
		return
	var level := 1.0
	for at in OUT:
		if time > at:
			level -= (1.0 - KEEP) / OUT.size()
	view.set_lights(maxf(level, KEEP))
	view.room.animate(view.sim, delta)
	view.things.render(0.0, view.sim.tick / 20.0, 0.0, delta)
	if time < CUT:
		_leave(delta)
	else:
		_walk()
	if time >= LENGTH:
		_go_outside()
		end()


func skip() -> void:
	if not _done:
		_go_outside()
		time = LENGTH + 2.0
	super()


# ---------------------------------------------------------------- 퇴근길

func _entrance() -> Vector3:
	var x := Tower.LEFT + Tower.PAIR_W + Tower.HOUSE_W + Tower.STAIR_W * 0.5
	return Tower.xf(0) * Vector3(x, Shell.GROUND + 0.05, Tower.FRONT + 0.7)


func _leave(delta: float) -> void:
	view.aim_rig(glide(_path, smoothstep(0.55, CUT + 0.25, time)))
	curtain(smoothstep(CUT - 0.30, CUT - 0.02, time))
	# 앞마당을 걸어 현관으로 들어간다
	var door := _entrance()
	var from := door + Vector3(2.3, 0, 0.46)
	var turn := door + Vector3(0.22, 0, 0.46)
	var t := clampf((time - 0.5) / 2.2, 0.0, 1.0)
	var before := _walker.position
	_walker.position = from.lerp(turn, t / 0.80) if t < 0.80 else turn.lerp(door + Vector3(0, 0, -0.25), (t - 0.80) / 0.20)
	var way := _walker.position - before
	if way.length() > 0.0005 and delta > 0.0:
		_walker.rotation.y = lerp_angle(_walker.rotation.y, atan2(way.x, way.z), 1.0 - exp(-delta * 12.0))
	for i in 2:
		_legs[i].rotation.x = 0.55 * sin(time * 10.5 + i * PI) * (1.0 if t < 1.0 else 0.0)
	_walker.visible = t < 0.99


## 도시락 가방을 든 작업복 차림. 모형은 미터로 짓고 동과 같은 축척으로 줄인다.
func _build_walker() -> void:
	_walker = Node3D.new()
	_walker.scale = Vector3.ONE * Corridor.S * 1.12
	_walker.position = _entrance() + Vector3(2.3, 0, 0.46)
	_walker.rotation.y = -PI * 0.5
	add_child(_walker)
	var k := Kit.new()
	k.move(Vector3(0, 1.12, 0)).paint(Color("56707c"), Kit.SOFT).box(Vector3(0.44, 0.62, 0.27), 0.11, 3)
	for x: float in [-0.27, 0.27]:
		k.move(Vector3(x, 1.10, 0.0), Vector3(0, 0, x * 18.0)).box(Vector3(0.12, 0.60, 0.15), 0.055, 3)
	k.move(Vector3(0, 1.44, 0)).paint(Color("c99b78"), Kit.SOFT).rod(0.055, 0.10, 0.0, 12)
	k.paint(Color("c99b78"), Kit.SOFT).bead(Vector3(0, 1.60, 0.0), 0.115)
	k.move(Vector3(0, 1.63, -0.005)).paint(Color("2e3336"), Kit.SOFT).lathe([Vector2(0.128, -0.02), Vector2(0.126, 0.05), Vector2(0.09, 0.105), Vector2(0, 0.12)], 18, 60.0)
	k.move(Vector3(0, 1.625, 0.13)).box(Vector3(0.17, 0.018, 0.12), 0.008, 2)
	k.move(Vector3(0.33, 0.70, 0.02)).paint(Color("7a3f34"), Kit.SOFT).box(Vector3(0.11, 0.21, 0.27), 0.03, 2)
	_piece(_walker, k)
	for x: float in [-0.105, 0.105]:
		var leg := Kit.new()
		leg.move(Vector3(0, -0.40, 0)).paint(Color("39434a"), Kit.SOFT).box(Vector3(0.17, 0.84, 0.19), 0.06, 3)
		leg.move(Vector3(0, -0.80, 0.05)).paint(Look.CHAR, Kit.RUBBER).box(Vector3(0.13, 0.10, 0.29), 0.04, 3)
		var node := Node3D.new()
		node.position = Vector3(x, 0.86, 0)
		_walker.add_child(node)
		_piece(node, leg)
		_legs.append(node)


func _piece(parent: Node3D, k: Kit) -> void:
	var node := Shell.add_mesh(parent, k, Look.new_surface(0.0, 0.4, 1.0), false)
	node.layers = 2  # 땅 위의 밤빛과 가로등만 받는다


# ---------------------------------------------------------------- 복도

func _walk() -> void:
	if not _inside:
		_inside = true
		_hall.visible = true
		_walker.visible = false
		_hall.camera.make_current()
		view.things.visible = false
		view.lighting.key.visible = false
	_hall.animate(time)
	curtain(maxf(1.0 - smoothstep(CUT, CUT + 0.55, time), smoothstep(LENGTH - 0.75, LENGTH - 0.08, time)))
	# 일정하게 걷다가 문 앞에서 선다
	var s := clampf((time - CUT + 0.25) / (STOP - CUT + 0.25), 0.0, 1.0)
	var gone := 1.0 - pow(1.0 - s, 1.7)
	var x := lerpf(-8.1, -1.20, gone)
	var stride := (1.0 - smoothstep(0.62, 1.0, s))
	var beat := gone * 6.9 / 0.72 * PI
	var turn := smoothstep(0.50, 1.0, s)
	var eye := Vector3(x, 1.56 + 0.020 * absf(sin(beat)) * stride, lerpf(0.86, 1.20, smoothstep(0.55, 1.0, s)) + 0.018 * sin(beat) * stride)
	var ahead := Vector3(x + 5.0, 1.36, 0.70)
	var door := Vector3(-0.06, 1.37, 0.0)
	# 벨을 누를 때 조금 다가서고, 안에서 말하면 창 쪽을 본다
	var lean := smoothstep(bell_at - 0.55, bell_at + 0.1, time)
	eye += Vector3(0.10, -0.02, -0.13) * lean
	var glance := smoothstep(bell_at + 1.0, bell_at + 2.4, time) * (1.0 - smoothstep(bell_at + 2.7, bell_at + 3.8, time))
	if empty_home:  # 벨이 안 울린다. 한 번 더 눌러 보고 불 꺼진 부엌 창을 본다
		glance = smoothstep(bell_at + 2.3, bell_at + 3.4, time)
	door += Vector3(0.34, 0.03, 0) * glance
	eye += Vector3(0.05, 0, -0.05) * smoothstep(bell_at + 1.0, LENGTH, time)
	_hall.look(eye, ahead.lerp(door, turn), 0.006 * sin(beat) * stride)
	var press := _push(bell_at)
	if empty_home:
		_hall.ring(maxf(press, _push(bell_at + 1.3)), 0.0)
		return
	_hall.ring(press, smoothstep(bell_at, bell_at + 0.06, time))
	# "누구세요?" 하고 부엌 창을 지나 현관으로 온다
	var come := smoothstep(bell_at + 1.2, bell_at + 3.2, time)
	_hall.shade(lerpf(1.12, -0.16, come), lerpf(0.45, 1.0, come), 1.0)
	_hall.peep(1.0 - smoothstep(bell_at + 3.35, bell_at + 3.5, time))


## 단추가 눌린 정도. at은 다 눌린 때
func _push(at: float) -> float:
	return smoothstep(at - 0.10, at, time) * (1.0 - smoothstep(at + 0.26, at + 0.44, time))


# ---------------------------------------------------------------- 결과 글자 뒤

func _go_outside() -> void:
	curtain(1.0)
	_hall.visible = false
	_walker.visible = false
	view.set_lights(KEEP)
	view.things.visible = true
	view.lighting.key.visible = true
	view.camera.make_current()
	view.aim_rig(_night(0.0))
	view.room.clear_for(view.camera.position, 0.0)


## 글자는 왼쪽에 놓이니 단지를 오른쪽에 둔다.
func _night(t: float) -> Rig:
	return Rig.make(Vector3(4.6, 7.2, -3.0), deg_to_rad(-20.0 + 3.0 * sin(t * 0.045)), deg_to_rad(5.0), 34.0 - 3.0 * smoothstep(0.0, 40.0, t))


func _after(delta: float) -> void:
	var t := time - LENGTH
	view.room.animate(view.sim, delta)
	view.aim_rig(_night(t))
	curtain(1.0 - smoothstep(0.1, 1.6, t))
