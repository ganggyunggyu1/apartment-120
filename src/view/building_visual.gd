extends Node3D
## 바닥에 놓인 기계나 장치 하나. 계산의 Building을 읽어 움직임만 만든다. 벨트는 belt_layer가 그린다.

const Look := preload("res://src/view/look.gd")
const Models := preload("res://src/view/machine_models.gd")
const Items := preload("res://src/view/item_models.gd")
const Fx := preload("res://src/view/fx.gd")
const Sim := preload("res://src/sim/factory_sim.gd")

## 물든 기계가 박자보다 늦는 시간(초). 소리와 같다.
const LATE := 0.25
const DROP_TIME := 0.42
const DROP_FROM := 1.7
## 옮길 때 들었다가 내려놓는 시간과 드는 높이
const MOVE_TIME := 0.46
const MOVE_HIGH := 1.05
## 물든 기계의 그을음과 자홍빛이 번지는 바닥의 반 폭(칸)
const SPILL := 3.4
const WARM := Color("ffd9a0")
## 그림자를 안 만드는 작은 부품. 값만 비싸고 눈에 안 띈다.
const NO_SHADOW: Array[StringName] = [&"pane", &"melt", &"wave", &"tally", &"lock", &"copper", &"beads", &"molded", &"side", &"finger0_l", &"finger1_l", &"finger0_r", &"finger1_r", &"wrist_l", &"wrist_r"]

var type: StringName
var reach := 0
var cell: Vector2i
var size: Vector2i
var dir: int = -1
var taint: int = 0
## 0~1. 공장이 멈춘 동안 물든 기계가 혼자 도는 정도
var restless := 0.0
var fx: Fx = null
## 끌어 옮기는 중이라 살짝 들려 있다
var lifted := false

var _body: MeshInstance3D
var _shade: MeshInstance3D   # 2×2 몸통의 그림자만 만드는 마디
var _exit: MeshInstance3D    # 지하 벨트의 출구
var _exit_curtain: MeshInstance3D
var _trail: MeshInstance3D   # 땅속 길을 바닥에 표시한 점선
var _swing := [0.0, 0.0]     # 입구와 출구 고무 발이 밀린 정도
var _stain: MeshInstance3D   # 바닥에 번진 그을음과 빛
var _rot := 0.0              # 겉에 드러난 물든 정도. taint를 천천히 따라간다
var _open := 0.0             # 뒷문이 열린 정도
var _fill := 0.0
var _tally: ShaderMaterial
var _moved := 1.0            # 옮기는 중이면 0~1
var _moved_from := Vector3.ZERO
var _lift := 0.0
var _rig: Node3D             # 떨림과 내려놓기를 받는 마디
var _parts: Dictionary = {}
var _rest: Dictionary = {}
var _lamps: Array[MeshInstance3D] = []
var _lamp_pop: Array[float] = [1.0, 1.0, 1.0]
var _alarm: OmniLight3D
var _work: OmniLight3D
var _bulb: StandardMaterial3D
var _bulb_level := 0.0
var _card: MeshInstance3D
var _kit_items: Dictionary = {}   # 조립기 자리에 보이는 부품
var _spare: Dictionary = {}       # 받침에서 차례를 기다리는 부품
var _last_progress := -1
var _phase := 0.0
var _seen_phase := 0.0
var _running := false
var _yaw := 0.0
var _poke := 0.0
var _said := 0.0
var _glow := 0.55
var _drop := 1.0
var _landed := true
var _seed := 0.0
var _beat := 0.0

static var _scope: ShaderMaterial
static var _stain_look: ShaderMaterial
static var _stain_mesh: PlaneMesh


## 모든 기계가 같이 쓰는 시계. floor_layer가 매 장 한 번 부른다.
static func tick_look(clock: float) -> void:
	Models.skin().set_shader_parameter("clock", fposmod(clock, 600.0))
	if _scope != null:
		_scope.set_shader_parameter("clock", fposmod(clock, 600.0))


func setup(b: Sim.Building, drop: bool) -> void:
	type = b.type
	cell = b.cell
	size = b.size
	reach = b.reach
	_seed = float((b.id * 37) % 101) / 101.0
	position = _place_of(b.cell)
	_drop = 0.0 if drop else 1.0
	_landed = not drop
	_rig = Node3D.new()
	add_child(_rig)
	_body = MeshInstance3D.new()
	_rig.add_child(_body)
	if size.x == 2:
		# 큰 몸통은 삼각형이 많다. 조금 성긴 모양으로 그리고, 그림자는 더 성긴 모양이 따로 만든다.
		_body.lod_bias = 0.35
		_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shade = MeshInstance3D.new()
		_shade.lod_bias = 0.28
		_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		_rig.add_child(_shade)
	if size.x == 2:
		_add_gauge()
		_work = OmniLight3D.new()
		_work.light_color = WARM
		_work.omni_range = 2.3
		_work.omni_attenuation = 1.4
		_work.light_energy = 0.0
		_work.light_specular = 0.6
		_work.position = Vector3(-0.10, Models.DECK + 0.95, 0.70)
		_work.distance_fade_enabled = true
		_work.distance_fade_begin = 9.0
		_work.distance_fade_length = 4.0
		_rig.add_child(_work)
	if type == &"tester" or type == &"gate" or type == &"back_door":
		_bulb = StandardMaterial3D.new()
		_bulb.albedo_color = Look.IVORY_LIGHT
		_bulb.roughness = 0.3
		_bulb.emission_enabled = true
		_bulb.emission = Color("ffc061")
	if type == &"assembler":
		for kind: int in [Sim.Kind.CASE, Sim.Kind.SPEAKER, Sim.Kind.PHONE]:
			var m := MeshInstance3D.new()
			m.mesh = Items.mesh(kind, true)
			m.scale = Vector3.ONE * 0.92
			m.visible = false
			_rig.add_child(m)
			_kit_items[kind] = m
		for kind: int in [Sim.Kind.CASE, Sim.Kind.SPEAKER]:
			var m := MeshInstance3D.new()
			m.mesh = Items.mesh(kind)
			m.scale = Vector3.ONE * 0.92
			m.visible = false
			m.position = Models.TRAY_AT * (Vector3(-1, 1, 1) if kind == Sim.Kind.CASE else Vector3.ONE)
			_rig.add_child(m)
			_spare[kind] = m
	if type == &"filter":
		_card = MeshInstance3D.new()
		_card.position = Vector3(0, 0.80, -0.322)
		_card.scale = Vector3(0.90, 0.82, 1.0)
		_rig.add_child(_card)
	sync(b)
	_yaw = _aim(b)
	_rot = float(taint)
	_show_rot(1.0)


## 방향, 눈금, 배운 종류처럼 가끔 바뀌는 것을 맞춘다.
func sync(b: Sim.Building) -> void:
	if b.cell != cell:  # 옮겼다
		cell = b.cell
		_moved_from = position + (_rig.position if _moved < 1.0 else Vector3.ZERO) - _place_of(cell)
		_moved_from.y = 0.0
		_moved = 0.0
		position = _place_of(cell)
	if b.dir != dir or b.reach != reach:
		dir = b.dir
		reach = b.reach
		_reshape()
	if b.taint != taint:
		for i in _lamps.size():
			var on := i < b.taint
			_lamps[i].material_override = Look.lamp_on() if on else Look.lamp_off()
			if on and i >= taint:
				_lamp_pop[i] = 0.0
		taint = b.taint
	if type == &"filter":
		_card.visible = b.taught != 0
		if b.taught != 0:
			_card.mesh = Models.lesson_card(b.taught)
		var side := (b.dir + (3 if b.flipped else 1)) & 3
		var arrow: Node3D = _parts[&"side"]
		arrow.position = Models.way(side) * 0.37 + Vector3(0, Models.BELT_Y, 0)
		arrow.rotation_degrees.y = Models.turn(side)
		(_parts[&"flap"] as Node3D).position = (Models.way(b.dir) + Models.way(side)) * 0.42 + Vector3(0, Models.BELT_Y, 0)


func _place_of(at: Vector2i) -> Vector3:
	return Vector3(at.x + size.x * 0.5, 0, at.y + size.y * 0.5)


func set_material(m: Material) -> void:
	for node: Node in _rig.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_override = m


## 옮기는 중인지. 집게가 이걸 보고 따라간다.
func is_moving() -> bool:
	return _moved < 1.0


## 집게가 붙잡을 자리(옮기거나 내려놓는 동안 흔들리는 마디)
func grip() -> Vector3:
	return position + Vector3(_rig.position.x, _rig.position.y, _rig.position.z)


## 물건이 들어오거나 떨어질 때 잠깐 반응한다.
func poke() -> void:
	_poke = 1.0


func say(seconds: float) -> void:
	_said = seconds


## 화면 위에서 기계 윗부분의 가운데(글자를 띄울 자리)
func label_point() -> Vector3:
	return position + (Vector3(0, 1.75, -0.20) if size.x == 2 else Vector3(0, 1.15, -0.2))


## 고르기를 가리는 덩어리. 납작한 장치는 안 가린다.
func bulk() -> AABB:
	if size.x == 2:
		return AABB(position + Vector3(-0.90, 0.0, -0.90), Vector3(1.80, 1.15, 1.80))
	return AABB()


## alpha는 틱 사이 0~1, clock은 공장 시계(초, 멈추면 선다), delta는 실제 흐른 시간, flow는 공장 시계가 흐른 만큼.
func animate(b: Sim.Building, alpha: float, clock: float, delta: float, truck_here: bool, flow: float = -1.0, back: Dictionary = {}) -> void:
	if flow < 0.0:
		flow = delta
	if b.taint != taint:
		sync(b)
	_read_phase(b, alpha)
	if _drop < 1.0:
		_drop = minf(1.0, _drop + delta / DROP_TIME)
	_poke = maxf(0.0, _poke - delta * 3.0)
	_said = maxf(0.0, _said - delta)
	for i in _lamps.size():
		if _lamp_pop[i] < 1.0:
			_lamp_pop[i] = minf(1.0, _lamp_pop[i] + delta / 0.45)
			_lamps[i].scale = Vector3(1.0 + 0.45 * sin(_lamp_pop[i] * PI), 1.0, 1.0 + 0.45 * sin(_lamp_pop[i] * PI))
	var tainted := size.x == 2 and taint >= 3
	var p := _phase
	var odd := Vector3.ZERO
	var hum := Vector3.ZERO
	if tainted:
		p = fposmod(_phase + restless - LATE * Sim.TICKS_PER_SEC / maxf(b.duration, 1.0), 1.0)
		# 숨 쉬듯 조금 기울고, 한 번씩 움찔한다
		odd.z = sin(clock * 1.7 + _seed * 6.0) * 0.016
		odd.x = 0.022 * _bump(fposmod(clock * 0.37 + _seed, 1.0), 0.0, 0.05)
		_rig.scale = Vector3(1, 1.0 + 0.018 * sin(clock * 2.3 + _seed * 9.0), 1)
	elif _rig.scale != Vector3.ONE:
		_rig.scale = Vector3.ONE
	if size.x == 2:
		var busy := _running or tainted
		if busy:
			hum = Vector3(sin(clock * 97.0 + _seed * 9.0), 0.0, cos(clock * 83.0 + _seed * 5.0)) * 0.0022
		_work.light_energy = lerpf(_work.light_energy, 0.85 if busy else 0.35, 1.0 - exp(-delta * 6.0))
		if tainted or taint > 0:
			# 물든 기계는 등빛이 두세 칸 둘레로 번진다
			var pulse := 0.72 + 0.28 * sin(clock * (4.2 if tainted else 2.0) + _seed * 6.0)
			_alarm.light_energy = pulse * (3.4 + 3.0 * restless if tainted else 0.18 * taint)
			_alarm.visible = true
			_beat = pulse
		elif _alarm.visible:
			_alarm.visible = false
		_show_rot(delta)
	# 천장에서 내려와 쿵 하고 앉는다: 빨라지며 떨어지고, 눌렸다가 한 번 튄다
	var sink := 0.0
	if _drop < 1.0:
		var t := _drop / 0.55
		if t < 1.0:
			_rig.position = Vector3(0, DROP_FROM * (1.0 - t * t), 0)
		else:
			if not _landed:
				_landed = true
				if fx != null:
					fx.thud(position, size.x * 0.47)
			var u := (_drop - 0.55) / 0.45
			sink = sin(u * PI * 2.0) * exp(-u * 3.0)
			_rig.position = Vector3(0, maxf(0.0, -sink) * 0.05, 0)
			_rig.scale = Vector3(1.0 + 0.035 * sink, 1.0 - 0.07 * maxf(sink, 0.0), 1.0 + 0.035 * sink)
	else:
		_rig.position = hum
	_rig.rotation = odd
	if lifted or _lift > 0.001:
		_lift = lerpf(_lift, 1.0 if lifted and _moved >= 1.0 else 0.0, 1.0 - exp(-delta * 16.0))
		_rig.position.y += 0.30 * _lift
		_rig.rotation.z += 0.022 * _lift * sin(clock * 3.1 + _seed * 6.0)
	if _moved < 1.0:
		_slide(delta)
	match type:
		&"molder":
			_molder(p, clock, tainted, flow)
		&"winder":
			_winder(p, clock, tainted)
		&"assembler":
			_assembler(b, p, clock, tainted, flow)
		&"tester":
			_tester(b, alpha, delta)
		&"splitter":
			_yaw = lerp_angle(_yaw, _aim(b), 1.0 - exp(-delta * 16.0))
			(_parts[&"disc"] as Node3D).rotation.y = _yaw
		&"filter":
			_yaw = lerp_angle(_yaw, _aim(b), 1.0 - exp(-delta * 18.0))
			(_parts[&"flap"] as Node3D).rotation.y = _yaw
			# 녹음 릴: 물건이 지나갈 때 빨라진다. 두 릴은 감긴 양이 달라 도는 빠르기도 다르다.
			_said = lerpf(_said, 0.0 if b.lane.is_empty() else 1.0, 1.0 - exp(-flow * 5.0))
			_beat += flow * (1.4 + 3.6 * _said)
			(_parts[&"reel_l"] as Node3D).basis = Basis.from_euler(Vector3(deg_to_rad(-34), 0, 0)) * Basis.from_euler(Vector3(0, 0, -_beat))
			(_parts[&"reel_r"] as Node3D).basis = Basis.from_euler(Vector3(deg_to_rad(-34), 0, 0)) * Basis.from_euler(Vector3(0, 0, -_beat * 1.27))
		&"trash":
			var spin := clock * 1.8 + _poke * 2.0
			(_parts[&"roll_l"] as Node3D).rotation.z = -spin
			(_parts[&"roll_r"] as Node3D).rotation.z = spin
		&"source_pellet":
			var shake := sin(clock * 41.0) * 0.006 if _running else 0.0
			(_parts[&"beads"] as Node3D).position = _rest[&"beads"] + Vector3(shake, -0.014 * _phase, 0)
		&"source_wire":
			if _running:
				_beat += flow
			(_parts[&"spool"] as Node3D).rotation.z = -_beat * 1.1
		&"back_door":
			_back(back, delta)
		&"tunnel":
			_curtains(b, alpha, delta)
		&"gate":
			_yaw = lerpf(_yaw, 1.0 if truck_here else 0.0, 1.0 - exp(-delta * 5.0))
			(_parts[&"bar"] as Node3D).position = _rest[&"bar"] + Vector3(0, 0.80 * _yaw, 0)
			_bulb.emission_energy_multiplier = 2.2 * _yaw
	_seen_phase = p


# ---------------------------------------------------------------- 움직임

## 들어 올려 옆으로 옮긴 뒤 쿵 내려놓는다. 계산은 이미 새 자리에 있다.
func _slide(delta: float) -> void:
	_moved = minf(1.0, _moved + delta / MOVE_TIME)
	var t := _moved
	var across := smoothstep(0.12, 0.72, t)
	var high := smoothstep(0.0, 0.22, t) * (1.0 - pow(clampf((t - 0.68) / 0.32, 0.0, 1.0), 2.0))
	_rig.position += _moved_from * (1.0 - across) + Vector3(0, MOVE_HIGH * high, 0)
	_rig.rotation.z += -0.10 * clampf(_moved_from.x, -1.0, 1.0) * sin(across * TAU) * high
	if _moved >= 1.0:
		_poke = 1.0
		if fx != null:
			fx.thud(position, size.x * 0.47)


## 겉에 드러난 물든 정도와 바닥의 그을음
func _show_rot(delta: float) -> void:
	if size.x < 2:
		return
	var before := _rot
	_rot = move_toward(_rot, float(taint), delta * 1.4)
	if _rot != before or delta >= 1.0:
		for node: MeshInstance3D in _skins():
			node.set_instance_shader_parameter(&"rot", _rot)
	if taint >= 3:
		for node: MeshInstance3D in _skins():
			node.set_instance_shader_parameter(&"beat", _beat + restless * 0.6)
	if _rot > 0.0 and _stain == null:
		if _stain_look == null:
			_stain_look = ShaderMaterial.new()
			_stain_look.shader = preload("res://src/view/shaders/stain.gdshader")
			_stain_look.set_shader_parameter("cloud", Look.cloud())
			_stain_mesh = PlaneMesh.new()
			_stain_mesh.size = Vector2.ONE * SPILL * 2.0
		_stain = MeshInstance3D.new()
		_stain.mesh = _stain_mesh
		_stain.material_override = _stain_look
		_stain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_stain.position.y = 0.007
		add_child(_stain)
	if _stain != null:
		_stain.visible = _rot > 0.0
		_stain.set_instance_shader_parameter(&"rot", _rot)
		_stain.set_instance_shader_parameter(&"beat", _beat + restless * 0.6)


func _skins() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = [_body]
	for name: StringName in _parts:
		if name != &"pane":
			out.append(_parts[name])
	return out


## 지하 벨트의 고무 발. 물건이 어귀를 지날 때 밀려 들리고 흔들리며 돌아온다.
func _curtains(b: Sim.Building, alpha: float, delta: float) -> void:
	var push := [0.0, 0.0]
	for it: Sim.Item in b.lane:
		var way := -1.0 if it.reversing else 1.0
		var along := (it.pos + way * alpha * 0.8) / float(Sim.UNITS) - 0.5
		push[0] = maxf(push[0], smoothstep(-0.36, -0.12, along) * (1.0 - smoothstep(0.02, 0.16, along)))
		push[1] = maxf(push[1], smoothstep(reach - 0.16, reach - 0.02, along) * (1.0 - smoothstep(reach + 0.12, reach + 0.36, along)))
	for i in 2:
		_swing[i] = lerpf(_swing[i], push[i], 1.0 - exp(-delta * (22.0 if push[i] > _swing[i] else 7.0)))
	var node: Node3D = _parts[&"curtain"]
	node.basis = Basis(Vector3.UP, deg_to_rad(Models.turn(dir))) * Basis(Vector3.BACK, 1.05 * _swing[0])
	_exit_curtain.basis = Basis(Vector3.UP, deg_to_rad(Models.turn(dir + 2))) * Basis(Vector3.BACK, -1.05 * _swing[1])


## 뒷문. 열리면 사슬이 풀리고 셔터가 말려 올라가고 등이 켜진다. 상자에는 받은 만큼 쌓인다.
func _back(back: Dictionary, delta: float) -> void:
	var open: bool = back.get("open", false)
	_open = move_toward(_open, 1.0 if open else 0.0, delta / 1.6)
	var up := smoothstep(0.12, 1.0, _open)
	var door: Node3D = _parts[&"door"]
	door.scale = Vector3(1, maxf(1.0 - up, 0.06), 1)
	if _open > 0.0 and _open < 1.0:
		door.position = _rest[&"door"] + Vector3(0, 0, 0.004 * sin(_open * 260.0))
	(_parts[&"lock"] as Node3D).visible = _open < 0.10
	var held := int(back.get("held", 0))
	var price := maxi(1, int(back.get("price", 6)))
	_fill = lerpf(_fill, float(held) / price, 1.0 - exp(-delta * 7.0))
	var heap: Node3D = _parts[&"heap"]
	heap.visible = _fill > 0.02
	heap.position = _rest[&"heap"] + Vector3(0, -0.10 + 0.21 * _fill + 0.02 * _poke, 0)
	_tally.set_shader_parameter("held", held)
	_tally.set_shader_parameter("price", price)
	_tally.set_shader_parameter("lit", up)
	_bulb.emission_energy_multiplier = 2.4 * up

## 만드는 중인 정도를 0~1로. 틱 사이를 이어 준다.
func _read_phase(b: Sim.Building, alpha: float) -> void:
	if b.duration <= 0:
		_running = false
		return
	var now := b.progress
	_running = b.out_item == null and (now > 0 or size.x == 1)
	if b.out_item != null:
		_phase = 1.0
	elif now > 0:
		_phase = (now - 1 + alpha) / b.duration
	elif _phase > 0.0 and _phase < 1.0 and _last_progress > 0:
		_phase = (b.duration - 1 + alpha) / b.duration   # 막 하나를 끝낸 틱
	if now != _last_progress:
		if now == 0 and _last_progress != b.duration - 1:
			_phase = 0.0
		_last_progress = now


## 방금 그린 장에서 이번 장 사이에 at을 지났는지
func _passed(p: float, at: float) -> bool:
	return _seen_phase < at and p >= at and p - _seen_phase < 0.5


static func _bump(p: float, a: float, b: float) -> float:
	if p <= a or p >= b:
		return 0.0
	return sin((p - a) / (b - a) * PI)


## a~b에서 0→1, c~d에서 1→0
static func _hold(p: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, p) * (1.0 - smoothstep(c, d, p))


func _molder(p: float, clock: float, tainted: bool, flow: float) -> void:
	var closed := _hold(p, 0.03, 0.13, 0.78, 0.86)
	if tainted:
		# 닫히다 말고 한 번 더 문다
		closed = clampf(closed - 0.45 * _bump(p, 0.10, 0.22) - 0.22 * _bump(p, 0.55, 0.60), 0.0, 1.0)
	(_parts[&"plate"] as Node3D).position = _rest[&"plate"] - Vector3(0.232 * closed, 0, 0)
	var molded: Node3D = _parts[&"molded"]
	molded.visible = p > 0.79 and p < 0.998
	var fall := smoothstep(0.90, 0.985, p)
	molded.position = _rest[&"molded"] + Vector3(0.085 * smoothstep(0.86, 0.91, p), -0.26 * fall * fall, 0)
	molded.rotation.z = -1.1 * fall
	var melt: Node3D = _parts[&"melt"]
	var hot := _hold(p, 0.14, 0.20, 0.45, 0.80)
	melt.visible = hot > 0.03
	melt.scale = Vector3(1.0 + 1.4 * hot, 1, 1)
	var shake := 0.006 if _running else 0.0
	(_parts[&"beads"] as Node3D).position = _rest[&"beads"] + Vector3(sin(clock * 47.0) * shake, -0.03 * smoothstep(0.1, 0.8, p), cos(clock * 39.0) * shake)
	if fx != null and flow > 0.0:
		if _passed(p, 0.80):
			for i in 7:
				fx.puff(position + Vector3(0.45 + 0.05 * i - 0.12, 1.28, -0.22 + 0.05 * (i % 3)), Vector3(0.12 * (i % 3 - 1), 0.75 + 0.07 * i, 0.10), 0.12, 0.55, 1.5, 0.34, 0.75 if tainted else 0.0)
		_drip(clock, flow, Vector3(-0.42, 1.68, -0.10), 0.9, 0.10, tainted)


## 오래된 기계에서 새는 가는 김
func _drip(clock: float, flow: float, at: Vector3, every: float, dense: float, tainted: bool) -> void:
	if fmod(clock + _seed, every) < flow:
		fx.puff(position + at, Vector3(0.06, 0.34, -0.03), 0.12, 0.50, 1.9, dense, 0.75 if tainted else 0.0)


func _winder(p: float, clock: float, tainted: bool) -> void:
	var spin := p * TAU * 9.0
	if tainted:
		# 거꾸로 돌고, 한 번씩 더듬는다
		spin = -(p + 0.045 * sin(p * TAU * 3.0)) * TAU * 9.0
	var wind := smoothstep(0.0, 0.88, p) if _running or p > 0.0 else 0.0
	(_parts[&"drum"] as Node3D).rotation.z = spin / 9.0 * 2.0
	(_parts[&"flyer"] as Node3D).rotation.y = -spin
	(_parts[&"flyer"] as Node3D).position = _rest[&"flyer"] + Vector3(0, 0.085 * smoothstep(0.88, 0.92, p) * (1.0 - smoothstep(0.97, 1.0, p)) + 0.035 * sin(p * TAU * 4.0) * (1.0 - smoothstep(0.84, 0.88, p)), 0)
	# 다 감으면 판이 한 자리 돌아 새 틀을 가져온다
	(_parts[&"table"] as Node3D).rotation.y = -PI * 0.5 * smoothstep(0.92, 0.985, p)
	var copper: Node3D = _parts[&"copper"]
	copper.visible = wind > 0.02
	copper.scale = Vector3(0.74 + 0.40 * wind, 1.0, 0.74 + 0.40 * wind)


func _assembler(b: Sim.Building, p: float, clock: float, tainted: bool, flow: float) -> void:
	var busy := _running or b.out_item != null or tainted
	var D := Models.DECK
	var tray_l := Models.TRAY_AT * Vector3(-1, 1, 1)
	var tray_r := Models.TRAY_AT
	var seat := Models.NEST_AT + Vector3(0, 0.05, 0)
	const GRIP := Vector3(0, 0.335, 0)      # 물건 바닥에서 손목까지
	var high := Vector3(0, 0.26, 0)
	var rest_l := Vector3(-0.46, D + 0.66, 0.16)
	var rest_r := Vector3(0.46, D + 0.66, 0.16)
	var t := p
	if tainted:
		t = clampf(p + 0.035 * sin(p * TAU * 5.0), 0.0, 1.0)
	var hand_l := rest_l
	var hand_r := rest_r
	if busy:
		hand_l = _trip(t, [
			[0.0, rest_l], [0.06, tray_l + GRIP + high], [0.10, tray_l + GRIP], [0.13, tray_l + GRIP], [0.17, tray_l + GRIP + high],
			[0.25, seat + GRIP + high], [0.29, seat + GRIP], [0.32, seat + GRIP], [0.36, seat + GRIP + high], [0.44, rest_l]])
		hand_r = _trip(t, [
			[0.0, rest_r], [0.14, rest_r], [0.22, tray_r + GRIP + high], [0.26, tray_r + GRIP], [0.29, tray_r + GRIP], [0.33, tray_r + GRIP + high],
			[0.42, seat + GRIP + high], [0.47, seat + GRIP + Vector3(0, 0.02, 0)], [0.50, seat + GRIP + Vector3(0, 0.02, 0)], [0.54, seat + GRIP + high], [0.62, rest_r]])
	_reach(&"l", hand_l, 1.0 - _hold(t, 0.10, 0.125, 0.29, 0.315) if busy else 1.0)
	_reach(&"r", hand_r, 1.0 - _hold(t, 0.26, 0.285, 0.47, 0.495) if busy else 1.0)
	# 위 머리가 네 번 나눠 조인다
	var down := 0.0
	if busy:
		down = _hold(t, 0.60, 0.66, 0.80, 0.86)
		down -= 0.18 * (_bump(t, 0.685, 0.715) + _bump(t, 0.735, 0.765))
		if tainted:
			down += 0.04 * sin(clock * 53.0) * _bump(p, 0.58, 0.84)
	var press: Node3D = _parts[&"press"]
	press.position = _rest[&"press"] - Vector3(0, Models.PRESS_DOWN * down, 0)
	if fx != null and flow > 0.0:
		for at: float in [0.67, 0.72, 0.77]:
			if _passed(p, at):
				fx.burst(position + seat + Vector3(0.07 * (1 if at != 0.72 else -1), 0.20, 0.05), 16, 1.9)
		if _passed(p, 0.80):
			for i in 3:
				fx.puff(position + seat + Vector3(0, 0.24, 0), Vector3(0.1 * (i - 1), 0.42, 0.05), 0.10, 0.36, 1.0, 0.22, 0.75 if tainted else 0.0)
	# 다 되면 원판이 내려가 벨트로 내보낸다
	var drop := _hold(t, 0.90, 0.985, 0.999, 1.01) if busy else 0.0
	if busy and t < 0.05:
		drop = maxf(drop, 1.0 - t / 0.05)
	(_parts[&"nest"] as Node3D).position = _rest[&"nest"] - Vector3(0, 0.26 * drop, 0)
	# 자리에 놓인 부품. 무엇이 모자란지도 보인다.
	var has_case := busy or _stock(b, Sim.Kind.CASE)
	var has_speaker := busy or _stock(b, Sim.Kind.SPEAKER)
	var done := busy and t >= 0.70
	var case_at := tray_l
	if busy and t >= 0.115:
		case_at = hand_l - GRIP if t < 0.305 else seat
	var speaker_at := tray_r
	if busy and t >= 0.275:
		speaker_at = hand_r - GRIP if t < 0.485 else seat + Vector3(0.06, 0.03, 0)
	(_spare[Sim.Kind.CASE] as Node3D).visible = busy and t >= 0.20 and _stock(b, Sim.Kind.CASE)
	(_spare[Sim.Kind.SPEAKER] as Node3D).visible = busy and t >= 0.36 and _stock(b, Sim.Kind.SPEAKER)
	_place_part(Sim.Kind.CASE, has_case and not done, case_at)
	_place_part(Sim.Kind.SPEAKER, has_speaker and not done, speaker_at)
	_place_part(Sim.Kind.PHONE, done and t < 0.997, seat - Vector3(0, 0.26 * drop, 0))


## 때와 자리 목록을 따라 부드럽게 움직인다.
static func _trip(t: float, stops: Array) -> Vector3:
	for i in range(stops.size() - 1, -1, -1):
		if t >= float(stops[i][0]):
			if i == stops.size() - 1:
				return stops[i][1]
			var u := smoothstep(float(stops[i][0]), float(stops[i + 1][0]), t)
			return (stops[i][1] as Vector3).lerp(stops[i + 1][1], u)
	return stops[0][1]


## 손목이 to에 오도록 허리, 어깨, 팔꿈치를 접는다. 손은 늘 아래를 본다.
func _reach(side: StringName, to: Vector3, open: float) -> void:
	var waist: Node3D = _parts[StringName("waist_" + side)]
	var shoulder: Vector3 = _rest[StringName("waist_" + side)] + Vector3(0, 0.20, 0)
	var L1: float = Models.MAGNET_ARM[0]
	var L2: float = Models.MAGNET_ARM[1]
	var d := to - shoulder
	var flat := Vector2(d.x, d.z).length()
	var r := clampf(sqrt(flat * flat + d.y * d.y), 0.12, L1 + L2 - 0.004)
	var lean := atan2(flat, d.y) - acos(clampf((L1 * L1 + r * r - L2 * L2) / (2.0 * L1 * r), -1.0, 1.0))
	var fold := PI - acos(clampf((L1 * L1 + L2 * L2 - r * r) / (2.0 * L1 * L2), -1.0, 1.0))
	waist.rotation.y = atan2(d.x, d.z)
	(_parts[StringName("upper_" + side)] as Node3D).rotation.x = lean
	(_parts[StringName("fore_" + side)] as Node3D).rotation.x = fold
	(_parts[StringName("wrist_" + side)] as Node3D).rotation = Vector3(-(lean + fold), 0, 0)
	for f in 2:
		var name := StringName("finger%d_%s" % [f, side])
		var rest: Vector3 = _rest[name]
		(_parts[name] as Node3D).position = Vector3(rest.x * lerpf(0.55, 1.0, open), rest.y, rest.z)


func _place_part(kind: int, on: bool, where: Vector3) -> void:
	var m: MeshInstance3D = _kit_items[kind]
	m.visible = on
	m.position = where


func _stock(b: Sim.Building, kind: int) -> bool:
	return b.in_buf.has(kind) and not (b.in_buf[kind] as Array).is_empty()


func _tester(b: Sim.Building, alpha: float, delta: float) -> void:
	var press := 0.0
	var lit := 0.0
	var wave: MeshInstance3D = _parts[&"wave"]
	# 화면: 처음 시험하는 물건의 목소리를 처음부터 끝까지 그린다. 지나간 뒤에도 자국이 남는다.
	if not b.lane.is_empty() and b.duration > Sim.UNITS:
		var it: Sim.Item = b.lane[0]
		var talk := clampf((b.progress - 1 + alpha - 6.0) / maxf(1.0, b.duration - 8.0), 0.0, 1.0)
		wave.set_instance_shader_parameter(&"said", talk)
		wave.set_instance_shader_parameter(&"words", 1.0 + (it.id % 6) if it.mask & Sim.TALK else 0.0)
	_glow = lerpf(_glow, 0.55 if b.lane.is_empty() else 1.0, 1.0 - exp(-delta * 6.0))
	wave.set_instance_shader_parameter(&"power", _glow)
	if not b.lane.is_empty() and b.duration > 0:
		var t := b.progress - 1 + alpha
		press = _hold(t, 3.0, 6.0, 10.0, 15.0)
		lit = 1.0 if t >= 5.0 and b.progress < b.duration else 0.0
	(_parts[&"probe"] as Node3D).position = _rest[&"probe"] - Vector3(0, 0.080 * press, 0)
	_bulb_level = lerpf(_bulb_level, lit, 1.0 - exp(-delta * 18.0))
	_bulb.emission_energy_multiplier = 2.6 * _bulb_level
	if _said > 0.0:
		_rig.position += Vector3(sin(_said * 88.0) * 0.006, 0, 0)


## 분배기 판과 판별기 문짝이 가리킬 각도
func _aim(b: Sim.Building) -> float:
	var d := dir
	if type == &"splitter":
		d = b.last_out
		if not b.lane.is_empty() and b.lane[0].pos >= 4:
			d = b.lane[0].to_dir
	elif type == &"filter":
		var side := (b.dir + (3 if b.flipped else 1)) & 3
		d = dir + 2
		if not b.lane.is_empty() and b.lane[0].to_dir == side:
			d = side + 2
	else:
		return _yaw
	return -PI * 0.5 * (d & 3)


# ---------------------------------------------------------------- 짓기

func _reshape() -> void:
	var shape := Models.shape(type, dir)
	_body.mesh = shape.body
	if _shade != null:
		_shade.mesh = shape.body
	if type == &"tunnel":
		if _exit == null:
			_exit = MeshInstance3D.new()
			_rig.add_child(_exit)
			_exit_curtain = MeshInstance3D.new()
			_exit.add_child(_exit_curtain)
			_trail = MeshInstance3D.new()
			_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_trail)
		var out := Models.shape(&"tunnel_out", dir)
		_exit.mesh = out.body
		_exit.position = Models.way(dir) * reach
		_exit_curtain.mesh = out.parts[&"curtain"].mesh
		_exit_curtain.position = out.parts[&"curtain"].at
		_trail.mesh = Models.tunnel_trail(reach)
		_trail.rotation_degrees.y = Models.turn(dir)
	for name: StringName in shape.parts:
		var part: Dictionary = shape.parts[name]
		if not _parts.has(name):
			var node := MeshInstance3D.new()
			var parent: Node3D = _parts.get(part.in, _rig)
			parent.add_child(node)
			_parts[name] = node
			if name in NO_SHADOW:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(_parts[name] as MeshInstance3D).mesh = part.mesh
		(_parts[name] as MeshInstance3D).position = part.at
		_rest[name] = part.at
	if _bulb != null:
		(_parts[&"lamp"] as MeshInstance3D).material_override = _bulb
	if type == &"tester":
		if _scope == null:
			_scope = ShaderMaterial.new()
			_scope.shader = preload("res://src/view/shaders/scope.gdshader")
		(_parts[&"wave"] as MeshInstance3D).material_override = _scope
		(_parts[&"wave"] as MeshInstance3D).rotation_degrees.x = -30.0
	if type == &"back_door":
		_tally = ShaderMaterial.new()
		_tally.shader = preload("res://src/view/shaders/tally.gdshader")
		(_parts[&"tally"] as MeshInstance3D).material_override = _tally
		(_parts[&"tally"] as MeshInstance3D).rotation_degrees.x = -14.0
	if size.x == 2 and _rot > 0.0:
		_show_rot(1.0)


func _add_gauge() -> void:
	for i in 3:
		var lamp := MeshInstance3D.new()
		lamp.mesh = Models.lamp_mesh()
		lamp.position = Models.lamp_at(i)
		lamp.material_override = Look.lamp_off()
		_rig.add_child(lamp)
		_lamps.append(lamp)
	_alarm = OmniLight3D.new()
	_alarm.light_color = Look.MAGENTA
	_alarm.omni_range = 4.4
	_alarm.omni_attenuation = 1.25
	_alarm.light_specular = 1.0
	_alarm.light_cull_mask = 1
	_alarm.position = Models.TOWER_AT + Vector3(-0.20, Models.LAMP_Y + 0.34, 0.24)
	_alarm.visible = false
	_rig.add_child(_alarm)
