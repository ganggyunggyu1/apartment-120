extends "res://src/view/scenes/stage.gd"
## 처음 화면 뒤의 장면. 밤의 신도시와 그 밑에서 도는 공장을 멀리서 본다. 끝나지 않는다.
## 카메라가 아주 천천히 돌고, 101동 창이 하나씩 켜지고, 비행기가 지나간다. 글자가 놓이는 왼쪽은 안전 영역을 따라 비운다.
##
## 뒤에서 도는 공장은 make_sim()과 make_hands()로 만든다. 5번 트럭 무렵까지 지어 둔 판(title_factory.json)이라 켜자마자 공장이 꽉 차 있다.

const Sim := preload("res://src/sim/factory_sim.gd")
const Scenario := preload("res://src/sim/scenario.gd")
const Tower := preload("res://src/view/tower.gd")
const Kit := preload("res://src/view/mesh_kit.gd")

## 이상 현상 없이 돌린 night_good의 가운데 토막. tools/final_shots.gd의 make_title이 다시 만든다
const FACTORY := "res://src/view/scenes/title_factory.json"
const HANDS := "res://tools/scenarios/night_good.json"

const SWAY := 150.0             ## 카메라가 한 번 갔다 오는 시간(초)
const OPEN := 1.6               ## 어둠이 걷히는 시간
const LIT := 84                 ## 처음부터 불이 켜져 있는 집
const ODD := 17                 ## 이만큼에 한 집은 켜지는 듯하다가 꺼지고 누가 창가에 선다
const PLANE_EVERY := 47.0

var _town: Sim                  # 창에 불을 켜는 데만 쓰는 판. 계산은 돌리지 않는다
var _lit := LIT                # 켜 두었거나 켜라고 부른 집 수
var _plane: Node3D
var _strobe: Array[MeshInstance3D] = []


## 뒤에서 도는 판. 저장한 것을 못 읽으면(숫자가 바뀐 뒤) 처음부터 조금 돌린다.
static func make_sim() -> FactorySim:
	var sim: FactorySim = Scenario.load_state(FACTORY) if FileAccess.file_exists(FACTORY) else null
	if sim == null:
		sim = FactorySim.new(Scenario.load_balance(), 1994, false)
		var played := Scenario.load_file(HANDS)
		while played != null and sim.tick < 2400:
			played.pump(sim)
			sim.step()
	sim.take_events()
	return sim


## 그 판의 남은 손놀림. 지금 틱 앞의 것은 건너뛴다.
static func make_hands(sim: FactorySim) -> SimScenario:
	var hands: SimScenario = Scenario.load_file(HANDS)
	while hands != null and not hands.is_done() and int(hands.commands[hands.cursor]["tick"]) < sim.tick:
		hands.cursor += 1
	return hands


func start(p_view: FactoryView, arg: Variant = null) -> void:
	super(p_view, arg)
	_town = Sim.new(Scenario.load_balance(), 1994, false)
	for i in _town.houses.size():
		_town.houses[i] = Sim.HOUSE_WEIRD if i % ODD == ODD - 6 else Sim.HOUSE_OK
	_town.truck.state = &"away"
	_lit = maxi(LIT, Tower.delivered(view.sim))
	_show_lit()
	_build_plane()
	view.aim_rig(_rig(0.0))
	view.room.clear_for(view.camera.position, 0.0)
	curtain(1.0)


func advance(delta: float) -> void:
	super(delta)
	view.aim_rig(_rig(time))
	curtain(1.0 - smoothstep(0.0, OPEN, time))
	# 앞의 것이 켜지고 나서 다음 집을 부른다. 한 집에 2초쯤 걸린다.
	var shown := view.room.revealed()
	if shown >= _lit and time > OPEN and fposmod(time, 1.1) < delta:
		_lit = mini(shown + 1, _town.houses.size())
	var left := _lit
	for t in view.room.towers:
		t.animate(_town, left, 0.0)
		if t.revealed() < Tower.HOMES:
			break
	_fly()


## 미리 켜 둔 집까지는 깜빡임 없이 켠다.
func _show_lit() -> void:
	var houses := _town.houses.duplicate()
	for i in range(_lit, houses.size()):
		_town.houses[i] = 0
	for t in view.room.towers:
		t.setup(_town)
	_town.houses = houses


## 공장과 101동이 글자 오른쪽에 함께 들어오는 자리. 좌우로 조금, 위아래로 아주 조금 움직인다.
func _rig(t: float) -> Rig:
	var turn := TAU * t / SWAY
	return Rig.make(
		Vector3(11.3 + 0.5 * sin(turn), 5.2, 0.2), deg_to_rad(-30.0 - 5.0 * sin(turn)), deg_to_rad(13.6 + 1.6 * sin(turn * 0.63 + 0.9)),
		42.0 - 2.4 * sin(turn * 0.5) + 5.0 * (1.0 - smoothstep(0.0, 9.0, t)))


# ---------------------------------------------------------------- 비행기

func _build_plane() -> void:
	_plane = Node3D.new()
	add_child(_plane)
	for spot: Array in [[Vector3(-1.5, 0, 0), Color(1.0, 0.16, 0.10)], [Vector3(1.5, 0, 0), Color(0.75, 0.95, 1.0)], [Vector3(0, -0.15, 0.4), Color(1.0, 0.95, 0.85)]]:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.disable_fog = true
		m.albedo_color = (spot[1] as Color) * 3.0
		var node := MeshInstance3D.new()
		node.mesh = Kit.new().bead(Vector3.ZERO, 0.26).build(m)
		node.position = spot[0]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_plane.add_child(node)
		_strobe.append(node)
	_plane.visible = false


func _fly() -> void:
	var t := fposmod(time + PLANE_EVERY - 6.0, PLANE_EVERY)
	_plane.visible = t < 34.0
	if not _plane.visible:
		return
	_plane.position = Vector3(-10.0 + t * 4.6, 44.0 + t * 0.16, -190.0 + t * 0.5)
	_strobe[0].visible = fposmod(t, 1.3) < 0.75
	_strobe[2].visible = fposmod(t, 1.3) > 1.16
